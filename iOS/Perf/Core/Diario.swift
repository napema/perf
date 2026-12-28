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

/// Quanto una voce sposta il recupero o il sonno del giorno dopo.
struct Effetto: Identifiable, Hashable {
    /// Differenza media tra giorni sì e giorni no, con margine di incertezza al 95 per cento (intervallo di Welch).
    struct Scarto: Hashable {
        var valore: Double
        var margine: Double
        var da: Double { valore - margine }
        var a: Double { valore + margine }
        /// Vero quando l'intervallo non tocca lo zero.
        var chiaro: Bool { da > 0 || a < 0 }
    }

    var id: String
    var nome: String
    var simbolo: String
    var recupero: Scarto?
    var sonno: Scarto?
    var si: Int
    var no: Int
    static let minimo = 5
    var pronto: Bool { si >= Self.minimo && no >= Self.minimo && (recupero != nil || sonno != nil) }
    var chiaro: Bool { (recupero?.chiaro ?? false) || (sonno?.chiaro ?? false) }

    static func scarto(_ a: [Double], _ b: [Double]) -> Scarto? {
        guard a.count >= minimo, b.count >= minimo else { return nil }
        let n1 = Double(a.count), n2 = Double(b.count)
        let m1 = a.reduce(0, +) / n1, m2 = b.reduce(0, +) / n2
        let v1 = a.reduce(0) { $0 + ($1 - m1) * ($1 - m1) } / (n1 - 1)
        let v2 = b.reduce(0) { $0 + ($1 - m2) * ($1 - m2) } / (n2 - 1)
        let e1 = v1 / n1, e2 = v2 / n2, se2 = e1 + e2, diff = m1 - m2
        guard diff.isFinite, se2.isFinite else { return nil }
        if se2 <= 0 { return Scarto(valore: diff, margine: 0) }
        let denom = (e1 * e1) / (n1 - 1) + (e2 * e2) / (n2 - 1)
        let gradi = denom > 0 ? (se2 * se2) / denom : min(n1, n2) - 1
        let margine = t95(gradi) * se2.squareRoot()
        guard margine.isFinite else { return nil }
        return Scarto(valore: diff, margine: margine)
    }

    /// Valore critico bilaterale della t di Student al 95 per cento.
    static func t95(_ gradi: Double) -> Double {
        let tabella: [Double] = [
            12.7062, 4.3027, 3.1824, 2.7764, 2.5706, 2.4469, 2.3646, 2.3060, 2.2622, 2.2281,
            2.2010, 2.1788, 2.1604, 2.1448, 2.1314, 2.1199, 2.1098, 2.1009, 2.0930, 2.0860,
            2.0796, 2.0739, 2.0687, 2.0639, 2.0595, 2.0555, 2.0518, 2.0484, 2.0452, 2.0423,
        ]
        let g = max(1, gradi)
        if g <= Double(tabella.count) {
            let lo = Int(g.rounded(.down))
            let hi = min(tabella.count, lo + 1)
            let f = g - Double(lo)
            return tabella[lo - 1] + f * (tabella[hi - 1] - tabella[lo - 1])
        }
        let z = 1.95996398454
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

    func crea(_ nome: String, momento: Voce.Momento) {
        dati.voci.append(Voce(id: UUID().uuidString, nome: nome, simbolo: "circle.hexagongrid.fill", tipo: .siNo, momento: momento))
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

    /// Il giorno dopo un sì contro il giorno dopo un no, negli ultimi novanta
    /// giorni. Con meno di cinque giorni per parte non si dice niente.
    func effetti(_ storico: Storico) -> [Effetto] {
        let giorni = storico.giorni.map { Formati.iso($0) }
        let recupero = storico.serie(.recupero), sonno = storico.serie(.sonno)
        guard giorni.count == recupero.count, giorni.count == sonno.count, giorni.count > 1 else { return [] }

        func confronta(_ id: String, _ nome: String, _ simbolo: String, _ si: (Int) -> Bool?) -> Effetto {
            var r: [Bool: [Double]] = [:], s: [Bool: [Double]] = [:], quanti = [true: 0, false: 0]
            for i in 0..<(giorni.count - 1) {
                guard let v = si(i), recupero[i + 1] != nil || sonno[i + 1] != nil else { continue }
                quanti[v, default: 0] += 1
                if let x = recupero[i + 1] { r[v, default: []].append(x) }
                if let x = sonno[i + 1] { s[v, default: []].append(x) }
            }
            return Effetto(
                id: id,
                nome: nome,
                simbolo: simbolo,
                recupero: Effetto.scarto(r[true] ?? [], r[false] ?? []),
                sonno: Effetto.scarto(s[true] ?? [], s[false] ?? []),
                si: quanti[true] ?? 0,
                no: quanti[false] ?? 0
            )
        }

        var esito = dati.voci.map { v in
            confronta(v.id, v.nome, v.simbolo) { i in dati.giorni[giorni[i]]?[v.id].map { $0 >= v.soglia } }
        }
        // Quello che si sa già senza segnarlo.
        let passi = storico.serie(.passi)
        let allenati = Set(storico.allenamenti.map { Formati.iso($0.inizio) })
        esito.append(confronta("auto.passi", "Più di 8.000 passi", "shoeprints.fill") { i in passi[i].map { $0 >= 8000 } })
        esito.append(confronta("auto.allenamento", "Giorno di allenamento", "figure.run") { i in passi[i] == nil ? nil : allenati.contains(giorni[i]) })
        let letto = storico.letto
        if letto.count == giorni.count {
            esito.append(confronta("auto.letto", "A letto prima di mezzanotte", "bed.double.fill") { i in letto[i + 1].map { $0 < 24 } })
        }
        let fatte = LifeDati.s.abitudini
        for (id, nome) in LifeDati.s.nomiAbitudini {
            // Prima della prima spunta l'abitudine non esisteva: quei giorni non sono dei no.
            guard let prima = fatte.filter({ $0.value.contains(id) }).keys.min() else { continue }
            esito.append(confronta("life.\(id)", nome, "checkmark.seal.fill") { i in giorni[i] < prima ? nil : fatte[giorni[i]]?.contains(id) ?? false })
        }
        func peso(_ e: Effetto) -> Double {
            let r = e.recupero, s = e.sonno
            if e.chiaro {
                return max(r?.chiaro == true ? abs(r!.valore) : 0, s?.chiaro == true ? abs(s!.valore) : 0)
            }
            return max(abs(r?.valore ?? 0), abs(s?.valore ?? 0))
        }
        return esito.sorted {
            if $0.chiaro != $1.chiaro { return $0.chiaro }
            if $0.pronto != $1.pronto { return $0.pronto }
            let a = peso($0), b = peso($1)
            return a == b ? $0.nome < $1.nome : a > b
        }
    }
}
