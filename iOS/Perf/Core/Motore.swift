import BackgroundTasks
import Foundation
import HealthScoring
import Observation
import UIKit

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
    /// Sta rileggendo Salute e rifacendo i conti.
    private(set) var ricalcola = false
    /// L'orologio visto in Salute e il suo ultimo dato.
    private(set) var orologio: Fonti.Orologio?
    /// Quello che si ricava solo leggendo il battito di ogni giorno: si riempie piano, in sottofondo.
    private(set) var extra: [String: Extra] = [:]
    /// Età e ritmo, fermi all'ultima domenica.
    private(set) var eta: EtaBiologica.Esito?
    /// Il giorno scelto in Oggi.
    var giorno = Calendar.current.startOfDay(for: Date())

    @ObservationIgnored private var base: Base?
    /// Come è arrivata da Salute, prima dei ritocchi: ci si mette sopra solo il pezzo nuovo.
    @ObservationIgnored private var grezza: Base?
    /// L'ultima volta che si è riletta tutta la storia, e con quale battito massimo.
    @ObservationIgnored private var pieno: Date?
    @ObservationIgnored private var fcUsata = 0.0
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
        calcolaEta()
        if !Preferenze.saluteChiesta { stato = .daCollegare }
    }

    struct Extra: Codable, Sendable {
        var stressVeglia: Double?
        var stressSonno: Double?
        /// Secondi in ogni zona, dalla 0 alla 5. Vuoto se quel giorno l'orologio non c'era.
        var zone: [Double]
        /// Di quanto è sceso il battito nel sonno, in percento.
        var calo: Double?
        /// Da quanto a quanto doveva stare lo sforzo.
        var obiettivo: [Int]?
    }

    private static func extra(_ g: Giornata) -> Extra {
        Extra(stressVeglia: g.stressVeglia.map(Double.init), stressSonno: g.stressSonno.map(Double.init), zone: g.zone, calo: g.notte?.calo,
              obiettivo: g.obiettivoDa.flatMap { a in g.obiettivoA.map { [a, $0] } })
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
        await aggiorna(subito: true, tutto: true)
    }

    /// Da chiamare a ogni apertura: ascolta Salute e legge quello che manca.
    func avvia() {
        guard Preferenze.saluteChiesta else { return }
        Salute.osserva { await Motore.s.arrivato($0) }
    }

    /// Salute ha un dato nuovo. In sottofondo iOS lascia pochi secondi: gli si chiede il tempo per finire.
    private func arrivato(_ dato: String) async {
        let tempo = TempoInPiu()
        if Self.inSottofondo { UsoTelefono.s.guarda() }
        await aggiorna(perche: dato)
        while inAttesa, !tempo.finito { try? await Task.sleep(for: .seconds(1)) }
        while let inCorso { await inCorso.value }
        if Self.inSottofondo { Self.programma() }
        tempo.basta()
    }

    /// L'automazione del telefono scatta quando si apre un'app, quindi a telefono sbloccato: il momento buono per leggere Salute.
    /// Al massimo una volta ogni quarto d'ora. Non passa da `arrivato`: un segnale di sblocco qui coprirebbe quello di app chiusa.
    func rinfresca() {
        guard Preferenze.saluteChiesta, inCorso == nil, letto.map({ Date().timeIntervalSince($0) > 900 }) ?? true, UIApplication.shared.isProtectedDataAvailable else { return }
        let tempo = TempoInPiu()
        Task {
            await aggiorna(perche: "telefono in uso")
            while let inCorso { await inCorso.value }
            if Self.inSottofondo { Self.programma() }
            tempo.basta()
        }
    }

    /// A ogni apertura: se Perf ha imparato a leggere cose nuove, iOS lo chiede una volta.
    func apri() async {
        guard Preferenze.saluteChiesta else { return }
        if await Salute.daRichiedere() { try? await Salute.chiediPermesso() }
        avvia()
        // Di solito si torna qui dopo aver sincronizzato l'orologio: si rilegge. Se Salute ha già svegliato Perf non si fa due volte.
        await aggiorna()
    }

    private static var inSottofondo: Bool { UIApplication.shared.applicationState == .background }

    /// Rilegge Salute. Chiamate vicine aspettano la stessa lettura. `tutto` rilegge anche i mesi passati.
    func aggiorna(subito: Bool = false, tutto: Bool = false, perche: String = "", google: Bool = true) async {
        guard Preferenze.saluteChiesta else { stato = .daCollegare; return }
        // Chi aspettava può trovare che un altro è già ripartito: si riguarda finché non è libero.
        while let inCorso { await inCorso.value }
        if !subito, let letturaBase {
            let passati = Date().timeIntervalSince(letturaBase)
            // Garmin scrive a pezzi: un dato arrivato subito dopo una lettura non si perde, si aspetta un attimo e si rilegge.
            if passati < 15 {
                guard !inAttesa else { return }
                inAttesa = true
                Task {
                    try? await Task.sleep(for: .seconds(16 - passati))
                    inAttesa = false
                    await aggiorna(perche: perche)
                }
                return
            }
        }
        let chiusa = Self.inSottofondo
        let lavoro = Task {
            let riuscita = await self.leggiTutto(subito: subito, tutto: tutto, perche: perche, chiusa: chiusa, google: google)
            if chiusa, !riuscita { Registro.s.segna(perche.isEmpty ? "iOS" : perche, daChiusa: true, riuscita: false) }
            // Va tolto prima che si sveglino gli altri, o riaspetterebbero un lavoro finito.
            self.inCorso = nil
        }
        inCorso = lavoro
        await lavoro.value
    }

    /// Falso se Salute non ha risposto.
    private func leggiTutto(subito: Bool, tutto: Bool, perche: String, chiusa: Bool, google: Bool) async -> Bool {
        if oggi == nil { stato = .legge }
        ricalcola = true
        defer { ricalcola = false }
        let adesso = Date()
        // Aprendo Perf si vedono subito i numeri di Salute: quelli di Google arrivano dopo, se sono nuovi.
        let prima = Google.s.dati.impronta
        async let fitbit: Void = google ? Google.s.aggiorna(subito: subito || tutto, massimo: chiusa ? 5 : subito ? 15 : 2) : ()
        guard let grezza = await rileggi(adesso, tutto: tutto, chiusa: chiusa) else {
            if oggi == nil { stato = .vuoto }
            return false
        }
        await fitbit
        if google, !chiusa, Google.s.legge {
            Task {
                while Google.s.legge { try? await Task.sleep(for: .milliseconds(200)) }
                if Google.s.dati.impronta != prima { await self.aggiorna(subito: true, google: false) }
            }
        }
        var nuova = Google.s.dati.sopra(grezza)
        nuova.unaNotteSola()
        nuova.ricavaEsercizio()
        nuova.togliRiposiImpossibili(adesso: adesso)
        nuova.stimaVO2()
        // Garmin e Apple misurano la HRV in modo diverso: quella scritta a mano vale solo se in Salute non ce n'è.
        if nuova.serie(.hrv).allSatisfy({ $0 == nil }) {
            nuova.metriche[.hrv] = nuova.giorni.map { Diario.s.valore(Diario.hrv, $0) }
        }
        base = nuova
        Preferenze.etaLetta = nuova.eta
        letturaBase = adesso
        let cal = Calendar.current
        let oggiInizio = cal.startOfDay(for: adesso)
        guard let (g, r) = await Self.calcola(nuova, giorno: oggiInizio, adesso: adesso) else { return false }
        storico = Self.storico(nuova, r, oggi: g)
        storico.lungo = nuova.lungo(adesso: adesso)
        UsoTelefono.s.giudica(storico)
        giornate = [oggiInizio: g]
        extra[Formati.iso(oggiInizio)] = Self.extra(g)
        calcolaEta()
        Moduli.s.leggi()
        letto = adesso
        stato = .pronto
        // Passata la mezzanotte, chi guardava oggi continua a guardare oggi.
        if giorno == ultimoOggi || giorno > oggiInizio { giorno = oggiInizio }
        ultimoOggi = oggiInizio
        if !cal.isDate(giorno, inSameDayAs: oggiInizio) { await carica(giorno) }
        Archivio.scrivi(Copia(storico: storico, oggi: g), "copia")
        if let o = await Fonti.orologio() {
            orologio = o
            Preferenze.appOrologio = o.app
            Archivio.scrivi(o, "orologio")
        }
        if chiusa || !perche.isEmpty { Registro.s.segna(perche.isEmpty ? "iOS" : perche, daChiusa: chiusa, riuscita: true) }
        // I numeri sono pronti: il resto è Life e Claude, e non deve sembrare che si stia ancora calcolando.
        ricalcola = false
        // Da chiusa iOS può fermare tutto fra un momento: prima partono i numeri e il widget, poi il resto.
        if chiusa {
            Riquadro.aggiorna()
            await Invio.s.manda(subito: true)
        }
        await LifeDati.s.aggiorna()
        await Moduli.s.attendi()
        await Invio.s.manda(subito: chiusa)
        await Coach.s.leggi()
        await Letture.s.leggi()
        await Avvisi.aggiorna()
        Riquadro.aggiorna()
        if !chiusa { riempi() }
        return true
    }

    /// Salute con il pezzo nuovo sopra quello che si sapeva: i mesi passati si rileggono una volta al giorno.
    /// Nil se non ha risposto a niente, o se non c'è proprio nessun dato.
    private func rileggi(_ adesso: Date, tutto: Bool, chiusa: Bool) async -> Base? {
        if grezza == nil, !tutto, let c = Archivio.leggi(Base.Copia.self, "base") { (grezza, pieno, fcUsata) = (c.base, c.pieno, c.fcMassima) }
        let giorni = Salute.giorni(adesso)
        let fcMassima = Preferenze.fcMassima(eta: grezza?.eta ?? Preferenze.etaLetta)
        // Il carico dei mesi passati è stato calcolato con quel battito massimo: se cambia si rifà tutto.
        let recente = pieno.map { adesso.timeIntervalSince($0) < (chiusa ? 7 : 1) * 86_400 && adesso >= $0 } ?? false
        let basta = !tutto && grezza != nil && recente && abs(fcMassima - fcUsata) < 0.5
        let l = await Salute.leggi(basta ? Base.daRileggere(ultimo: grezza?.giorni.last, giorni: giorni) : giorni, adesso: adesso)
        guard !l.fallita else { return nil }
        let b = l.sopra(grezza, giorni: giorni)
        guard !b.vuota else { return nil }
        grezza = b
        if !basta, l.completa {
            (pieno, fcUsata) = (adesso, Preferenze.fcMassima(eta: b.eta))
            Archivio.scrivi(Base.Copia(b, pieno: adesso, fcMassima: fcUsata), "base")
        }
        return b
    }

    /// Stress e zone dei giorni passati, un giorno alla volta. Quelli già pieni non si rifanno.
    private func riempi() {
        let arrivato = orologio?.ultimo ?? Date()
        // Si rifà quando cambia giorno, o quando l'orologio ha scaricato parecchie ore tutte insieme.
        // Alzando il numero si rifanno anche i giorni già pieni.
        let fino = UserDefaults.standard.double(forKey: "perf.riempito3"), prima = fino == 0
        guard let base, arrivato.timeIntervalSince1970 - fino > 6 * 3600 else { return }
        UserDefaults.standard.set(arrivato.timeIntervalSince1970, forKey: "perf.riempito3")
        Task(priority: .utility) {
            for d in base.giorni.suffix(30).reversed() {
                let chiave = Formati.iso(d)
                let vecchio = extra[chiave]
                let recente = Date().timeIntervalSince(d) < 3 * 86_400
                if !prima, !recente, vecchio?.stressVeglia != nil { continue }
                guard let (g, _) = await Self.calcola(base, giorno: d, adesso: Date()) else { continue }
                extra[chiave] = Self.extra(g)
            }
            // Più indietro servono solo le zone, per l'età: basta il battito, una volta per giorno.
            let massima = Preferenze.fcMassima(eta: base.eta)
            let medi = base.serie(.battito)
            for (i, d) in base.giorni.enumerated().dropLast(30).reversed() where extra[Formati.iso(d)] == nil {
                let fine = Calendar.current.date(byAdding: .day, value: 1, to: d) ?? d
                let battito = await Salute.campioni(.battito, da: d, a: fine)
                // Con il telefono bloccato la lettura torna vuota: quel giorno si riprova.
                if battito.isEmpty, medi[i] != nil { continue }
                extra[Formati.iso(d)] = Extra(zone: battito.isEmpty ? [] : Self.zone(battito, fcMassima: massima))
                // L'app può chiudersi a metà: quello che è fatto resta.
                if i % 20 == 0 { Archivio.scrivi(extra, "extra") }
            }
            Archivio.scrivi(extra, "extra")
            calcolaEta()
        }
    }

    /// La corsa di quel giorno, se l'orologio l'ha mandata.
    func corsa(_ giorno: Date) -> Allenamento? {
        storico.allenamenti.first { $0.corsa && $0.minuti >= 5 && Calendar.current.isDate($0.inizio, inSameDayAs: giorno) }
    }

    private func calcolaEta() { eta = EtaBiologica.calcola(storico, zone: extra.mapValues(\.zone)) }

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

        // Bastano le notti della finestra: con sette mesi di sonno ogni giorno costerebbe troppo.
        let primaNotte = base.giorni[da].addingTimeInterval(-18 * 3600)
        let campioniSonno = base.sonno.filter { $0.start < ora && $0.end > primaNotte }
        let notte = SomaScoringEngine.lastNight(from: campioniSonno, now: ora, calendar: cal)
        let inizioLettura = min(notte?.start ?? giorno, giorno)
        async let battitoLetto = Salute.campioni(.battito, da: inizioLettura, a: ora)
        async let energiaLetta = Salute.campioni(.energia, da: inizioLettura, a: ora)
        async let hrvLetta = Salute.campioni(.hrv, da: inizioLettura, a: ora)
        let battitoSalute = await battitoLetto, energia = await energiaLetta, hrv = await hrvLetta
        let gBattito = base.battitoGoogle.filter { $0.start >= inizioLettura && $0.start <= ora }
        let battito: [ScoringTimedValue] = {
            guard !gBattito.isEmpty else { return battitoSalute }
            guard let ultimoSalute = battitoSalute.map(\.start).max() else { return gBattito }
            guard let ultimoGoogle = gBattito.map(\.start).max(), ultimoGoogle.timeIntervalSince(ultimoSalute) > 900 else { return battitoSalute }
            return Polso.unoSolo(battitoSalute.map { ($0, "salute") } + gBattito.map { ($0, Google.fonte) })
        }()

        let nelSonno = notte.map { n in battito.filter { $0.start >= n.start && $0.start <= n.end } } ?? []
        // Se la HRV arriva da Google vale il suo numero del giorno, lo stesso del confronto: quella in Salute è di un altro orologio.
        let hrvNotte = base.hrvDaGoogle ? [] : notte.map { n in hrv.filter { $0.start >= n.start && $0.start <= n.end }.map(\.value) } ?? []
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

        // Il motore riusa l'ultima notte che trova, anche di due giorni prima: qui vale solo quella appena passata.
        let notteVera = r.lastNight.map { cal.isDate($0.end, inSameDayAs: giorno) } ?? false
        let recupero = notteVera ? r.recoveryToday : nil

        let allenamenti = base.sport.filter { $0.inizio >= giorno && $0.inizio < domani }
        // Lo stress si misura da fermo: qui conta anche la corsa che ha visto solo il Fitbit.
        var esclusi = base.allenamenti.filter { $0.inizio >= giorno && $0.inizio < domani }.map { ScoringNightWindow(start: $0.inizio, end: $0.fine) }
        if let n = r.lastNight ?? notte { esclusi.append(n) }
        let hrvGiorno: Double? = taglia(.hrv).last.flatMap { $0 }
        let hrvOggi = media(hrvNotte) ?? hrvGiorno
        let linea = ScoringIntradayStress.line(
            heartRate: battito, dayStart: giorno, now: ora, excluded: esclusi,
            hrv: hrvOggi, hrvBaseline: r.hrvBaseline.last ?? nil,
            restingHR: ultimoRiposo, maxHR: fcMassima)
        let nottata = (notteVera ? r.lastNight : nil).map { n in
            ScoringIntradayStress.line(heartRate: nelSonno, dayStart: n.start, now: n.end, excluded: [], hrv: hrvOggi, hrvBaseline: r.hrvBaseline.last ?? nil,
                                       restingHR: ultimoRiposo, maxHR: fcMassima)
        } ?? []

        // Senza la notte non c'è recupero, ma quanto spingere si può dire lo stesso dal carico.
        var obiettivoDa = recupero == nil ? nil : r.strainTargetToday?.lowerBound
        var obiettivoA = recupero == nil ? nil : r.strainTargetToday?.upperBound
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
        let stressVeglia = media(linea.map(\.value)).map { Int($0.rounded()) }
        let g = Giornata(
            giorno: giorno, calcolata: ora,
            sforzo: r.strainToday, recupero: recupero?.score, sonno: notteVera ? r.sleepScoreToday : nil,
            // Senza la notte la carica del mattino sarebbe inventata.
            energia: notteVera ? r.energyToday.map { Int($0.current.rounded()) } : nil, stress: notteVera ? r.stressToday : stressVeglia,
            obiettivoDa: obiettivoDa, obiettivoA: obiettivoA,
            notti: r.nightsRecorded,
            termini: (recupero?.terms ?? []).map { Termine(tipo: $0.kind.rawValue, punti: $0.points, valore: $0.value, base: $0.baseline) },
            notte: notteLetta(r, nelSonno: nelSonno, riposo: ultimoRiposo),
            bisognoStanotte: r.sleepNeedHoursToday,
            curvaEnergia: (notteVera ? r.energyToday?.points ?? [] : []).map { Punto(ora: $0.date, valore: $0.level) },
            curvaStress: linea.map { Punto(ora: $0.start, valore: $0.value) },
            battito: sfoltisci(battito.filter { $0.start >= giorno }, minuti: 10),
            zone: zone(battito.filter { $0.start >= giorno }, fcMassima: fcMassima),
            parametri: parametri(base, indice: indice),
            valori: valori, allenamenti: allenamenti,
            ritmo: ritmo(r, picco: picco),
            stressVeglia: stressVeglia,
            stressSonno: media(nottata.map(\.value)).map { Int($0.rounded()) },
            obiettivoStimato: stimato)
        return (g, r)
    }

    /// Il carico di ogni giorno letto, fino a quello chiesto compreso.
    nonisolated private static func carico(_ base: Base, fino: Int? = nil) -> [Double] {
        var perGiorno = [Date: Double]()
        for a in base.sport { perGiorno[Calendar.current.startOfDay(for: a.inizio), default: 0] += a.carico }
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
        let gruppi: [Double: [ScoringTimedValue]] = Dictionary(grouping: v) { ($0.start.timeIntervalSince1970 / passo).rounded(.down) }
        let punti: [Punto] = gruppi.map { k, l in
            let somma: Double = l.reduce(0) { $0 + $1.value }
            return Punto(ora: Date(timeIntervalSince1970: k * passo), valore: somma / Double(l.count))
        }
        return punti.sorted { $0.ora < $1.ora }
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
        for p in [Punteggio.recupero, .energia, .stress] {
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
        s.allenamenti = base.sport.reversed()
        s.attesi = base.attesi()
        s.eta = base.eta
        s.maschio = base.maschio
        s.altezza = base.altezza
        s.vo2Stimato = base.vo2Stimato
        return s
    }

    // MARK: In sottofondo

    nonisolated static let compito = "perf.aggiorna"

    nonisolated static func registraCompito() {
        BGTaskScheduler.shared.register(forTaskWithIdentifier: compito, using: .main) { t in
            programma()
            MainActor.assumeIsolated {
                // Il compito si chiude una volta sola: o ha finito, o iOS ha detto basta.
                var chiuso = false
                func chiudi(_ riuscito: Bool) {
                    guard !chiuso else { return }
                    chiuso = true
                    t.setTaskCompleted(success: riuscito)
                }
                let lavoro = Task {
                    UsoTelefono.s.guarda()
                    await Motore.s.aggiorna(subito: true, perche: "controllo di iOS")
                    chiudi(true)
                }
                t.expirationHandler = {
                    lavoro.cancel()
                    Task { @MainActor in chiudi(false) }
                }
            }
        }
    }

    nonisolated static func programma() {
        let r = BGAppRefreshTaskRequest(identifier: compito)
        r.earliestBeginDate = Date().addingTimeInterval(900)
        try? BGTaskScheduler.shared.submit(r)
    }
}

extension Base {
    /// Un battito a riposo molto sopra il solito è un giorno senza orologio di notte, non cuore stanco.
    /// Se la notte manca davvero basta poco sopra il solito: quel numero viene dalla sola veglia.
    mutating func togliRiposiImpossibili(adesso: Date) {
        let s = serie(.riposo), veri = s.compactMap { $0 }.sorted()
        guard veri.count >= 7 else { return }
        let mediana = veri[veri.count / 2]
        let notti = SomaScoringEngine.nightWindows(from: sonno, days: giorni.count, now: adesso)
        metriche[.riposo] = s.enumerated().map { i, v in
            let conNotte = notti.indices.contains(i) && notti[i] != nil
            return v.flatMap { $0 > mediana * (conNotte ? 1.35 : 1.12) ? nil : $0 }
        }
    }

    /// Garmin non passa il VO2 max a Salute. Dalle corse si stima bene: il passo dice quanto ossigeno
    /// costa quello sforzo (Daniels), il battito quale parte del massimo era.
    mutating func stimaVO2() {
        guard serie(.vo2).allSatisfy({ $0 == nil }) else { return }
        let riposi = serie(.riposo).compactMap { $0 }.sorted()
        let riposo = riposi.isEmpty ? Carico.fcRiposo : riposi[riposi.count / 2]
        let massima = Preferenze.fcMassima(eta: eta)
        guard massima > riposo + 40 else { return }
        let prove = Polso.confrontabili(allenamenti).compactMap { a -> (Date, Double)? in
            guard a.corsa, a.minuti >= 10, let km = a.km, km >= 2, let fc = a.fc else { return nil }
            let v = km * 1000 / a.minuti, quota = (fc - riposo) / (massima - riposo)
            // Sotto i 110 metri al minuto è cammino, e la formula non vale.
            guard v > 110, (0.5...0.97).contains(quota) else { return nil }
            let massimo = (-4.6 + 0.182258 * v + 0.000104 * v * v - 3.5) / quota + 3.5
            return (25...85).contains(massimo) ? (a.inizio, massimo) : nil
        }
        guard prove.count >= 3 else { return }
        let c = Calendar.current
        metriche[.vo2] = giorni.map { g in
            guard prove.contains(where: { c.isDate($0.0, inSameDayAs: g) }), let fine = c.date(byAdding: .day, value: 1, to: g) else { return nil }
            let ultime = prove.filter { $0.0 < fine && $0.0 > fine.addingTimeInterval(-60 * 86_400) }.map(\.1).sorted()
            return ultime.count >= 3 ? ultime[ultime.count / 2] : nil
        }
        vo2Stimato = serie(.vo2).contains { $0 != nil }
    }

    /// La storia intera, solo quello che serve all'età.
    func lungo(adesso: Date) -> Storico.Lungo {
        let c = Calendar.current
        var l = Storico.Lungo(giorni: giorni)
        for m in [Metrica.riposo, .passi, .vo2, .peso, .grasso] { l.metriche[m.rawValue] = serie(m) }
        let notti = SomaScoringEngine.nightWindows(from: sonno, days: giorni.count, now: adesso)
        let perGiorno = Dictionary(grouping: sonno.filter { $0.stage != "awake" }) { c.startOfDay(for: $0.end) }
        for (i, g) in giorni.enumerated() {
            guard notti.indices.contains(i), let n = notti[i] else {
                l.dormite.append(nil)
                l.meta.append(nil)
                continue
            }
            // Due fonti che hanno visto la stessa notte contano una volta: si sommano i pezzi uniti.
            let ieri = c.date(byAdding: .day, value: -1, to: g) ?? g
            let pezzi = ((perGiorno[ieri] ?? []) + (perGiorno[g] ?? [])).filter { $0.end > n.start && $0.start < n.end }.sorted { $0.start < $1.start }
            var secondi = 0.0, fino = n.start
            for p in pezzi where p.end > fino {
                secondi += p.end.timeIntervalSince(max(fino, p.start))
                fino = p.end
            }
            l.dormite.append(secondi > 3600 ? min(14, secondi / 3600) : nil)
            // Il centro della notte in ore dalla mezzanotte, negativo se cade prima.
            l.meta.append(n.start.addingTimeInterval(n.end.timeIntervalSince(n.start) / 2).timeIntervalSince(g) / 3600)
        }
        var minuti = [Date: Double]()
        for a in allenamenti where a.nome == "Forza" || a.nome == "Addominali" { minuti[c.startOfDay(for: a.inizio), default: 0] += a.minuti }
        l.forza = giorni.map { minuti[$0] ?? 0 }
        return l
    }
}

/// Il permesso di finire un lavoro anche se l'app è in sottofondo. Dura una trentina di secondi, poi iOS lo toglie.
@MainActor
private final class TempoInPiu {
    private var id = UIBackgroundTaskIdentifier.invalid
    private(set) var finito = false

    init() {
        id = UIApplication.shared.beginBackgroundTask(withName: "perf.salute") { MainActor.assumeIsolated { self.basta() } }
    }

    func basta() {
        finito = true
        guard id != .invalid else { return }
        UIApplication.shared.endBackgroundTask(id)
        id = .invalid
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
