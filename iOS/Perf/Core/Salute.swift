import Foundation
import HealthKit
import HealthScoring

/// Tutto quello che si legge da Salute in una volta, per calcolare qualsiasi giorno.
struct Base: Sendable {
    /// Gli inizi dei giorni, il più vecchio prima, l'ultimo è oggi.
    var giorni: [Date]
    var metriche: [Metrica: [Double?]]
    var sonno: [ScoringSleepSample]
    var allenamenti: [Allenamento]
    var eta: Double?
    var maschio: Bool?
    var altezza: Double?

    func serie(_ m: Metrica) -> [Double?] { metriche[m] ?? Array(repeating: nil, count: giorni.count) }
    var vuota: Bool { sonno.isEmpty && allenamenti.isEmpty && metriche.values.allSatisfy { $0.allSatisfy { $0 == nil } } }
}

/// Apple Salute: Perf legge, e scrive solo quello che registri a mano.
enum Salute {
    static let negozio = HKHealthStore()
    static var disponibile: Bool { HKHealthStore.isHealthDataAvailable() }
    /// Giorni letti: novanta da mostrare e altri trenta perché le medie siano già piene.
    static let giorniLetti = 120

    // MARK: Tipi

    static func tipo(_ m: Metrica) -> HKQuantityType {
        switch m {
        case .hrv: HKQuantityType(.heartRateVariabilitySDNN)
        case .riposo: HKQuantityType(.restingHeartRate)
        case .battito: HKQuantityType(.heartRate)
        case .passi: HKQuantityType(.stepCount)
        case .energia: HKQuantityType(.activeEnergyBurned)
        case .esercizio: HKQuantityType(.appleExerciseTime)
        case .distanza: HKQuantityType(.distanceWalkingRunning)
        case .respiro: HKQuantityType(.respiratoryRate)
        case .ossigeno: HKQuantityType(.oxygenSaturation)
        case .temperatura: HKQuantityType(.bodyTemperature)
        case .polso: HKQuantityType(.appleSleepingWristTemperature)
        case .vo2: HKQuantityType(.vo2Max)
        case .peso: HKQuantityType(.bodyMass)
        case .grasso: HKQuantityType(.bodyFatPercentage)
        case .sistolica: HKQuantityType(.bloodPressureSystolic)
        case .diastolica: HKQuantityType(.bloodPressureDiastolic)
        case .acqua: HKQuantityType(.dietaryWater)
        case .caffeina: HKQuantityType(.dietaryCaffeine)
        }
    }

    static func unita(_ m: Metrica) -> HKUnit {
        switch m {
        case .hrv: .secondUnit(with: .milli)
        case .riposo, .battito, .respiro: .count().unitDivided(by: .minute())
        case .passi: .count()
        case .energia: .kilocalorie()
        case .esercizio: .minute()
        case .distanza: .meterUnit(with: .kilo)
        case .ossigeno, .grasso: .percent()
        case .temperatura, .polso: .degreeCelsius()
        case .vo2: .literUnit(with: .milli).unitDivided(by: .gramUnit(with: .kilo).unitMultiplied(by: .minute()))
        case .peso: .gramUnit(with: .kilo)
        case .sistolica, .diastolica: .millimeterOfMercury()
        case .acqua: .literUnit(with: .milli)
        case .caffeina: .gramUnit(with: .milli)
        }
    }

    private static func valore(_ q: HKQuantity?, _ m: Metrica) -> Double? {
        guard let q else { return nil }
        let v = q.doubleValue(for: unita(m)) * (m == .ossigeno || m == .grasso ? 100 : 1)
        return v.isFinite && v >= 0 ? v : nil
    }

    // MARK: Permessi

    private static var daScrivere: Set<HKSampleType> {
        [tipo(.peso), tipo(.acqua), tipo(.caffeina), HKCategoryType(.sleepAnalysis)]
    }

    private static var daLeggere: Set<HKObjectType> {
        var tipi = Set<HKObjectType>(Metrica.allCases.map { tipo($0) })
        tipi.insert(HKCategoryType(.sleepAnalysis))
        tipi.insert(HKObjectType.workoutType())
        tipi.insert(HKQuantityType(.height))
        tipi.insert(HKQuantityType(.distanceCycling))
        tipi.insert(HKCharacteristicType(.dateOfBirth))
        tipi.insert(HKCharacteristicType(.biologicalSex))
        return tipi
    }

    static func chiediPermesso() async throws {
        guard disponibile else { throw ErroreRete(messaggio: "Salute non è disponibile su questo dispositivo.") }
        try await negozio.requestAuthorization(toShare: daScrivere, read: daLeggere)
        Preferenze.saluteChiesta = true
    }

    // MARK: Lettura

    static func leggi(adesso: Date = Date()) async -> Base {
        let c = Calendar.current
        let oggi = c.startOfDay(for: adesso)
        let giorni = (0..<giorniLetti).compactMap { c.date(byAdding: .day, value: $0 - (giorniLetti - 1), to: oggi) }
        let primo = giorni.first ?? oggi

        var metriche: [Metrica: [Double?]] = [:]
        await withTaskGroup(of: (Metrica, [Double?]).self) { gruppo in
            for m in Metrica.allCases {
                gruppo.addTask { (m, await giornaliere(m, giorni: giorni, fino: adesso)) }
            }
            for await (m, serie) in gruppo { metriche[m] = serie }
        }
        async let notti = sonno(da: primo.addingTimeInterval(-18 * 3600), a: adesso)
        async let altezza = ultimaAltezza()
        let eta = etaDaSalute(adesso) ?? Preferenze.eta
        let lista = await allenamenti(da: primo, a: adesso, fcMassima: Preferenze.fcMassima(eta: eta))

        // Fitbit non scrive i minuti di esercizio: si ricavano dagli allenamenti.
        if (metriche[.esercizio] ?? []).allSatisfy({ $0 == nil }) {
            var minuti = [Date: Double]()
            for a in lista { minuti[c.startOfDay(for: a.inizio), default: 0] += a.minuti }
            metriche[.esercizio] = giorni.map { minuti[$0] }
        }
        return Base(giorni: giorni, metriche: metriche, sonno: await notti, allenamenti: lista,
                    eta: eta, maschio: maschioDaSalute(), altezza: await altezza)
    }

    /// Un valore al giorno, con le statistiche di Salute: due fonti che hanno
    /// contato la stessa camminata la contano una volta sola.
    static func giornaliere(_ m: Metrica, giorni: [Date], fino: Date) async -> [Double?] {
        guard let primo = giorni.first else { return [] }
        let filtro = HKQuery.predicateForSamples(withStart: primo, end: fino)
        let domanda = HKStatisticsCollectionQueryDescriptor(
            predicate: HKSamplePredicate.quantitySample(type: tipo(m), predicate: filtro),
            options: m.somma ? .cumulativeSum : .discreteAverage,
            anchorDate: primo,
            intervalComponents: DateComponents(day: 1))
        guard let esito = try? await domanda.result(for: negozio) else { return giorni.map { _ in nil } }
        var perGiorno = [Date: Double]()
        let c = Calendar.current
        for s in esito.statistics() {
            perGiorno[c.startOfDay(for: s.startDate)] = valore(m.somma ? s.sumQuantity() : s.averageQuantity(), m)
        }
        return giorni.map { perGiorno[$0] }
    }

    /// Le letture una per una, in ordine.
    static func campioni(_ m: Metrica, da: Date, a: Date) async -> [ScoringTimedValue] {
        let filtro = HKQuery.predicateForSamples(withStart: da, end: a)
        let domanda = HKSampleQueryDescriptor(
            predicates: [HKSamplePredicate.quantitySample(type: tipo(m), predicate: filtro)],
            sortDescriptors: [SortDescriptor(\HKQuantitySample.startDate)])
        guard let esito = try? await domanda.result(for: negozio) else { return [] }
        return esito.compactMap { s in
            valore(s.quantity, m).map { ScoringTimedValue(start: s.startDate, end: s.endDate, value: $0) }
        }
    }

    static func sonno(da: Date, a: Date) async -> [ScoringSleepSample] {
        let filtro = HKQuery.predicateForSamples(withStart: da, end: a)
        let domanda = HKSampleQueryDescriptor(
            predicates: [HKSamplePredicate.categorySample(type: HKCategoryType(.sleepAnalysis), predicate: filtro)],
            sortDescriptors: [SortDescriptor(\HKCategorySample.startDate)])
        guard let esito = try? await domanda.result(for: negozio) else { return [] }
        return esito.compactMap {
            ScoringSleepSample(code: $0.value, start: $0.startDate, end: $0.endDate,
                               source: $0.sourceRevision.source.bundleIdentifier)
        }
    }

    // MARK: Allenamenti

    static func allenamenti(da: Date, a: Date, fcMassima: Double) async -> [Allenamento] {
        let filtro = HKQuery.predicateForSamples(withStart: da, end: a)
        let domanda = HKSampleQueryDescriptor(
            predicates: [HKSamplePredicate.workout(filtro)],
            sortDescriptors: [SortDescriptor(\HKWorkout.startDate)])
        guard let esito = try? await domanda.result(for: negozio) else { return [] }
        var letti: [Allenamento] = []
        for w in esito {
            var fc = w.statistics(for: tipo(.battito))?.averageQuantity().flatMap { valore($0, .battito) }
            var massima = w.statistics(for: tipo(.battito))?.maximumQuantity().flatMap { valore($0, .battito) }
            if fc == nil {
                // Molte app salvano l'allenamento senza legarci il battito: lo si prende dagli stessi minuti.
                let f = HKQuery.predicateForSamples(withStart: w.startDate, end: w.endDate)
                let q = HKStatisticsQueryDescriptor(
                    predicate: HKSamplePredicate.quantitySample(type: tipo(.battito), predicate: f),
                    options: [.discreteAverage, .discreteMax])
                let s = try? await q.result(for: negozio)
                fc = valore(s?.averageQuantity(), .battito)
                massima = valore(s?.maximumQuantity(), .battito)
            }
            let (nome, simbolo, cardio) = descrizione(w.workoutActivityType)
            let distanza = w.statistics(for: tipo(.distanza))?.sumQuantity() ?? w.statistics(for: HKQuantityType(.distanceCycling))?.sumQuantity()
            let km = distanza.map { $0.doubleValue(for: .meterUnit(with: .kilo)) }.flatMap { $0 > 0.05 ? $0 : nil }
            let minuti = max(0, w.duration / 60)
            letti.append(Allenamento(
                id: w.uuid.uuidString, nome: nome, simbolo: simbolo, inizio: w.startDate, fine: w.endDate, minuti: minuti,
                kcal: w.statistics(for: tipo(.energia))?.sumQuantity().flatMap { valore($0, .energia) },
                km: km, fc: fc, fcMax: massima, fonte: w.sourceRevision.source.name, cardio: cardio,
                carico: Carico.trimp(minuti: minuti, fc: fc, fcMassima: fcMassima, cardio: cardio)))
        }
        return senzaDoppioni(letti)
    }

    /// Bracciale, orologio e Life possono registrare la stessa seduta. Ne resta
    /// una: Garmin per le corse, poi chi ha il battito.
    static func senzaDoppioni(_ tutti: [Allenamento]) -> [Allenamento] {
        func pregio(_ a: Allenamento) -> Int {
            let f = a.fonte.lowercased()
            return (f.contains("garmin") || f.contains("connect") ? 4 : 0) + (a.fc != nil ? 2 : 0) + (a.km != nil ? 1 : 0)
        }
        var tenuti: [Allenamento] = []
        for a in tutti.sorted(by: { pregio($0) > pregio($1) }) {
            let doppio = tenuti.contains { b in
                let comune = min(a.fine, b.fine).timeIntervalSince(max(a.inizio, b.inizio))
                let corto = min(a.fine.timeIntervalSince(a.inizio), b.fine.timeIntervalSince(b.inizio))
                return comune > 0 && comune >= corto * 0.5
            }
            if !doppio { tenuti.append(a) }
        }
        return tenuti.sorted { $0.inizio < $1.inizio }
    }

    static func descrizione(_ t: HKWorkoutActivityType) -> (String, String, Bool) {
        switch t {
        case .running: ("Corsa", "figure.run", true)
        case .walking: ("Camminata", "figure.walk", true)
        case .hiking: ("Escursione", "figure.hiking", true)
        case .cycling: ("Bici", "figure.outdoor.cycle", true)
        case .swimming: ("Nuoto", "figure.pool.swim", true)
        case .rowing: ("Vogatore", "figure.rower", true)
        case .elliptical: ("Ellittica", "figure.elliptical", true)
        case .stairClimbing, .stairs: ("Scale", "figure.stairs", true)
        case .traditionalStrengthTraining, .functionalStrengthTraining: ("Forza", "figure.strengthtraining.traditional", false)
        case .coreTraining: ("Addominali", "figure.core.training", false)
        case .highIntensityIntervalTraining: ("HIIT", "figure.highintensity.intervaltraining", true)
        case .flexibility, .cooldown: ("Mobilità", "figure.flexibility", false)
        case .yoga: ("Yoga", "figure.yoga", false)
        case .soccer: ("Calcio", "figure.soccer", true)
        case .tennis: ("Tennis", "figure.tennis", true)
        case .basketball: ("Basket", "figure.basketball", true)
        case .volleyball: ("Pallavolo", "figure.volleyball", true)
        default: ("Allenamento", "figure.mixed.cardio", true)
        }
    }

    // MARK: Chi sei

    static func etaDaSalute(_ adesso: Date) -> Double? {
        guard let nascita = try? negozio.dateOfBirthComponents(), let data = Calendar.current.date(from: nascita) else { return nil }
        let anni = adesso.timeIntervalSince(data) / (365.25 * 86_400)
        return (5...120).contains(anni) ? anni : nil
    }

    static func maschioDaSalute() -> Bool? {
        switch (try? negozio.biologicalSex())?.biologicalSex {
        case .male: true
        case .female: false
        default: nil
        }
    }

    /// In metri.
    static func ultimaAltezza() async -> Double? {
        let q = HKSampleQueryDescriptor(predicates: [HKSamplePredicate.quantitySample(type: HKQuantityType(.height))],
                                        sortDescriptors: [SortDescriptor(\HKQuantitySample.startDate, order: .reverse)], limit: 1)
        return (try? await q.result(for: negozio))?.first?.quantity.doubleValue(for: .meter())
    }

    // MARK: Scrittura, solo quello che si registra a mano

    static func salva(_ m: Metrica, _ v: Double, quando: Date = Date()) async throws {
        let campione = HKQuantitySample(type: tipo(m), quantity: HKQuantity(unit: unita(m), doubleValue: v), start: quando, end: quando)
        try await negozio.save(campione)
    }

    static func salvaPisolino(da: Date, a: Date) async throws {
        let campione = HKCategorySample(type: HKCategoryType(.sleepAnalysis), value: HKCategoryValueSleepAnalysis.asleepUnspecified.rawValue, start: da, end: a)
        try await negozio.save(campione)
    }

    // MARK: Aggiornamenti senza aprire l'app

    private static var osservatori: [HKObserverQuery] = []

    /// Quando Salute riceve dati nuovi dal bracciale, Perf li legge e li manda
    /// a Life anche in sottofondo.
    static func osserva(_ alCambio: @escaping @Sendable () async -> Void) {
        guard disponibile, osservatori.isEmpty else { return }
        let tipi: [HKSampleType] = [HKCategoryType(.sleepAnalysis), HKObjectType.workoutType(), tipo(.riposo), tipo(.hrv), tipo(.battito), tipo(.passi), tipo(.peso)]
        for t in tipi {
            let q = HKObserverQuery(sampleType: t, predicate: nil) { @Sendable _, finito, errore in
                guard errore == nil else { finito(); return }
                Task {
                    await alCambio()
                    finito()
                }
            }
            negozio.execute(q)
            osservatori.append(q)
            let spesso = t == tipo(.battito) || t == tipo(.passi)
            negozio.enableBackgroundDelivery(for: t, frequency: spesso ? .hourly : .immediate) { @Sendable _, _ in }
        }
    }
}

/// Il carico degli allenamenti: la stessa formula di Life, così il numero è uno solo.
enum Carico {
    static let fcRiposo = 55.0

    static func trimp(minuti: Double, fc: Double?, fcMassima: Double, cardio: Bool) -> Double {
        guard cardio else { return minuti * 0.65 }
        guard let fc, fcMassima > fcRiposo else { return minuti * 1.15 }
        let r = max(0, min(1, (fc - fcRiposo) / (fcMassima - fcRiposo)))
        return minuti * r * 0.64 * exp(1.92 * r)
    }

    enum Stato: String {
        case taratura = "In taratura", calo = "In calo", mantieni = "Mantieni", produttivo = "Produttivo"
        case picco = "In forma", affaticato = "Affaticato", troppo = "Troppo"

        var spiegazione: String {
            switch self {
            case .taratura: "Servono almeno dieci allenamenti in sei settimane per dirti dove sei."
            case .calo: "Ti alleni molto meno del solito: la forma sta scendendo."
            case .mantieni: "Il carico è vicino a quello a cui sei abituato: la forma tiene."
            case .produttivo: "Stai caricando un po' più del solito: è così che si migliora."
            case .picco: "Hai scaricato la fatica e tenuto la forma: buon momento per una gara o un test."
            case .affaticato: "Il carico sale in fretta: inserisci un giorno facile."
            case .troppo: "Il carico è molto sopra il solito: il rischio di farti male cresce, scarica."
            }
        }
    }

    struct Quadro {
        var forma: [Double]
        var fatica: [Double]
        var stato: Stato
        var rapporto: Double?
        var formaOggi: Double { forma.last ?? 0 }
        var faticaOggi: Double { fatica.last ?? 0 }
    }

    /// Forma a 42 giorni e fatica a 7, come in Life.
    static func quadro(_ carico: [Double]) -> Quadro {
        var f = 0.0, s = 0.0
        var forma: [Double] = [], fatica: [Double] = []
        for c in carico {
            f += (c - f) / 42
            s += (c - s) / 7
            forma.append(f)
            fatica.append(s)
        }
        let attivi = carico.suffix(42).filter { $0 > 5 }.count
        let rapporto = f > 1 ? s / f : nil
        let massima = forma.suffix(42).max() ?? 0
        let stato: Stato
        if attivi < 10 { stato = .taratura } else {
            switch rapporto ?? 1 {
            case ..<0.8: stato = f > massima * 0.92 ? .picco : .calo
            case ..<1.0: stato = .mantieni
            case ..<1.3: stato = .produttivo
            case ..<1.5: stato = .affaticato
            default: stato = .troppo
            }
        }
        return Quadro(forma: forma, fatica: fatica, stato: stato, rapporto: rapporto)
    }
}
