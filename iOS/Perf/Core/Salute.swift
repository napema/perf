import Foundation
import HealthKit
import HealthScoring

/// Apple Salute: Perf legge, e scrive solo quello che registri a mano.
enum Salute {
    static let negozio = HKHealthStore()
    static var disponibile: Bool { HKHealthStore.isHealthDataAvailable() }
    /// Giorni letti: novanta da mostrare, sei mesi per l'età e un altro mese perché le medie siano già piene.
    static let giorniLetti = 215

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
        // Gli allenamenti li salvano le pagine di Life, che qui usano i permessi di Perf.
        var tipi: Set<HKSampleType> = [tipo(.peso), tipo(.acqua), tipo(.caffeina), HKCategoryType(.sleepAnalysis), HKObjectType.workoutType(), tipo(.energia)]
        #if DEBUG
        if Prova.attiva { tipi.formUnion(Prova.scritti.map { HKQuantityType($0) }) }
        #endif
        return tipi
    }

    private static var daLeggere: Set<HKObjectType> {
        var tipi = Set<HKObjectType>(Metrica.allCases.map { tipo($0) })
        tipi.insert(HKCategoryType(.sleepAnalysis))
        tipi.insert(HKObjectType.workoutType())
        tipi.insert(HKSeriesType.workoutRoute())
        tipi.insert(HKQuantityType(.height))
        tipi.insert(HKQuantityType(.distanceCycling))
        tipi.insert(HKQuantityType(.runningPower))
        tipi.insert(HKCharacteristicType(.dateOfBirth))
        tipi.insert(HKCharacteristicType(.biologicalSex))
        return tipi
    }

    static func chiediPermesso() async throws {
        #if DEBUG
        if Prova.inMemoria { await Prova.Memoria.s.pronta(); Preferenze.saluteChiesta = true; return }
        #endif
        guard disponibile else { throw ErroreRete(messaggio: "Salute non è disponibile su questo dispositivo.") }
        try await negozio.requestAuthorization(toShare: daScrivere, read: daLeggere)
        #if DEBUG
        if Prova.attiva { try await Prova.semina() }
        #endif
        Preferenze.saluteChiesta = true
    }

    /// Vero se c'è qualcosa che iOS non ha ancora mai chiesto alla persona.
    static func daRichiedere() async -> Bool {
        #if DEBUG
        if Prova.inMemoria { return false }
        #endif
        guard disponibile else { return false }
        return (try? await negozio.statusForAuthorizationRequest(toShare: daScrivere, read: daLeggere)) == .shouldRequest
    }

    // MARK: Lettura

    /// I giorni da tenere, il più vecchio prima, l'ultimo è oggi.
    static func giorni(_ adesso: Date) -> [Date] {
        let c = Calendar.current, oggi = c.startOfDay(for: adesso)
        return (0..<giorniLetti).compactMap { c.date(byAdding: .day, value: $0 - (giorniLetti - 1), to: oggi) }
    }

    /// Legge questi giorni. Una domanda senza risposta resta fuori dalla lettura.
    static func leggi(_ giorni: [Date], adesso: Date) async -> Lettura {
        #if DEBUG
        if Prova.inMemoria { return await Prova.Memoria.s.leggi(giorni, adesso) }
        #endif
        let primo = giorni.first ?? adesso
        var l = Lettura(giorni: giorni)
        await withTaskGroup(of: (Metrica, [Double?]?).self) { gruppo in
            for m in Metrica.allCases {
                gruppo.addTask { (m, await giornaliere(m, giorni: giorni, fino: adesso)) }
            }
            for await (m, serie) in gruppo { if let serie { l.metriche[m] = serie } }
        }
        async let notti = sonno(da: primo.addingTimeInterval(-Lettura.anticipo), a: adesso)
        async let altezza = ultimaAltezza()
        l.eta = etaDaSalute(adesso) ?? Preferenze.eta
        l.allenamenti = await allenamenti(da: primo, a: adesso, fcMassima: Preferenze.fcMassima(eta: l.eta))
        l.sonno = await notti
        l.maschio = maschioDaSalute()
        l.altezza = await altezza
        return l
    }

    /// La risposta, vuota se non c'è niente, nil se Salute non ha potuto rispondere.
    private static func chiedi<T>(vuota: T, _ domanda: () async throws -> T) async -> T? {
        do { return try await domanda() } catch let e as HKError where e.code == .errorNoData { return vuota } catch { return nil }
    }

    /// Un valore al giorno, con le statistiche di Salute: due fonti che hanno
    /// contato la stessa camminata la contano una volta sola.
    static func giornaliere(_ m: Metrica, giorni: [Date], fino: Date) async -> [Double?]? {
        guard let primo = giorni.first else { return [] }
        // Il battito a riposo e la HRV cambiano da un orologio all'altro: la media dei due non è di nessuno.
        let divise = m == .riposo || m == .hrv
        let filtro = HKQuery.predicateForSamples(withStart: primo, end: fino)
        let domanda = HKStatisticsCollectionQueryDescriptor(
            predicate: HKSamplePredicate.quantitySample(type: tipo(m), predicate: filtro),
            options: m.somma ? .cumulativeSum : divise ? [.discreteAverage, .separateBySource] : .discreteAverage,
            anchorDate: primo,
            intervalComponents: DateComponents(day: 1))
        let c = Calendar.current
        return await chiedi(vuota: giorni.map { _ in nil }) {
            var perGiorno = [Date: Double](), perFonte = [String: [Date: Double]]()
            for s in try await domanda.result(for: negozio).statistics() {
                let g = c.startOfDay(for: s.startDate)
                if divise {
                    for f in s.sources ?? [] { perFonte[f.bundleIdentifier, default: [:]][g] = valore(s.averageQuantity(for: f), m) }
                } else {
                    perGiorno[g] = valore(m.somma ? s.sumQuantity() : s.averageQuantity(), m)
                }
            }
            return divise ? Polso.unaSerie(perFonte.mapValues { v in giorni.map { v[$0] } }, giorni: giorni.count) : giorni.map { perGiorno[$0] }
        }
    }

    /// Le letture una per una, in ordine, un orologio alla volta. Vuote anche se Salute non risponde.
    /// `di` è chi ha registrato l'allenamento, quando si guarda quello.
    static func campioni(_ m: Metrica, da: Date, a: Date, di primo: Polso? = nil) async -> [ScoringTimedValue] { await campioniLetti(m, da: da, a: a, di: primo) ?? [] }

    static func campioniLetti(_ m: Metrica, da: Date, a: Date, di primo: Polso? = nil) async -> [ScoringTimedValue]? {
        #if DEBUG
        if Prova.inMemoria { return await Prova.Memoria.s.campioni(m, da, a) }
        #endif
        let filtro = HKQuery.predicateForSamples(withStart: da, end: a)
        let domanda = HKSampleQueryDescriptor(
            predicates: [HKSamplePredicate.quantitySample(type: tipo(m), predicate: filtro)],
            sortDescriptors: [SortDescriptor(\HKQuantitySample.startDate)])
        return await chiedi(vuota: []) {
            Polso.unoSolo(try await domanda.result(for: negozio).compactMap { s in
                valore(s.quantity, m).map { (ScoringTimedValue(start: s.startDate, end: s.endDate, value: $0), s.sourceRevision.source.bundleIdentifier) }
            }, primo: primo)
        }
    }

    static func sonno(da: Date, a: Date) async -> [ScoringSleepSample]? {
        let filtro = HKQuery.predicateForSamples(withStart: da, end: a)
        let domanda = HKSampleQueryDescriptor(
            predicates: [HKSamplePredicate.categorySample(type: HKCategoryType(.sleepAnalysis), predicate: filtro)],
            sortDescriptors: [SortDescriptor(\HKCategorySample.startDate)])
        return await chiedi(vuota: []) {
            try await domanda.result(for: negozio).compactMap {
                ScoringSleepSample(code: $0.value, start: $0.startDate, end: $0.endDate, source: $0.sourceRevision.source.bundleIdentifier)
            }
        }
    }

    // MARK: Allenamenti

    static func allenamenti(da: Date, a: Date, fcMassima: Double) async -> [Allenamento]? {
        let filtro = HKQuery.predicateForSamples(withStart: da, end: a)
        let domanda = HKSampleQueryDescriptor(
            predicates: [HKSamplePredicate.workout(filtro)],
            sortDescriptors: [SortDescriptor(\HKWorkout.startDate)])
        guard let esito = await chiedi(vuota: [], { try await domanda.result(for: negozio) }) else { return nil }
        var letti: [Allenamento] = []
        for w in esito {
            var fc = w.statistics(for: tipo(.battito))?.averageQuantity().flatMap { valore($0, .battito) }
            var massima = w.statistics(for: tipo(.battito))?.maximumQuantity().flatMap { valore($0, .battito) }
            if fc == nil {
                // Molte app salvano l'allenamento senza legarci il battito: lo si prende dagli stessi minuti.
                let f = HKQuery.predicateForSamples(withStart: w.startDate, end: w.endDate)
                let q = HKStatisticsQueryDescriptor(
                    predicate: HKSamplePredicate.quantitySample(type: tipo(.battito), predicate: f),
                    options: [.discreteAverage, .discreteMax, .separateBySource])
                // Con due orologi al polso vale il battito di chi ha registrato, non la media dei due.
                let s = try? await q.result(for: negozio), sua = w.sourceRevision.source
                fc = valore(s?.averageQuantity(for: sua) ?? s?.averageQuantity(), .battito)
                massima = valore(s?.maximumQuantity(for: sua) ?? s?.maximumQuantity(), .battito)
            }
            var (nome, simbolo, cardio) = descrizione(w.workoutActivityType)
            if w.workoutActivityType == .running, w.metadata?[HKMetadataKeyIndoorWorkout] as? Bool == true {
                (nome, simbolo) = ("Corsa su tapis", "figure.run.treadmill")
            }
            let distanza = w.statistics(for: tipo(.distanza))?.sumQuantity() ?? w.statistics(for: HKQuantityType(.distanceCycling))?.sumQuantity()
            let km = distanza.map { $0.doubleValue(for: .meterUnit(with: .kilo)) }.flatMap { $0 > 0.05 ? $0 : nil }
            let minuti = max(0, w.duration / 60)
            // Una seduta aperta e chiusa subito non è un allenamento.
            if minuti < 3 && km == nil { continue }
            letti.append(Allenamento(
                id: w.uuid.uuidString, nome: nome, simbolo: simbolo, inizio: w.startDate, fine: w.endDate, minuti: minuti,
                kcal: w.statistics(for: tipo(.energia))?.sumQuantity().flatMap { valore($0, .energia) },
                km: km, fc: fc, fcMax: massima, fonte: w.sourceRevision.source.name, cardio: cardio,
                carico: Carico.trimp(minuti: minuti, fc: fc, fcMassima: fcMassima, cardio: cardio)))
        }
        return senzaDoppioni(letti)
    }

    /// Orologio, bracciale e Life possono registrare la stessa seduta. Ne resta
    /// una: Garmin per le corse, poi chi ha il battito.
    static func senzaDoppioni(_ tutti: [Allenamento]) -> [Allenamento] {
        func pregio(_ a: Allenamento) -> Int {
            let f = a.fonte.lowercased()
            return (f.contains("garmin") || f.contains("connect") ? 4 : 0) + (a.fc != nil ? 2 : 0) + (a.km != nil ? 1 : 0)
        }
        var tenuti: [Allenamento] = []
        for a in tutti.sorted(by: { (pregio($0), $0.inizio) > (pregio($1), $1.inizio) }) {
            let doppio = tenuti.firstIndex { b in
                let comune = min(a.fine, b.fine).timeIntervalSince(max(a.inizio, b.inizio))
                let corto = min(a.fine.timeIntervalSince(a.inizio), b.fine.timeIntervalSince(b.inizio))
                if comune > 0 && comune >= corto * 0.5 { return true }
                // La stessa seduta salvata più volte a ore diverse: stessa app, stesso giorno, stessi numeri.
                return a.fonte == b.fonte && a.nome == b.nome && !a.cardio && Calendar.current.isDate(a.inizio, inSameDayAs: b.inizio)
                    && abs(a.minuti - b.minuti) < 0.1 && abs((a.kcal ?? 0) - (b.kcal ?? 0)) < 0.5
            }
            guard let doppio else { tenuti.append(a); continue }
            if tenuti[doppio].fonte != a.fonte { tenuti[doppio].anche = a.fonte }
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

    /// Le letture dentro un allenamento, solo dall'app che l'ha registrato: il
    /// telefono in tasca conta gli stessi passi e li raddoppierebbe.
    static func dentro(_ a: Allenamento, _ tipo: HKQuantityType, _ unita: HKUnit) async -> [ScoringTimedValue] {
        #if DEBUG
        if Prova.inMemoria { return await Prova.Memoria.s.dentro(a, tipo) }
        #endif
        let filtro = HKQuery.predicateForSamples(withStart: a.inizio.addingTimeInterval(-2), end: a.fine.addingTimeInterval(2))
        let q = HKSampleQueryDescriptor(predicates: [HKSamplePredicate.quantitySample(type: tipo, predicate: filtro)],
                                        sortDescriptors: [SortDescriptor(\HKQuantitySample.startDate)])
        return ((try? await q.result(for: negozio)) ?? [])
            .filter { $0.sourceRevision.source.name == a.fonte }
            .map { ScoringTimedValue(start: $0.startDate, end: $0.endDate, value: $0.quantity.doubleValue(for: unita)) }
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
        #if DEBUG
        if Prova.inMemoria { await Prova.Memoria.s.salva(m, v, quando); return }
        #endif
        let campione = HKQuantitySample(type: tipo(m), quantity: HKQuantity(unit: unita(m), doubleValue: v), start: quando, end: quando)
        try await negozio.save(campione)
    }

    static func salvaPisolino(da: Date, a: Date) async throws {
        let campione = HKCategorySample(type: HKCategoryType(.sleepAnalysis), value: HKCategoryValueSleepAnalysis.asleepUnspecified.rawValue, start: da, end: a)
        try await negozio.save(campione)
    }

    // MARK: Aggiornamenti senza aprire l'app

    private static var osservatori: [HKObserverQuery] = []
    /// Se iOS sveglia Perf quando arriva un dato. Dipende anche da come è firmata l'app.
    static let sottofondo = "perf.sottofondo"

    /// Quando Salute riceve dati nuovi dall'orologio, Perf li legge e li manda
    /// a Life anche in sottofondo.
    static func osserva(_ alCambio: @escaping @Sendable (String) async -> Void) {
        #if DEBUG
        if Prova.inMemoria { Task { await Prova.Memoria.s.ascolta(alCambio) }; return }
        #endif
        guard disponibile, osservatori.isEmpty else { return }
        let tipi: [HKSampleType] = [HKCategoryType(.sleepAnalysis), HKObjectType.workoutType(), tipo(.riposo), tipo(.hrv), tipo(.battito), tipo(.passi), tipo(.peso)]
        for t in tipi {
            let nome = Fonti.nome(t)
            let q = HKObserverQuery(sampleType: t, predicate: nil) { @Sendable _, finito, errore in
                guard errore == nil else { finito(); return }
                // Si conferma senza aspettare la fine: dopo tre conferme mancate iOS smette di svegliare l'app.
                Task {
                    async let lavoro: Void = alCambio(nome)
                    // Mezzo secondo, perché il lavoro faccia in tempo a chiedere di restare acceso.
                    try? await Task.sleep(for: .seconds(0.5))
                    finito()
                    await lavoro
                }
            }
            negozio.execute(q)
            osservatori.append(q)
            // I passi Apple li passa al massimo una volta all'ora. Il battito no: è quello che il Fitbit scrive più spesso.
            let spesso = t == tipo(.passi)
            negozio.enableBackgroundDelivery(for: t, frequency: spesso ? .hourly : .immediate) { @Sendable riuscito, _ in
                if t == tipo(.riposo) { UserDefaults.standard.set(riuscito, forKey: sottofondo) }
            }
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
        /// Lo stato di ogni giorno, l'ultimo è oggi.
        var stati: [Stato]
        var stato: Stato
        var rapporto: Double?
        var formaOggi: Double { forma.last ?? 0 }
        var faticaOggi: Double { fatica.last ?? 0 }
        /// Dove deve stare la fatica per tenere o alzare la forma senza esagerare.
        var ottimale: ClosedRange<Double>? { stato == .taratura && formaOggi < 3 ? nil : formaOggi * 0.8...formaOggi * 1.3 }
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
        let stati = carico.indices.map { i -> Stato in
            let da = max(0, i - 41)
            guard carico[da...i].filter({ $0 > 5 }).count >= 10 else { return .taratura }
            let massima = forma[da...i].max() ?? 0
            // Si giudica con i numeri che si leggono: 26 con ottimale da 16 a 26 è dentro, anche se dietro c'è un 26,3.
            let letta = fatica[i].rounded(), dentro = letta >= (forma[i] * 0.8).rounded() && letta <= (forma[i] * 1.3).rounded()
            let rapporto = forma[i] > 1 ? fatica[i] / forma[i] : 1
            switch dentro ? min(1.29, max(0.8, rapporto)) : rapporto {
            case ..<0.8: return forma[i] > massima * 0.92 ? .picco : .calo
            case ..<1.0: return .mantieni
            case ..<1.3: return .produttivo
            case ..<1.5: return .affaticato
            default: return .troppo
            }
        }
        return Quadro(forma: forma, fatica: fatica, stati: stati, stato: stati.last ?? .taratura, rapporto: f > 1 ? s / f : nil)
    }

    /// Solo la forma di oggi: le righe degli elenchi la chiedono una per una, e il quadro intero costa cento volte tanto.
    static func forma(_ carico: [Double]) -> Double { carico.reduce(0) { $0 + ($1 - $0) / 42 } }

    /// Quanto pesa da solo un allenamento, da 0 a 100, sulla stessa scala dello sforzo del giorno.
    static func sforzo(_ carico: Double, forma: Double) -> Int {
        Int((100 * (1 - exp(-carico / min(1500, max(200, forma * 4.5))))).rounded())
    }
}
