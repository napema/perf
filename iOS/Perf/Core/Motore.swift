import BackgroundTasks
import Foundation
import HealthScoring
import Observation

/// Il cuore di Perf: legge Salute, calcola i giorni, li tiene pronti per le
/// pagine e li manda a Life, dove li legge Claude.
@MainActor
@Observable
final class Motore {
    static let s = Motore()

    enum Stato: Equatable { case daCollegare, legge, pronto, vuoto }

    private(set) var stato: Stato = .legge
    private(set) var storico = Storico()
    private(set) var giornate: [Date: Giornata] = [:]
    private(set) var letto: Date?
    /// L'orologio visto in Salute e il suo ultimo dato.
    private(set) var orologio: Fonti.Orologio?
    /// Quello che si ricava solo leggendo il battito di ogni giorno: si riempie piano, in sottofondo.
    private(set) var extra: [String: Extra] = [:]
    /// Il giorno scelto in Oggi.
    var giorno = Calendar.current.startOfDay(for: Date())

    @ObservationIgnored private var base: Base?
    @ObservationIgnored private var inCorso: Task<Void, Never>?
    @ObservationIgnored private var letturaBase: Date?
    @ObservationIgnored private var inAttesa = false
    @ObservationIgnored private var ultimoOggi = Calendar.current.startOfDay(for: Date())

    private init() {
        if let copia = Archivio.leggi(Copia.self, "copia") {
            storico = copia.storico
            giornate[copia.oggi.giorno] = copia.oggi
            letto = copia.oggi.calcolata
            stato = .pronto
        }
        extra = Archivio.leggi([String: Extra].self, "extra") ?? [:]
        orologio = Archivio.leggi(Fonti.Orologio.self, "orologio")
        if !Preferenze.saluteChiesta { stato = .daCollegare }
    }

    struct Extra: Codable, Sendable {
        var stressVeglia: Double?
        var stressSonno: Double?
        /// Secondi in ogni zona, dalla 0 alla 5.
        var zone: [Double]
    }

    func serie(_ campo: KeyPath<Extra, Double?>) -> [Double?] { storico.giorni.map { extra[Formati.iso($0)]?[keyPath: campo] } }

    struct Copia: Codable {
        var storico: Storico
        var oggi: Giornata
    }

    var oggi: Giornata? { giornate[Calendar.current.startOfDay(for: Date())] }
    func giornata(_ d: Date) -> Giornata? { giornate[Calendar.current.startOfDay(for: d)] }

    // MARK: Avvio

    func collega() async throws {
        try await Salute.chiediPermesso()
        stato = .legge
        avvia()
        await aggiorna(subito: true)
    }

    /// Da chiamare a ogni apertura: ascolta Salute e legge quello che manca.
    func avvia() {
        guard Preferenze.saluteChiesta else { return }
        Salute.osserva { await Motore.s.aggiorna() }
    }

    /// A ogni apertura: se Perf ha imparato a leggere cose nuove, iOS lo chiede una volta.
    func apri() async {
        guard Preferenze.saluteChiesta else { return }
        if await Salute.daRichiedere() { try? await Salute.chiediPermesso() }
        avvia()
        // Di solito si torna qui dopo aver sincronizzato l'orologio: si rilegge subito.
        await aggiorna(subito: letturaBase.map { Date().timeIntervalSince($0) > 10 } ?? true)
    }

    /// Rilegge tutto. Chiamate vicine aspettano la stessa lettura.
    func aggiorna(subito: Bool = false) async {
        guard Preferenze.saluteChiesta else { stato = .daCollegare; return }
        if let inCorso { await inCorso.value }
        if !subito, let letturaBase {
            let passati = Date().timeIntervalSince(letturaBase)
            // Un dato arrivato subito dopo una lettura non si perde: si aspetta il minuto e si rilegge.
            if passati < 60 {
                guard !inAttesa else { return }
                inAttesa = true
                Task {
                    try? await Task.sleep(for: .seconds(61 - passati))
                    inAttesa = false
                    await aggiorna()
                }
                return
            }
        }
        let lavoro = Task { await self.leggiTutto() }
        inCorso = lavoro
        await lavoro.value
        inCorso = nil
    }

    private func leggiTutto() async {
        if oggi == nil { stato = .legge }
        let adesso = Date()
        var nuova = await Salute.leggi(adesso: adesso)
        // Con il telefono bloccato Salute non risponde: si tiene quello che c'era.
        if nuova.vuota {
            if oggi == nil { stato = .vuoto }
            return
        }
        nuova.togliRiposiImpossibili()
        // Garmin e Apple misurano la HRV in modo diverso: quella scritta a mano vale solo se in Salute non ce n'è.
        if nuova.serie(.hrv).allSatisfy({ $0 == nil }) {
            nuova.metriche[.hrv] = nuova.giorni.map { Diario.s.valore(Diario.hrv, $0) }
        }
        base = nuova
        Preferenze.etaLetta = nuova.eta
        letturaBase = adesso
        let cal = Calendar.current
        let oggiInizio = cal.startOfDay(for: adesso)
        guard let (g, r) = await Self.calcola(nuova, giorno: oggiInizio, adesso: adesso) else { return }
        storico = Self.storico(nuova, r, oggi: g)
        giornate = [oggiInizio: g]
        extra[Formati.iso(oggiInizio)] = Extra(stressVeglia: g.stressVeglia.map(Double.init), stressSonno: g.stressSonno.map(Double.init), zone: g.zone)
        letto = adesso
        stato = .pronto
        // Passata la mezzanotte, chi guardava oggi continua a guardare oggi.
        if giorno == ultimoOggi || giorno > oggiInizio { giorno = oggiInizio }
        ultimoOggi = oggiInizio
        if !cal.isDate(giorno, inSameDayAs: oggiInizio) { await carica(giorno) }
        Archivio.scrivi(Copia(storico: storico, oggi: g), "copia")
        if let o = await Fonti.orologio() {
            orologio = o
            Archivio.scrivi(o, "orologio")
        }
        await LifeDati.s.aggiorna()
        await Invio.s.manda()
        riempi()
    }

    /// Stress e zone dei giorni passati, un giorno alla volta. Quelli già pieni non si rifanno.
    private func riempi() {
        let arrivato = orologio?.ultimo ?? Date()
        // Si rifà quando cambia giorno, o quando l'orologio ha scaricato parecchie ore tutte insieme.
        let fino = UserDefaults.standard.double(forKey: "perf.riempito")
        guard let base, arrivato.timeIntervalSince1970 - fino > 6 * 3600 else { return }
        UserDefaults.standard.set(arrivato.timeIntervalSince1970, forKey: "perf.riempito")
        Task(priority: .utility) {
            for d in base.giorni.suffix(30).reversed() {
                let chiave = Formati.iso(d)
                let vecchio = extra[chiave]
                let recente = Date().timeIntervalSince(d) < 3 * 86_400
                if !recente, vecchio?.stressVeglia != nil { continue }
                guard let (g, _) = await Self.calcola(base, giorno: d, adesso: Date()) else { continue }
                extra[chiave] = Extra(stressVeglia: g.stressVeglia.map(Double.init), stressSonno: g.stressSonno.map(Double.init), zone: g.zone)
            }
            Archivio.scrivi(extra, "extra")
        }
    }

    /// Calcola un giorno passato quando lo si guarda.
    func carica(_ d: Date) async {
        let inizio = Calendar.current.startOfDay(for: d)
        guard giornate[inizio] == nil, let base else { return }
        if let (g, _) = await Self.calcola(base, giorno: inizio, adesso: Date()) { giornate[inizio] = g }
    }

    // MARK: Il calcolo

    nonisolated static func calcola(_ base: Base, giorno: Date, adesso: Date) async -> (Giornata, ScoringResult)? {
        let cal = Calendar.current
        guard let indice = base.giorni.firstIndex(of: giorno) else { return nil }
        let domani = cal.date(byAdding: .day, value: 1, to: giorno) ?? adesso
        let ora = min(adesso, domani.addingTimeInterval(-1))
        let da = max(0, indice - 89)
        func taglia(_ m: Metrica) -> [Double?] { Array(base.serie(m)[da...indice]) }

        let campioniSonno = base.sonno.filter { $0.start < ora }
        let notte = SomaScoringEngine.lastNight(from: campioniSonno, now: ora, calendar: cal)
        let inizioLettura = min(notte?.start ?? giorno, giorno)
        async let battitoLetto = Salute.campioni(.battito, da: inizioLettura, a: ora)
        async let energiaLetta = Salute.campioni(.energia, da: inizioLettura, a: ora)
        async let hrvLetta = Salute.campioni(.hrv, da: inizioLettura, a: ora)
        let battito = await battitoLetto, energia = await energiaLetta, hrv = await hrvLetta

        let nelSonno = notte.map { n in battito.filter { $0.start >= n.start && $0.start <= n.end } } ?? []
        let hrvNotte = notte.map { n in hrv.filter { $0.start >= n.start && $0.start <= n.end }.map(\.value) } ?? []
        let riposi = taglia(.riposo)
        let ultimoRiposo = riposi.compactMap { $0 }.last
        let fcMassima = Preferenze.fcMassima(eta: base.eta)

        let ingressi = ScoringInputs(
            now: ora, calendar: cal,
            restingHeartRate: riposi, heartRateVariability: taglia(.hrv), dayHeartRate: taglia(.battito),
            steps: taglia(.passi), activeEnergy: taglia(.energia), exerciseMinutes: taglia(.esercizio),
            sleepSamples: campioniSonno,
            intradayHeartRate: battito.filter { $0.end >= inizioLettura }, intradayActiveEnergy: energia,
            lastNightHeartRate: media(nelSonno.map(\.value)), lastNightVariability: media(hrvNotte),
            latestRestingHeartRate: ultimoRiposo, ageYears: base.eta, maxHeartRate: fcMassima)
        let r = SomaScoringEngine.compute(ingressi)

        let allenamenti = base.allenamenti.filter { $0.inizio >= giorno && $0.inizio < domani }
        var esclusi = allenamenti.map { ScoringNightWindow(start: $0.inizio, end: $0.fine) }
        if let n = r.lastNight ?? notte { esclusi.append(n) }
        let hrvGiorno: Double? = taglia(.hrv).last.flatMap { $0 }
        let hrvOggi = media(hrvNotte) ?? hrvGiorno
        let linea = ScoringIntradayStress.line(
            heartRate: battito, dayStart: giorno, now: ora, excluded: esclusi,
            hrv: hrvOggi, hrvBaseline: r.hrvBaseline.last ?? nil,
            restingHR: ultimoRiposo, maxHR: fcMassima)
        let nottata = r.lastNight.map { n in
            ScoringIntradayStress.line(heartRate: nelSonno, dayStart: n.start, now: n.end, excluded: [], hrv: hrvOggi, hrvBaseline: r.hrvBaseline.last ?? nil,
                                       restingHR: ultimoRiposo, maxHR: fcMassima)
        } ?? []

        // Senza la notte non c'è recupero, ma quanto spingere si può dire lo stesso dal carico.
        var obiettivoDa = r.recoveryToday == nil ? nil : r.strainTargetToday?.lowerBound
        var obiettivoA = r.recoveryToday == nil ? nil : r.strainTargetToday?.upperBound
        var stimato = false
        if obiettivoDa == nil {
            let quadro = Carico.quadro(Self.carico(base, fino: indice))
            let centro: Int? = switch quadro.stato {
            case .taratura: quadro.formaOggi > 1 ? 30 : nil
            case .calo, .picco: 40
            case .mantieni, .produttivo: 32
            case .affaticato: 20
            case .troppo: 12
            }
            if let centro { (obiettivoDa, obiettivoA, stimato) = (centro - 10, centro + 10, true) }
        }

        let finestre = SomaScoringEngine.nightWindows(from: campioniSonno, days: 15, now: ora, calendar: cal).compactMap { $0 }
        let picco = ScoringPeakDay.resolve(nights: finestre, now: ora, calendar: cal)

        let valori = Dictionary(uniqueKeysWithValues: Metrica.allCases.compactMap { m -> (String, Double)? in
            (base.serie(m)[indice]).map { (m.rawValue, $0) }
        })
        let g = Giornata(
            giorno: giorno, calcolata: ora,
            sforzo: r.strainToday, recupero: r.recoveryToday?.score, sonno: r.sleepScoreToday,
            // Senza la notte la carica del mattino sarebbe inventata.
            energia: r.lastNight == nil ? nil : r.energyToday.map { Int($0.current.rounded()) }, stress: r.stressToday,
            obiettivoDa: obiettivoDa, obiettivoA: obiettivoA,
            notti: r.nightsRecorded,
            termini: (r.recoveryToday?.terms ?? []).map { Termine(tipo: $0.kind.rawValue, punti: $0.points, valore: $0.value, base: $0.baseline) },
            notte: notteLetta(r, nelSonno: nelSonno, riposo: ultimoRiposo),
            bisognoStanotte: r.sleepNeedHoursToday,
            curvaEnergia: (r.lastNight == nil ? [] : r.energyToday?.points ?? []).map { Punto(ora: $0.date, valore: $0.level) },
            curvaStress: linea.map { Punto(ora: $0.start, valore: $0.value) },
            battito: sfoltisci(battito.filter { $0.start >= giorno }, minuti: 10),
            zone: zone(battito.filter { $0.start >= giorno }, fcMassima: fcMassima),
            parametri: parametri(base, indice: indice),
            valori: valori, allenamenti: allenamenti,
            ritmo: ritmo(r, picco: picco),
            stressVeglia: media(linea.map(\.value)).map { Int($0.rounded()) },
            stressSonno: media(nottata.map(\.value)).map { Int($0.rounded()) },
            obiettivoStimato: stimato)
        return (g, r)
    }

    /// Il carico di ogni giorno letto, fino a quello chiesto compreso.
    nonisolated private static func carico(_ base: Base, fino: Int? = nil) -> [Double] {
        var perGiorno = [Date: Double]()
        for a in base.allenamenti { perGiorno[Calendar.current.startOfDay(for: a.inizio), default: 0] += a.carico }
        return base.giorni.prefix((fino ?? base.giorni.count - 1) + 1).map { perGiorno[$0] ?? 0 }
    }

    nonisolated private static func notteLetta(_ r: ScoringResult, nelSonno: [ScoringTimedValue], riposo: Double?) -> Notte? {
        guard let n = r.lastNight, let dormite = r.sleepHours.last ?? nil, dormite > 0 else { return nil }
        let calo = ScoringNightDip.reading(samples: nelSonno, restingHR: riposo)
        return Notte(
            inizio: n.start, fine: n.end,
            fasi: r.lastNightStages.compactMap { f in
                Notte.Fase.Stadio(rawValue: f.stage).map { Notte.Fase(stadio: $0, inizio: f.start, fine: f.end) }
            },
            parti: r.sleepPartsToday.map { Notte.Parte(tipo: $0.kind.rawValue, punti: $0.points, quota: $0.share) },
            dormite: dormite, bisogno: (r.sleepNeedHours.last ?? nil) ?? r.sleepNeedHoursToday, debito: r.sleepDebtHoursToday,
            battito: sfoltisci(nelSonno, minuti: 5),
            battitoMedio: media(nelSonno.map(\.value)), battitoMinimo: nelSonno.map(\.value).min(), calo: calo?.percent)
    }

    nonisolated private static func ritmo(_ r: ScoringResult, picco: ScoringPeakDay?) -> Ritmo? {
        let sveglie = r.wakeHour.suffix(14).compactMap { $0 }.sorted()
        let letti = r.bedHour.suffix(14).compactMap { $0 }.sorted()
        guard sveglie.count >= 3, letti.count >= 3 else { return nil }
        let letto = letti[letti.count / 2]
        return Ritmo(letto: Formati.dentro24(letto), sveglia: sveglie[sveglie.count / 2],
                     ultimoCaffe: picco?.caffeineCutoffHour ?? Formati.dentro24(letto - 8),
                     picco: picco?.peakHour, allenamentoDa: picco?.training?.start, allenamentoA: picco?.training?.end)
    }

    nonisolated private static func parametri(_ base: Base, indice: Int) -> [Parametro] {
        [Metrica.hrv, .riposo, .respiro, .ossigeno, .polso, .temperatura].compactMap { m in
            let serie = base.serie(m)
            // Una misura mai arrivata non occupa posto.
            guard serie.contains(where: { $0 != nil }) else { return nil }
            let fascia = Parametro.fascia(Array(serie[max(0, indice - 30)..<indice]), margine: m.margine)
            return Parametro(metrica: m, valore: serie[indice], basso: fascia?.0, alto: fascia?.1)
        }
    }

    nonisolated static func media(_ v: [Double]) -> Double? { v.isEmpty ? nil : v.reduce(0, +) / Double(v.count) }

    nonisolated static func sfoltisci(_ v: [ScoringTimedValue], minuti: Double) -> [Punto] {
        let passo = minuti * 60
        return Dictionary(grouping: v) { ($0.start.timeIntervalSince1970 / passo).rounded(.down) }
            .map { k, l in Punto(ora: Date(timeIntervalSince1970: k * passo), valore: l.map(\.value).reduce(0, +) / Double(l.count)) }
            .sorted { $0.ora < $1.ora }
    }

    /// Ogni lettura vale fino alla successiva, al massimo cinque minuti.
    nonisolated static func zone(_ v: [ScoringTimedValue], fcMassima: Double) -> [Double] {
        var z = Array(repeating: 0.0, count: 6)
        let limiti = ZoneFC(massima: fcMassima)
        for (i, s) in v.enumerated() {
            let durata = i + 1 < v.count ? min(300, max(0, v[i + 1].start.timeIntervalSince(s.start))) : 60
            z[limiti.zona(s.value)] += durata
        }
        return z
    }

    nonisolated private static func storico(_ base: Base, _ r: ScoringResult, oggi: Giornata) -> Storico {
        let n = r.days
        func ultimi<T>(_ v: [T]) -> [T] { Array(v.suffix(n)) }
        func conOggi(_ serie: [Double?], _ v: Int?) -> [Double?] { serie.dropLast() + [v.map(Double.init)] }
        var s = Storico()
        s.giorni = ultimi(base.giorni)
        s.punteggi = [
            Punteggio.sforzo.rawValue: conOggi(r.strain, oggi.sforzo),
            Punteggio.recupero.rawValue: conOggi(r.recovery, oggi.recupero),
            Punteggio.sonno.rawValue: conOggi(r.sleepScore, oggi.sonno),
            Punteggio.energia.rawValue: conOggi(r.energyEnd, oggi.energia),
            Punteggio.stress.rawValue: conOggi(r.stress, oggi.stress),
        ]
        // Senza la notte il motore dà comunque un recupero vicino a metà: non è una misura.
        for p in [Punteggio.recupero, .energia] {
            s.punteggi[p.rawValue] = s.serie(p).enumerated().map { i, v in i < n - 1 && r.sleepHours[i] == nil ? nil : v }
        }
        for m in Metrica.allCases { s.metriche[m.rawValue] = ultimi(base.serie(m)) }
        s.dormite = r.sleepHours
        s.bisogno = r.sleepNeedHours
        s.debito = r.sleepDebtHours
        s.rem = r.remHours
        s.profondo = r.deepHours
        s.letto = r.bedHour
        s.sveglia = r.wakeHour
        s.carico = carico(base)
        s.allenamenti = base.allenamenti.reversed()
        s.eta = base.eta
        s.maschio = base.maschio
        s.altezza = base.altezza
        return s
    }

    // MARK: In sottofondo

    nonisolated static let compito = "perf.aggiorna"

    nonisolated static func registraCompito() {
        BGTaskScheduler.shared.register(forTaskWithIdentifier: compito, using: nil) { t in
            programma()
            let lavoro = Task {
                await Motore.s.aggiorna(subito: true)
                if !Task.isCancelled { t.setTaskCompleted(success: true) }
            }
            t.expirationHandler = {
                lavoro.cancel()
                t.setTaskCompleted(success: false)
            }
        }
    }

    nonisolated static func programma() {
        let r = BGAppRefreshTaskRequest(identifier: compito)
        r.earliestBeginDate = Date().addingTimeInterval(1800)
        try? BGTaskScheduler.shared.submit(r)
    }
}

extension Base {
    /// Un battito a riposo molto sopra il solito è un giorno senza orologio di notte, non cuore stanco.
    mutating func togliRiposiImpossibili() {
        let s = serie(.riposo), veri = s.compactMap { $0 }.sorted()
        guard veri.count >= 7 else { return }
        let mediana = veri[veri.count / 2]
        metriche[.riposo] = s.map { v in v.flatMap { $0 > mediana * 1.35 ? nil : $0 } }
    }
}

/// File sul telefono, cifrati da iOS finché non lo sblocchi la prima volta.
enum Archivio {
    private static func file(_ nome: String) -> URL {
        let cartella = URL.applicationSupportDirectory.appending(path: "Perf")
        try? FileManager.default.createDirectory(at: cartella, withIntermediateDirectories: true)
        return cartella.appending(path: "\(nome).json")
    }

    static func leggi<T: Decodable>(_ tipo: T.Type, _ nome: String) -> T? {
        guard let d = try? Data(contentsOf: file(nome)) else { return nil }
        return try? JSONDecoder().decode(tipo, from: d)
    }

    static func scrivi<T: Encodable>(_ v: T, _ nome: String) {
        guard let d = try? JSONEncoder().encode(v) else { return }
        try? d.write(to: file(nome), options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }
}
