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
    var id: String
    var nome: String
    var simbolo: String
    var recupero: Double?
    var sonno: Double?
    var si: Int
    var no: Int
    static let minimo = 5
    var pronto: Bool { si >= Self.minimo && no >= Self.minimo && (recupero != nil || sonno != nil) }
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
            func scarto(_ d: [Bool: [Double]]) -> Double? {
                guard let a = d[true], let b = d[false], a.count >= Effetto.minimo, b.count >= Effetto.minimo else { return nil }
                return a.reduce(0, +) / Double(a.count) - b.reduce(0, +) / Double(b.count)
            }
            return Effetto(id: id, nome: nome, simbolo: simbolo, recupero: scarto(r), sonno: scarto(s), si: quanti[true] ?? 0, no: quanti[false] ?? 0)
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
        return esito.sorted {
            let a = max(abs($0.recupero ?? 0), abs($0.sonno ?? 0)), b = max(abs($1.recupero ?? 0), abs($1.sonno ?? 0))
            return a == b ? $0.nome < $1.nome : a > b
        }
    }
}
