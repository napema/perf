import Foundation

// Quello che Life sa di allenamenti e mobilità, in tipi semplici: le pagine le disegna Perf.

public extension PonteLife {
    struct Seduta: Identifiable, Equatable, Sendable {
        public enum Stato: Sendable { case daFare, fatta, minima, saltata }
        public var id: String
        public var data: String
        public var ora: String?
        public var titolo: String
        public var perche: String?
        public var categoria: String
        /// Il colore della categoria, esadecimale.
        public var colore: String
        public var km: Double
        public var minuti: Double
        public var tapis: Bool
        public var haCorsa: Bool
        public var haPalestra: Bool
        public var fattaCorsa: Bool
        public var fattaPalestra: Bool
        public var stato: Stato
        public var esercizi: [Esercizio]
        /// Quanto è intenso ogni tratto di corsa, da 0 a 5, e quanto dura in secondi.
        public var tratti: [Tratto]
        public var haMinima: Bool
        public var minutiMinima: Int?
        public var mobilita: Attaccata?
        public var nota: String?
    }

    struct Esercizio: Equatable, Sendable, Hashable {
        public var nome: String
        public var quanto: String
    }

    struct Tratto: Equatable, Sendable {
        public var secondi: Double
        public var livello: Double
        public var colore: String
    }

    struct Attaccata: Equatable, Sendable {
        public var tipo: String
        public var titolo: String
        public var minuti: Int
    }

    struct Proposta: Equatable, Sendable, Identifiable {
        public var testo: String
        var tipo: String
        var a: String
        var b: String?
        public var id: String { testo }
    }

    struct Bozza: Equatable, Sendable {
        public var titolo: String
        public var fatte: Int
        public var totali: Int
    }

    struct Oggi: Equatable, Sendable {
        public var haPiano = false
        public var sedute: [Seduta] = []
        public var prossima: Seduta?
        public var bozza: Bozza?
        public var avvisi: [String] = []
        public var proposte: [Proposta] = []
        public var checkin = false
    }

    struct Giorno: Equatable, Sendable, Identifiable {
        public var data: String
        public var sedute: [Seduta]
        public var id: String { data }
    }

    struct Settimana: Equatable, Sendable {
        public var dal: String
        public var al: String
        public var blocco: String?
        public var fatte: Int
        public var previste: Int
        public var kmFatti: Double
        public var kmPrevisti: Double
        public var giorniGara: Int?
        public var nota: String?
        public var giorni: [Giorno]
    }

    struct Routine: Equatable, Sendable, Identifiable {
        public var id: String
        public var nome: String
        public var esercizi: [Esercizio]
        /// Quante serie in tutto.
        public var serie: Int
    }

    struct Seriata: Equatable, Sendable, Hashable, Identifiable {
        public struct Riga: Equatable, Sendable, Hashable {
            public var nome: String
            public var serie: [String]
            public var record: Bool
        }
        public var id: String
        public var titolo: String
        public var data: String
        public var minuti: Double
        public var chili: Double
        public var record: Int
        public var righe: [Riga]
    }

    struct Palestra: Equatable, Sendable {
        public var routine: [Routine] = []
        public var fatte: [Seriata] = []
        public var attenzione: String?
    }

    struct Ritmo: Equatable, Sendable, Identifiable {
        public var nome: String
        public var nota: String
        public var passo: String
        public var kmh: Double
        public var colore: String
        public var id: String { nome }
    }

    struct Corsa: Equatable, Sendable {
        public var obiettivo = ""
        public var stima5k: Double = 0
        public var traguardo: Double = 0
        public var data: String?
        public var stime: [Stima] = []
        public var ritmi: [Ritmo] = []
        public var daTest: String?

        public struct Stima: Equatable, Sendable, Identifiable {
            public var nome: String
            public var tempo: String
            public var id: String { nome }
        }
    }

    struct Mobilita: Equatable, Sendable {
        public var tipo = "quotidiano"
        public var minuti = 0
        public var esercizi = 0
        public var parti: [Parte] = []
        public var fattaOggi = false
        /// Vero se oggi è stato scritto a mano che si è corso o no.
        public var haCorso: Bool?
        public var ridotta = false
        public var diFila = 0
        public var totali = 0
        public var settimana = 1
        /// Gli ultimi 28 giorni, dal più vecchio.
        public var giorni: [Fatta] = []
        public var volumi: [Volume] = []

        public struct Parte: Equatable, Sendable, Identifiable {
            public var nome: String
            public var muscoli: String
            public var minuti: Int
            public var id: String { nome }
        }

        public struct Fatta: Equatable, Sendable, Identifiable {
            public var data: String
            public var si: Bool
            public var id: String { data }
        }

        public struct Volume: Equatable, Sendable, Identifiable {
            public var nome: String
            public var secondi: Double
            public var id: String { nome }
        }

        public var nome: String {
            switch tipo {
            case "post-corsa": "Dopo la corsa"
            case "loaded": "Sotto carico"
            case "minima": "Dose minima"
            default: "Quotidiana"
            }
        }

        public var spiegazione: String {
            switch tipo {
            case "post-corsa": "Hai corso: questa sostituisce la quotidiana, non si somma."
            case "loaded": "È il giorno di palestra. È allenamento vero: mai il giorno dopo le gambe."
            case "minima": "Per i giorni storti. Meglio due minuti che zero."
            default: "Sul tappeto, la sera. Non deve farti sudare."
            }
        }
    }

    /// Tutto quello che serve alla pagina Fitness, letto una volta per cambiamento.
    struct Foto: Equatable, Sendable {
        public var oggi = Oggi()
        public var palestra = Palestra()
        public var corsa = Corsa()
        public var mobilita = Mobilita()
        public init() {}
    }

    // MARK: Letture

    @MainActor
    static func foto(corsoOggi: Bool) -> Foto? {
        guard pronto else { return nil }
        let q = tra("coach.quadroV2", .str(Tempo.oggi()), .n(0))
        var f = Foto()
        f.oggi = leggiOggi(q)
        f.palestra = leggiPalestra(q)
        f.corsa = leggiCorsa(q)
        f.mobilita = leggiMobilita(corsoOggi: corsoOggi)
        return f
    }

    /// Zero è questa settimana, uno la prossima.
    @MainActor
    static func settimana(_ spostamento: Int) -> Settimana? {
        guard pronto else { return nil }
        let w = tra("regole.settimana", .str(Tempo.oggi()), .n(spostamento))
        guard !w.giorni.list.isEmpty else { return nil }
        let blocco = w.blocco.t
        return Settimana(
            dal: w.dal.t, al: w.al.t, blocco: blocco.count > 1 ? blocco : nil, fatte: w.fatte.int ?? 0, previste: w.previste.int ?? 0,
            kmFatti: w.kmFatti.d, kmPrevisti: w.kmPrevisti.d, giorniGara: w.giorniGara.int.flatMap { $0 > 0 ? $0 : nil }, nota: pieno(w.nota_coach),
            giorni: w.giorni.list.map { g in Giorno(data: g.data.t, sedute: g.sedute.list.map(seduta)) })
    }

    private static func pieno(_ j: J) -> String? { j.str.flatMap { $0.isEmpty ? nil : $0 } }

    private static func esercizi(_ j: J) -> [Esercizio] {
        j.list.map { e in Esercizio(nome: e.nome.t, quanto: "\(e.serieTarget.int ?? 3) x \(e.ripTarget.str ?? "10")") }
    }

    private static func seduta(_ s: J) -> Seduta {
        let tipo = s.tipo.t
        let corsa = tipo == "corsa" || tipo == "test" || tipo == "mista" || !s.passi.list.isEmpty || s.km.d > 0
        let palestra = tipo == "palestra" || tipo == "mista" || !s.esercizi.list.isEmpty
        let cat = s.categoria.isNull ? tra("regole.categoria", s) : s.categoria
        let c = s.conformita
        let stato: Seduta.Stato = switch s.stato.t {
        case "minima": .minima
        case "fatto": .fatta
        case "saltato": .saltata
        default:
            // Una seduta mista è fatta solo con tutte e due le parti.
            if corsa, palestra, c.stato.t == "giallo", !(c.corsaFatta.vero && c.palestraFatta.vero) { .daFare }
            else if ["verde", "giallo", "arancione"].contains(c.stato.t) { .fatta }
            else if s.data.t < Tempo.oggi() { .saltata }
            else { .daFare }
        }
        return Seduta(
            id: s.id.t, data: s.data.t, ora: pieno(s.ora), titolo: s.titolo.str ?? "Allenamento", perche: pieno(s.perche) ?? pieno(s.sottotitolo),
            categoria: cat.nome.t, colore: cat.colore.str ?? "#8E8E93", km: s.km.d, minuti: s.minuti.d, tapis: s.tapis.vero,
            haCorsa: corsa, haPalestra: palestra, fattaCorsa: c.corsaFatta.vero, fattaPalestra: c.palestraFatta.vero, stato: stato,
            esercizi: esercizi(s.esercizi),
            tratti: s.profilo.segmenti.list.map { Tratto(secondi: $0.durataSec.d, livello: $0.livello.d, colore: $0.colore.str ?? "#FF9500") },
            haMinima: !s.versioneMinima.isNull, minutiMinima: s.versioneMinima.minuti.int,
            mobilita: s.mobilita.isNull ? nil : Attaccata(tipo: s.mobilita.tipo.str ?? "post-corsa", titolo: s.mobilita.titolo.str ?? "Mobilità", minuti: s.mobilita.minuti.int ?? 10),
            nota: pieno(s.nota_coach))
    }

    private static func leggiOggi(_ q: J) -> Oggi {
        var o = Oggi()
        o.haPiano = !tra("coach.seduteVive").list.isEmpty
        o.sedute = q.seduteOggi.list.map(seduta)
        if !q.prossima.isNull { o.prossima = seduta(q.prossima) }
        if let b = BozzaStore.carica(), !b.esercizi.isEmpty {
            o.bozza = Bozza(titolo: b.titolo, fatte: b.esercizi.reduce(0) { $0 + $1.serie.filter(\.fatta).count }, totali: b.esercizi.reduce(0) { $0 + $1.serie.count })
        }
        let r = tra("regole.regoleOggi", .str(Tempo.oggi()))
        o.avvisi = r.avvisi.list.compactMap(\.str)
        o.proposte = r.proposte.list.map { Proposta(testo: $0.testo.t, tipo: $0.tipo.t, a: $0.a.t, b: $0.b.str) }
        o.checkin = Tempo.giornoSettimana(Tempo.oggi()) == 0 && (q.ultimoCheckin.data.str ?? "") < Tempo.piuGiorni(Tempo.oggi(), -2)
        return o
    }

    private static func leggiPalestra(_ q: J) -> Palestra {
        var p = Palestra()
        p.routine = q.routines.list.enumerated().map { i, r in
            Routine(id: r.id.str ?? "\(i)", nome: r.nome.t, esercizi: esercizi(r.esercizi), serie: r.esercizi.list.reduce(0) { $0 + ($1.serieTarget.int ?? 3) })
        }
        p.fatte = q.palestraLog.list.enumerated().map { i, l in
            Seriata(id: l.id.str ?? "\(i)", titolo: l.titolo.t, data: l.data.t, minuti: l.durataSec.d / 60, chili: l.volumeTotaleKg.d, record: l.prCount.int ?? 0,
                    righe: l.esercizi.list.compactMap { e in
                        let fatte = e.serie.list.filter { $0.fatta.vero && $0.tipo.t != "risc" }
                        guard !fatte.isEmpty else { return nil }
                        return Seriata.Riga(nome: e.nome.t, serie: fatte.map { s in
                            let kg = s.kg.d, rip = s.rip.int ?? 0
                            return kg > 0 ? "\(kg.formatted(.number.precision(.fractionLength(0...1)).locale(Locale(identifier: "it_IT")))) kg x \(rip)" : "\(rip)"
                        }, record: fatte.contains { $0.pr.vero })
                    })
        }
        if q.limitazioni.list.contains(where: { $0.attiva.vero && $0.zona.t == "spalla" }) { p.attenzione = "Spalla a riposo: gli esercizi a rischio restano fuori." }
        return p
    }

    private static func leggiCorsa(_ q: J) -> Corsa {
        var c = Corsa()
        let o = q.obiettivo, p = q.primati
        func tempo(_ j: J) -> String { tra("coach.mmss", j).t }
        c.obiettivo = o.nome.str ?? "5 km"
        c.stima5k = o.stima5k.d
        c.traguardo = o.tempoTargetSec.d
        c.data = pieno(o.dataTarget)
        c.daTest = pieno(o.ultimoTest.data)
        c.stime = [("1 km", p.stima1k), ("3 km", p.stima3k), ("5 km", p.stima5k), ("10 km", p.stima10k)].filter { $0.1.d > 0 }.map { Corsa.Stima(nome: $0.0, tempo: tempo($0.1)) }
        c.ritmi = q.ritmi.list.map { Ritmo(nome: $0.nome.t, nota: $0.nota.t, passo: $0.passo.t, kmh: $0.kmh.d, colore: $0.colore.str ?? "#8E8E93") }
        return c
    }

    private static let gruppi = [
        "gluteo": "Glutei", "anca-laterale": "Anca laterale", "quadricipite": "Quadricipiti", "obliqui": "Obliqui", "adduttori": "Adduttori", "femorali": "Femorali",
        "caviglia": "Caviglia", "caviglia-anca": "Caviglia e anca", "soleo": "Soleo", "addominali": "Addominali", "dorsali": "Dorsali", "spalle": "Spalle",
        "gran-dorsale": "Gran dorsale", "rotatori-anca": "Rotatori d'anca", "piriforme-gluteo": "Piriforme e gluteo", "collo-laterale": "Collo, di lato", "collo-scaleno": "Collo, scaleni",
    ]

    private static func leggiMobilita(corsoOggi: Bool) -> Mobilita {
        let stato = mob("ponte.getState"), iso = mob("sessione.oggiISO")
        let segnato = stato.giornoCorrente.data == iso ? stato.giornoCorrente : J.null
        let corso = segnato.isNull ? corsoOggi : segnato.haCorso.vero
        var m = Mobilita()
        m.haCorso = segnato.isNull ? nil : segnato.haCorso.vero
        m.ridotta = segnato.forza.t == "minima"
        m.tipo = segnato.forza.str ?? mob("sessione.tipoDelGiorno", stato, .bool(corso)).t
        let passi = mob("sessione.costruisciSessione", stato, .str(m.tipo)).passi
        m.minuti = max(1, Int((passi.list.reduce(0) { $0 + $1.durataSec.d } / 60).rounded()))
        m.esercizi = passi.list.count
        m.parti = mob("sessione.riepilogoModuli", passi).list.map {
            Mobilita.Parte(nome: $0.nome.t, muscoli: $0.muscoli.list.prefix(4).map(\.t).joined(separator: ", "), minuti: max(1, Int(($0.durataSec.d / 60).rounded())))
        }
        let fatte = Set(stato.storicoSessioni.list.map(\.data.t))
        m.fattaOggi = fatte.contains(iso.t)
        m.diFila = stato.streak.giorniConsecutivi.int ?? 0
        m.totali = stato.storicoSessioni.list.count
        m.settimana = mob("sessione.settimanaEffettiva", stato).int ?? 1
        m.giorni = (0..<28).map { i in
            let g = Tempo.piuGiorni(iso.t, i - 27)
            return Mobilita.Fatta(data: g, si: fatte.contains(g))
        }
        let recenti = Set((0..<7).map { Tempo.piuGiorni(iso.t, -$0) })
        var volumi: [String: Double] = [:]
        for s in stato.storicoSessioni.list where recenti.contains(s.data.t) {
            for (g, v) in s.volumePerGruppo.dict { volumi[g, default: 0] += v.d }
        }
        m.volumi = volumi.sorted { $0.value > $1.value }.map { v in
            Mobilita.Volume(nome: gruppi[v.key] ?? v.key.replacingOccurrences(of: "-", with: " ").capitalized, secondi: v.value)
        }
        return m
    }
}
