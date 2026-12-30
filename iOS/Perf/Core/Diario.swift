import Foundation
import Observation

/// Una cosa che si può segnare nel diario.
struct Voce: Codable, Hashable, Identifiable {
    enum Tipo: String, Codable { case siNo, quantita, scala }
    enum Momento: String, Codable, CaseIterable {
        case giorno, sera
        var nome: String { self == .giorno ? "Durante il giorno" : "Prima di dormire" }
    }

    var id: String
    var nome: String
    var simbolo: String
    var tipo: Tipo
    var momento: Momento
    var unita: String = ""
    var passo: Double = 1
    /// Da questa quantità in su il giorno conta come un sì.
    var soglia: Double = 1

    static let iniziali: [Voce] = [
        Voce(id: "caffeina", nome: "Caffeina", simbolo: "cup.and.saucer.fill", tipo: .quantita, momento: .giorno, unita: "mg", passo: 80, soglia: 160),
        Voce(id: "acqua", nome: "Acqua", simbolo: "drop.fill", tipo: .quantita, momento: .giorno, unita: "ml", passo: 250, soglia: 2000),
        Voce(id: "umore", nome: "Umore", simbolo: "face.smiling.inverse", tipo: .scala, momento: .giorno, soglia: 4),
        Voce(id: "tensione", nome: "Giornata pesante", simbolo: "bolt.heart.fill", tipo: .siNo, momento: .giorno),
        Voce(id: "sole", nome: "Luce del sole al mattino", simbolo: "sun.max.fill", tipo: .siNo, momento: .giorno),
        Voce(id: "pisolino", nome: "Pisolino", simbolo: "powersleep", tipo: .siNo, momento: .giorno),
        Voce(id: "malato", nome: "Malato", simbolo: "facemask.fill", tipo: .siNo, momento: .giorno),
        Voce(id: "alcol", nome: "Alcol", simbolo: "wineglass.fill", tipo: .quantita, momento: .sera, unita: "bicchieri", passo: 1, soglia: 1),
        Voce(id: "cenaTardi", nome: "Cena tardi", simbolo: "fork.knife", tipo: .siNo, momento: .sera),
        Voce(id: "schermi", nome: "Schermi a letto", simbolo: "iphone", tipo: .siNo, momento: .sera),
        Voce(id: "lettura", nome: "Lettura", simbolo: "book.fill", tipo: .siNo, momento: .sera),
        Voce(id: "respirazione", nome: "Respirazione o meditazione", simbolo: "wind", tipo: .siNo, momento: .sera),
        Voce(id: "docciaCalda", nome: "Doccia calda", simbolo: "shower.fill", tipo: .siNo, momento: .sera),
        Voce(id: "camminaCena", nome: "Camminata dopo cena", simbolo: "figure.walk", tipo: .siNo, momento: .sera),
    ]
}

/// Quanto una voce sposta recupero, sonno, HRV o battito a riposo del giorno dopo.
struct Effetto: Identifiable, Hashable {
    /// Differenza media tra giorni sì e giorni no, con il margine di incertezza (Welch). Al 99 per cento e non al 95: si guardano
    /// tante abitudini su più misure, e con una soglia larga qualcuna sembrerebbe avere un effetto per puro caso.
    struct Scarto: Hashable {
        var valore: Double
        var margine: Double
        var mediaSi: Double
        var mediaNo: Double
        var da: Double { valore - margine }
        var a: Double { valore + margine }
        /// Vero quando l'intervallo non tocca lo zero.
        var chiaro: Bool { da > 0 || a < 0 }
    }

    struct Segnale: Hashable, Identifiable {
        var nome: String
        var scarto: Scarto
        var unita: String
        var meglioSu: Bool
        var sogliaPiccolo: Double
        /// Quanto deve cambiare perché la barra sia piena.
        var scala: Double
        var id: String { nome }
        /// Da -1 a 1: a destra aiuta, a sinistra frena, anche quando a migliorare è un numero che scende.
        var quota: Double { min(1, max(-1, (meglioSu ? 1 : -1) * scarto.valore / scala)) }
        var minuscolo: String { nome == "HRV" ? nome : nome.lowercased() }

        var benefico: Bool { meglioSu ? scarto.valore > 0 : scarto.valore < 0 }
        var rilevante: Bool { scarto.chiaro && abs(scarto.valore) >= sogliaPiccolo }
        /// Quanto pesa, per confrontare misure con unità diverse.
        var forza: Double { abs(scarto.valore) / sogliaPiccolo }
        var verdetto: String {
            if !scarto.chiaro { return "Incerto" }
            if abs(scarto.valore) < sogliaPiccolo { return "Neutro" }
            return benefico ? "Migliora" : "Peggiora"
        }

        var decimali: Int { unita == " h" ? 1 : meglioSu ? 0 : 1 }
        var testoScarto: String { "\(scarto.valore > 0 ? "+" : "")\(Formati.numero(scarto.valore, decimali: decimali))\(unita)" }
    }

    var id: String
    var nome: String
    var simbolo: String
    var gruppo: String? = nil
    var emoji: String? = nil
    var daLife: Bool = false
    var recupero: Scarto?
    var sonno: Scarto?
    var hrv: Scarto? = nil
    var riposo: Scarto? = nil
    /// Per il telefono contano anche quanto si dorme e quanto profondo.
    var ore: Scarto? = nil
    var profondo: Scarto? = nil
    var si: Int
    var no: Int
    static let minimo = 5
    var pronto: Bool { si >= Self.minimo && no >= Self.minimo && (recupero != nil || sonno != nil || hrv != nil || riposo != nil) }
    /// C'è un effetto vero, e abbastanza grande da contare.
    var chiaro: Bool { segnali.contains(where: \.rilevante) }

    var segnali: [Segnale] {
        var l: [Segnale] = []
        if let r = recupero { l.append(Segnale(nome: "Recupero", scarto: r, unita: "", meglioSu: true, sogliaPiccolo: 1, scala: 15)) }
        if let s = sonno { l.append(Segnale(nome: "Sonno", scarto: s, unita: "", meglioSu: true, sogliaPiccolo: 1, scala: 15)) }
        if let h = hrv { l.append(Segnale(nome: "HRV", scarto: h, unita: " ms", meglioSu: true, sogliaPiccolo: 1, scala: 15)) }
        if let b = riposo { l.append(Segnale(nome: "Battito a riposo", scarto: b, unita: " bpm", meglioSu: false, sogliaPiccolo: 0.5, scala: 6)) }
        if let o = ore { l.append(Segnale(nome: "Ore dormite", scarto: o, unita: " h", meglioSu: true, sogliaPiccolo: 0.25, scala: 1.5)) }
        if let p = profondo { l.append(Segnale(nome: "Sonno profondo", scarto: p, unita: " min", meglioSu: true, sogliaPiccolo: 5, scala: 30)) }
        return l
    }

    var migliorati: [Segnale] { segnali.filter { $0.rilevante && $0.benefico } }
    var peggiorati: [Segnale] { segnali.filter { $0.rilevante && !$0.benefico } }
    /// Dove finisce la barra di un'abitudine: quella della misura che si sposta di più.
    var quota: Double { principale?.quota ?? 0 }
    var positivo: Bool? { chiaro ? principale?.benefico : nil }

    var sintesi: String {
        func elenco(_ nomi: [String]) -> String {
            switch nomi.count {
            case 0: ""
            case 1: nomi[0]
            case 2: "\(nomi[0]) e \(nomi[1])"
            default: nomi.dropLast().joined(separator: ", ") + " e " + (nomi.last ?? "")
            }
        }
        let m = migliorati.map(\.minuscolo), p = peggiorati.map(\.minuscolo)
        if !m.isEmpty && p.isEmpty { return "Migliora: \(elenco(m))" }
        if m.isEmpty && !p.isEmpty { return "Peggiora: \(elenco(p))" }
        if !m.isEmpty && !p.isEmpty { return "Migliora: \(elenco(m)). Peggiora: \(elenco(p))" }
        return "Effetto non ancora chiaro"
    }

    /// Il segnale più forte fra quelli chiari (o fra tutti se nessuno è chiaro).
    var principale: Segnale? {
        (chiaro ? segnali.filter(\.rilevante) : segnali).max { $0.forza < $1.forza }
    }

    static func scarto(_ a: [Double], _ b: [Double]) -> Scarto? {
        guard a.count >= minimo, b.count >= minimo else { return nil }
        let n1 = Double(a.count), n2 = Double(b.count)
        let m1 = a.reduce(0, +) / n1, m2 = b.reduce(0, +) / n2
        let v1 = a.reduce(0) { $0 + ($1 - m1) * ($1 - m1) } / (n1 - 1)
        let v2 = b.reduce(0) { $0 + ($1 - m2) * ($1 - m2) } / (n2 - 1)
        let e1 = v1 / n1, e2 = v2 / n2, se2 = e1 + e2, diff = m1 - m2
        guard diff.isFinite, se2.isFinite else { return nil }
        if se2 <= 0 { return Scarto(valore: diff, margine: 0, mediaSi: m1, mediaNo: m2) }
        let denom = (e1 * e1) / (n1 - 1) + (e2 * e2) / (n2 - 1)
        let gradi = denom > 0 ? (se2 * se2) / denom : min(n1, n2) - 1
        let margine = t99(gradi) * se2.squareRoot()
        guard margine.isFinite else { return nil }
        return Scarto(valore: diff, margine: margine, mediaSi: m1, mediaNo: m2)
    }

    /// Valore critico bilaterale della t di Student al 99 per cento.
    static func t99(_ gradi: Double) -> Double {
        let tabella: [Double] = [
            63.6567, 9.9248, 5.8409, 4.6041, 4.0321, 3.7074, 3.4995, 3.3554, 3.2498, 3.1693,
            3.1058, 3.0545, 3.0123, 2.9768, 2.9467, 2.9208, 2.8982, 2.8784, 2.8609, 2.8453,
            2.8314, 2.8188, 2.8073, 2.7969, 2.7874, 2.7787, 2.7707, 2.7633, 2.7564, 2.7500,
        ]
        let g = max(1, gradi)
        if g <= Double(tabella.count) {
            let lo = Int(g.rounded(.down))
            let hi = min(tabella.count, lo + 1)
            let f = g - Double(lo)
            return tabella[lo - 1] + f * (tabella[hi - 1] - tabella[lo - 1])
        }
        let z = 2.57582930355
        let z3 = z * z * z, z5 = z3 * z * z
        return z + (z3 + z) / (4 * g) + (5 * z5 + 16 * z3 + 3 * z) / (96 * g * g)
    }
}

/// Il diario. Vive sul telefono e una copia sta in Life, così una nuova
/// installazione lo ritrova.
@MainActor
@Observable
final class Diario {
    static let s = Diario()

    struct Dati: Codable {
        var voci: [Voce] = Voce.iniziali
        /// Giorno, voce, valore. Una voce non toccata non c'è.
        var giorni: [String: [String: Double]] = [:]
        var modificato: Double = 0
        /// Le sensazioni scritte dopo un allenamento, con il suo identificativo di Salute.
        var note: [String: String]?
    }

    private(set) var dati: Dati
    @ObservationIgnored private var invio: Task<Void, Never>?

    private init() { dati = Archivio.leggi(Dati.self, "diario") ?? Dati() }

    /// La HRV della notte letta su Garmin Connect, che a Salute non la passa.
    nonisolated static let hrv = "hrv"

    var voci: [Voce] { dati.voci }
    func valore(_ voce: String, _ giorno: Date) -> Double? { dati.giorni[Formati.iso(giorno)]?[voce] }
    func segnate(_ giorno: Date) -> Int { dati.giorni[Formati.iso(giorno)]?.filter { $0.key != Self.hrv }.count ?? 0 }

    func segna(_ voce: String, _ valore: Double?, _ giorno: Date) {
        dati.giorni[Formati.iso(giorno), default: [:]][voce] = valore
        salva()
    }

    func aggiungi(_ voce: String, _ quanto: Double, _ giorno: Date = Date()) {
        segna(voce, max(0, (valore(voce, giorno) ?? 0) + quanto), giorno)
    }

    func nota(_ allenamento: String) -> String { dati.note?[allenamento] ?? "" }

    func scriviNota(_ testo: String, _ allenamento: String) {
        let pulito = testo.trimmingCharacters(in: .whitespacesAndNewlines)
        guard pulito != nota(allenamento) else { return }
        dati.note = (dati.note ?? [:]).merging([allenamento: pulito]) { _, b in b }
        if pulito.isEmpty { dati.note?[allenamento] = nil }
        salva()
    }

    func copiaIeri(_ giorno: Date) {
        guard let ieri = Calendar.current.date(byAdding: .day, value: -1, to: giorno), let prima = dati.giorni[Formati.iso(ieri)] else { return }
        // La HRV è una misura di quella notte: non si copia.
        dati.giorni[Formati.iso(giorno), default: [:]].merge(prima.filter { $0.key != Self.hrv }) { oggi, _ in oggi }
        salva()
    }

    func crea(_ nome: String, momento: Voce.Momento, simbolo: String = "sparkles", tipo: Voce.Tipo = .siNo, unita: String = "", passo: Double = 1, soglia: Double = 1) {
        let p = tipo == .quantita ? max(0.5, passo) : 1
        let s = tipo == .siNo ? 1 : tipo == .scala ? min(5, max(1, soglia)) : max(0.5, soglia)
        dati.voci.append(Voce(id: UUID().uuidString, nome: nome, simbolo: simbolo, tipo: tipo, momento: momento, unita: tipo == .quantita ? unita : "", passo: p, soglia: s))
        salva()
    }

    func togli(_ voce: String) {
        dati.voci.removeAll { $0.id == voce }
        salva()
    }

    func ripristina() {
        let gia = Set(dati.voci.map(\.id))
        dati.voci += Voce.iniziali.filter { !gia.contains($0.id) }
        salva()
    }

    private func salva() {
        dati.modificato = Date().timeIntervalSince1970 * 1000
        Archivio.scrivi(dati, "diario")
        invio?.cancel()
        invio = Task {
            try? await Task.sleep(for: .seconds(4))
            guard !Task.isCancelled else { return }
            await Invio.s.manda(subito: true)
        }
    }

    /// Prende la copia di Life se è più nuova di questa.
    func riprendi() async {
        guard let riga = try? await Rete.s.righe("riepiloghi", "select=dati&modulo=eq.perf_diario", da: 0, a: 0).first else { return }
        guard let copia = try? JSONDecoder().decode(Dati.self, from: riga.dati.copia.codificato), copia.modificato > dati.modificato else { return }
        var unita = copia
        // I giorni segnati solo qui non si perdono.
        unita.giorni.merge(dati.giorni) { life, _ in life }
        unita.note = (unita.note ?? [:]).merging(dati.note ?? [:]) { life, _ in life }
        dati = unita
        Archivio.scrivi(dati, "diario")
    }

    // MARK: Gli effetti

    /// Quello che si chiede: "Schermi a letto" lo vede già da sola l'automazione.
    var visibili: [Voce] { UsoTelefono.s.automazione == .attiva ? dati.voci.filter { $0.id != "schermi" } : dati.voci }

    @ObservationIgnored private var memoria: (chiave: Int, esito: [Effetto])?

    /// Le pagine li chiedono a ogni disegno: si rifanno solo quando cambia qualcosa che contano.
    func effetti(_ storico: Storico) -> [Effetto] {
        #if DEBUG
        if let finti = Prova.effetti { return finti }
        #endif
        var h = Hasher()
        h.combine(storico.giorni)
        h.combine([storico.serie(.recupero), storico.serie(.sonno), storico.serie(.hrv), storico.serie(.riposo), storico.serie(.passi)])
        h.combine([storico.letto, storico.dormite, storico.profondo])
        h.combine(storico.allenamenti.map(\.inizio))
        h.combine(dati.voci)
        h.combine(dati.giorni)
        h.combine(LifeDati.s.abitudini)
        h.combine(LifeDati.s.elencoAbitudini)
        h.combine(UsoTelefono.s.dati.sere)
        h.combine(UsoTelefono.s.finestraMinuti)
        let chiave = h.finalize()
        if let memoria, memoria.chiave == chiave { return memoria.esito }
        let esito = confronti(storico)
        memoria = (chiave, esito)
        return esito
    }

    /// Il giorno dopo un sì contro il giorno dopo un no, negli ultimi novanta
    /// giorni. Con meno di cinque giorni per parte non si dice niente.
    private func confronti(_ storico: Storico) -> [Effetto] {
        let giorni = storico.giorni.map { Formati.iso($0) }
        let recupero = storico.serie(.recupero), sonno = storico.serie(.sonno)
        let hrv = storico.serie(.hrv), riposo = storico.serie(.riposo)
        let haHrv = hrv.count == giorni.count, haRiposo = riposo.count == giorni.count
        guard giorni.count == recupero.count, giorni.count == sonno.count, giorni.count > 1 else { return [] }

        func confronta(_ id: String, _ nome: String, _ simbolo: String, gruppo: String? = nil, emoji: String? = nil, daLife: Bool = false, _ si: (Int) -> Bool?) -> Effetto {
            var r: [Bool: [Double]] = [:], s: [Bool: [Double]] = [:], h: [Bool: [Double]] = [:], b: [Bool: [Double]] = [:], quanti = [true: 0, false: 0]
            for i in 0..<(giorni.count - 1) {
                let rh = haHrv ? hrv[i + 1] : nil
                let rb = haRiposo ? riposo[i + 1] : nil
                guard let v = si(i), recupero[i + 1] != nil || sonno[i + 1] != nil || rh != nil || rb != nil else { continue }
                quanti[v, default: 0] += 1
                if let x = recupero[i + 1] { r[v, default: []].append(x) }
                if let x = sonno[i + 1] { s[v, default: []].append(x) }
                if let x = rh { h[v, default: []].append(x) }
                if let x = rb { b[v, default: []].append(x) }
            }
            return Effetto(
                id: id,
                nome: nome,
                simbolo: simbolo,
                gruppo: gruppo,
                emoji: emoji,
                daLife: daLife,
                recupero: Effetto.scarto(r[true] ?? [], r[false] ?? []),
                sonno: Effetto.scarto(s[true] ?? [], s[false] ?? []),
                hrv: Effetto.scarto(h[true] ?? [], h[false] ?? []),
                riposo: Effetto.scarto(b[true] ?? [], b[false] ?? []),
                si: quanti[true] ?? 0,
                no: quanti[false] ?? 0
            )
        }

        var esito = visibili.map { v in
            confronta(v.id, v.nome, v.simbolo) { i in dati.giorni[giorni[i]]?[v.id].map { $0 >= v.soglia } }
        }
        // Quello che si sa già senza segnarlo.
        let passi = storico.serie(.passi)
        if passi.count == giorni.count {
            let allenati = Set(storico.allenamenti.map { Formati.iso($0.inizio) })
            esito.append(confronta("auto.passi", "Più di 8.000 passi", "shoeprints.fill") { i in passi[i].map { $0 >= 8000 } })
            esito.append(confronta("auto.allenamento", "Giorno di allenamento", "figure.run") { i in passi[i] == nil ? nil : allenati.contains(giorni[i]) })
        }
        let letto = storico.letto
        if letto.count == giorni.count {
            esito.append(confronta("auto.letto", "A letto prima di mezzanotte", "bed.double.fill") { i in letto[i + 1].map { $0 < 24 } })
            let uso = giorni.map { UsoTelefono.s.rispettata($0, manuale: dati.giorni[$0]?[UsoTelefono.chiaveAuto]) }
            var tel = confronta(UsoTelefono.chiaveAuto, "Niente telefono prima di dormire", "iphone.slash", gruppo: "Automatica") { uso[$0] }
            // Quanto si dorme e quanto profondo: è lì che il telefono si vedrebbe per primo.
            func notte(_ v: [Double?], per k: Double = 1) -> Effetto.Scarto? {
                guard v.count == giorni.count else { return nil }
                func parte(_ si: Bool) -> [Double] { uso.indices.dropLast().compactMap { uso[$0] == si ? v[$0 + 1].map { $0 * k } : nil } }
                return Effetto.scarto(parte(true), parte(false))
            }
            tel.ore = notte(storico.dormite)
            tel.profondo = notte(storico.profondo, per: 60)
            esito.append(tel)
        }
        let fatte = LifeDati.s.abitudini
        let oggiISO = Formati.iso(Date())
        for a in LifeDati.s.elencoAbitudini {
            // Prima della creazione o della prima spunta l'abitudine non esisteva: quei giorni non sono dei no.
            let primoLog = fatte.filter { $0.value.contains(a.id) }.keys.min()
            let inizio = [primoLog, a.creata].compactMap { $0 }.min() ?? oggiISO
            esito.append(confronta("life.\(a.id)", a.nome, "checkmark.seal.fill", gruppo: a.gruppo ?? "Life", emoji: a.emoji, daLife: true) { i in
                giorni[i] < inizio ? nil : fatte[giorni[i]]?.contains(a.id) ?? false
            })
        }
        return esito.sorted {
            if $0.chiaro != $1.chiaro { return $0.chiaro }
            if $0.pronto != $1.pronto { return $0.pronto }
            let a = $0.principale?.forza ?? 0, b = $1.principale?.forza ?? 0
            return a == b ? $0.nome < $1.nome : a > b
        }
    }
}
