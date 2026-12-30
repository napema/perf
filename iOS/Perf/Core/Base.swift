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
    var vo2Stimato = false
    /// Il battito del Fitbit letto da Google, per quando Salute è in ritardo.
    var battitoGoogle: [ScoringTimedValue] = []
    /// La serie della HRV è quella di Google: le letture in Salute sono di un altro orologio e non ci entrano.
    var hrvDaGoogle = false

    func serie(_ m: Metrica) -> [Double?] { metriche[m] ?? Array(repeating: nil, count: giorni.count) }
    var vuota: Bool { sonno.isEmpty && allenamenti.isEmpty && metriche.values.allSatisfy { $0.allSatisfy { $0 == nil } } }

    /// Gli allenamenti che contano: lo sport è solo del Garmin. Quelli visti dal Fitbit entrano se il Garmin
    /// non si usa da un mese; le sedute di Life e dell'iPhone restano.
    var sport: [Allenamento] { divisi.valgono }

    /// Quello che ha visto solo il Fitbit negli ultimi tre giorni: di solito Garmin Connect non l'ha ancora scritto in Salute.
    /// Le passeggiate le riconosce da solo, e non si aspettano.
    func attesi(_ adesso: Date = Date()) -> [Allenamento] {
        divisi.fuori.filter { $0.minuti >= 10 && !$0.simbolo.hasPrefix("figure.walk") && adesso.timeIntervalSince($0.inizio) < 3 * 86_400 }
    }

    private var divisi: (valgono: [Allenamento], fuori: [Allenamento]) {
        let garmin = allenamenti.filter { Polso($0.fonte) == .garmin }.map(\.inizio)
        func fuori(_ a: Allenamento) -> Bool { Polso(a.fonte) == .fitbit && garmin.contains { abs($0.timeIntervalSince(a.inizio)) < 30 * 86_400 } }
        return (allenamenti.filter { !fuori($0) }, allenamenti.filter(fuori))
    }

    /// Garmin e Fitbit non scrivono i minuti di esercizio: si ricavano dagli allenamenti.
    mutating func ricavaEsercizio() {
        guard serie(.esercizio).allSatisfy({ $0 == nil }) else { return }
        var minuti = [Date: Double]()
        for a in sport { minuti[Calendar.current.startOfDay(for: a.inizio), default: 0] += a.minuti }
        metriche[.esercizio] = giorni.map { minuti[$0] }
    }
}

/// Quello che è tornato da Salute, da un certo giorno in poi. Un pezzo che manca non è un pezzo vuoto:
/// con il telefono bloccato Salute non risponde, e "non lo so" non deve cancellare la notte già letta.
struct Lettura: Sendable {
    var giorni: [Date]
    var metriche: [Metrica: [Double?]] = [:]
    var sonno: [ScoringSleepSample]?
    var allenamenti: [Allenamento]?
    var eta: Double?
    var maschio: Bool?
    var altezza: Double?

    /// Nessuna domanda ha avuto risposta.
    var fallita: Bool { metriche.isEmpty && sonno == nil && allenamenti == nil }
    /// Tutte le domande hanno avuto risposta.
    var completa: Bool { metriche.count == Metrica.allCases.count && sonno != nil && allenamenti != nil }

    /// La notte comincia il giorno prima.
    static let anticipo: TimeInterval = 18 * 3600

    /// Mette il pezzo nuovo sopra quello che si sapeva già.
    func sopra(_ prima: Base?, giorni tutti: [Date]) -> Base {
        let da = giorni.first ?? .distantPast
        var b = Base(giorni: tutti, metriche: [:], sonno: [], allenamenti: [], eta: eta ?? prima?.eta, maschio: maschio ?? prima?.maschio, altezza: altezza ?? prima?.altezza)
        for m in Metrica.allCases {
            var valori = [Date: Double]()
            if let prima { for (g, v) in zip(prima.giorni, prima.serie(m)) { valori[g] = v } }
            if let nuovi = metriche[m] { for (g, v) in zip(giorni, nuovi) { valori[g] = v } }
            b.metriche[m] = tutti.map { valori[$0] }
        }
        let primo = tutti.first ?? .distantPast
        let taglio = da.addingTimeInterval(-Self.anticipo)
        let vecchie = (prima?.sonno ?? []).filter { $0.end > primo.addingTimeInterval(-Self.anticipo) }
        b.sonno = sonno.map { nuove in vecchie.filter { $0.end <= taglio } + nuove } ?? vecchie
        let fatti = (prima?.allenamenti ?? []).filter { $0.fine > primo }
        b.allenamenti = allenamenti.map { nuovi in
            let id = Set(nuovi.map(\.id))
            return Salute.senzaDoppioni(fatti.filter { $0.fine <= da && !id.contains($0.id) } + nuovi)
        } ?? fatti
        return b
    }
}

/// Chi ha scritto un dato: serve quando al polso ci sono due orologi.
enum Polso: Int, Sendable, Comparable {
    case altro, garmin, fitbit

    static func < (a: Polso, b: Polso) -> Bool { a.rawValue < b.rawValue }

    init(_ fonte: String) {
        let f = fonte.lowercased()
        #if DEBUG
        // Nelle prove i giorni inventati li scrive Perf: fa la parte dell'orologio.
        if Prova.attiva, f.contains("it.life.app") { self = .garmin; return }
        #endif
        // Il nome che si legge in Salute vale come l'identificativo: "Connect" è il Garmin, "Google Health" il Fitbit.
        self = f.contains("garmin") || f == "connect" ? .garmin : f.contains("fitbit") || f.contains("google") ? .fitbit : .altro
    }

    /// Due orologi insieme conterebbero due volte le stesse calorie e mescolerebbero due battiti: ogni ora ne parla
    /// uno solo, quello che ha visto più minuti. A pari merito resta quello dell'ora prima.
    /// Durante un allenamento vale chi l'ha registrato (`primo`), se non ha perso troppi minuti.
    static func unoSolo(_ v: [(ScoringTimedValue, String)], primo: Polso? = nil) -> [ScoringTimedValue] {
        guard Set(v.map(\.1)).count > 1 else { return v.map(\.0) }
        var esito: [ScoringTimedValue] = []
        var ultimo: String?
        for (_, ora) in Dictionary(grouping: v, by: { Int($0.0.start.timeIntervalSince1970 / 3600) }).sorted(by: { $0.key < $1.key }) {
            let fonti = Dictionary(grouping: ora, by: \.1)
            let coperto = fonti.mapValues { l in Set(l.map { Int($0.0.start.timeIntervalSince1970 / 300) }).count }
            let massimo = coperto.values.max() ?? 0
            let suo = primo.flatMap { p in p == .altro ? nil : fonti.keys.filter { Polso($0) == p && (coperto[$0] ?? 0) * 3 >= massimo * 2 }.max() }
            let scelta = suo ?? fonti.keys.max { a, b in
                (coperto[a] ?? 0, a == ultimo ? 1 : 0, Polso(a), a) < (coperto[b] ?? 0, b == ultimo ? 1 : 0, Polso(b), b)
            }
            ultimo = scelta
            esito += (scelta.flatMap { fonti[$0] } ?? []).map(\.0)
        }
        return esito.sorted { $0.start < $1.start }
    }

    /// Passo e battito si confrontano solo dallo stesso orologio: il bracciale legge la stessa corsa anche venti battiti più in alto.
    /// Se il Garmin ne ha almeno tre valgono le sue.
    static func confrontabili(_ v: [Allenamento]) -> [Allenamento] {
        let sue = v.filter { $0.fc != nil && Polso($0.fonte) == .garmin }
        return sue.count >= 3 ? sue : v
    }

    /// Una misura al giorno letta da più orologi: vale quella del più importante, e il passato dell'altro si allinea.
    /// Senza, il giorno in cui si cambia orologio il battito a riposo sembrerebbe salito o sceso da solo.
    /// Un orologio nuovo comanda dal terzo giorno: prima non si sa ancora di quanto è diverso.
    static func unaSerie(_ fonti: [String: [Double?]], giorni: Int) -> [Double?] {
        func posto(_ f: (key: String, value: [Double?])) -> (Int, Polso, String) { (f.value.count { $0 != nil } >= 3 ? 1 : 0, Polso(f.key), f.key) }
        let ordine = fonti.filter { $0.value.contains { $0 != nil } }.sorted { posto($0) > posto($1) }
        guard var esito = ordine.first?.value else { return Array(repeating: nil, count: giorni) }
        for (_, serie) in ordine.dropFirst() {
            // Solo i primi giorni insieme: dopo, l'orologio vecchio al polso soltanto per correre misura un riposo che non lo è.
            let scarti = zip(esito, serie).compactMap { a, b in a.flatMap { a in b.map { a - $0 } } }.prefix(14).sorted()
            // Meno di tre giorni insieme non dicono di quanto sono diversi: si confrontano le due settimane attorno al cambio.
            let sfasamento = scarti.count >= 3 ? scarti[scarti.count / 2] : Self.salto(da: serie, a: esito)
            for i in esito.indices where esito[i] == nil && serie.indices.contains(i) { esito[i] = serie[i].map { $0 + sfasamento } }
        }
        return esito
    }

    /// Chi cambia orologio da un giorno all'altro non ha giorni insieme. In due settimane un cuore a riposo si sposta poco:
    /// se il numero cambia di colpo è l'orologio. Oltre un quinto non ci si crede.
    private static func salto(da vecchia: [Double?], a nuova: [Double?]) -> Double {
        guard let inizio = nuova.firstIndex(where: { $0 != nil }) else { return 0 }
        let prima = vecchia.prefix(inizio).suffix(14).compactMap { $0 }.sorted(), dopo = nuova[inizio...].prefix(14).compactMap { $0 }.sorted()
        guard prima.count >= 5, dopo.count >= 3 else { return 0 }
        let centro = prima[prima.count / 2], scarto = dopo[dopo.count / 2] - centro
        return abs(scarto) <= centro / 5 ? scarto : 0
    }
}

extension Base {
    /// Una notte vista da due orologi è una notte sola, e vale quella del bracciale: la HRV è la sua.
    /// Se il bracciale ne ha perso un pezzo grosso, per esempio perché si è scaricato, resta quella dell'altro.
    mutating func unaNotteSola() {
        guard Set(sonno.map(\.source)).count > 1 else { return }
        var gruppi: [[ScoringSleepSample]] = [], fine = Date.distantPast
        for s in sonno.sorted(by: { $0.start < $1.start }) {
            if gruppi.isEmpty || s.start.timeIntervalSince(fine) > 7200 { gruppi.append([s]) } else { gruppi[gruppi.count - 1].append(s) }
            fine = max(fine, s.end)
        }
        sonno = gruppi.flatMap { g in
            let dormite = Dictionary(grouping: g, by: { Polso($0.source) }).mapValues { l in l.reduce(0) { $0 + max(0, $1.end.timeIntervalSince($1.start)) } }
            guard let sua = dormite[.fitbit], let altra = dormite.filter({ $0.key != .fitbit }).values.max(), sua >= altra * 0.7 else { return g }
            return g.filter { Polso($0.source) == .fitbit }
        }
    }
}

extension Base {
    /// La forma che va sul disco: iOS sveglia Perf da spenta e lascia pochi secondi, non bastano per rileggere sette mesi.
    struct Copia: Codable {
        struct Sonno: Codable {
            var s: String
            var a: Date
            var b: Date
            var f: String
        }

        var giorni: [Date]
        var metriche: [String: [Double?]]
        var sonno: [Sonno]
        var allenamenti: [Allenamento]
        var eta: Double?
        var maschio: Bool?
        var altezza: Double?
        /// Quando è stata riletta tutta la storia, e con quale battito massimo si è calcolato il carico.
        var pieno: Date
        var fcMassima: Double

        init(_ b: Base, pieno: Date, fcMassima: Double) {
            giorni = b.giorni
            metriche = Dictionary(uniqueKeysWithValues: b.metriche.map { ($0.key.rawValue, $0.value) })
            sonno = b.sonno.map { Sonno(s: $0.stage, a: $0.start, b: $0.end, f: $0.source) }
            allenamenti = b.allenamenti
            (eta, maschio, altezza) = (b.eta, b.maschio, b.altezza)
            (self.pieno, self.fcMassima) = (pieno, fcMassima)
        }

        var base: Base {
            Base(giorni: giorni, metriche: Dictionary(uniqueKeysWithValues: metriche.compactMap { k, v in Metrica(rawValue: k).map { ($0, v) } }),
                 sonno: sonno.map { ScoringSleepSample(stage: $0.s, start: $0.a, end: $0.b, source: $0.f) }, allenamenti: allenamenti, eta: eta, maschio: maschio, altezza: altezza)
        }
    }

    /// Quanti giorni rileggere: gli ultimi quattordici, perché un orologio può scaricare in ritardo, o di più se Perf è rimasta ferma.
    static func daRileggere(ultimo: Date?, giorni: [Date]) -> [Date] {
        guard let ultimo, let i = giorni.firstIndex(where: { $0 >= ultimo }) else { return giorni }
        return Array(giorni.suffix(max(14, giorni.count - i + 7)))
    }
}
