import Foundation
import Observation

/// Claude dentro Perf. Le parole le scrive Claude Code sul server di casa, con
/// l'abbonamento: qui si lasciano le domande e si leggono le risposte, nel
/// database di Life. Nessuna chiave di Claude sta nel telefono.
@MainActor
@Observable
final class Coach {
    static let s = Coach()

    struct Parola: Identifiable, Hashable, Codable, Sendable {
        var id: String
        var tipo: String
        var titolo: String
        var testo: String
        var quando: Date
    }

    struct Scambio: Identifiable, Hashable, Codable, Sendable {
        var id: String
        var domanda: String
        var risposta = ""
        var fatto = false
        var errore = false
        var quando: Date
        /// Le risposte pronte da toccare, quando c'è qualcosa da decidere.
        var scelte: [String]?
    }

    /// Una cosa che Claude ha imparato parlando.
    struct Ricordo: Identifiable, Hashable, Codable, Sendable {
        var id: String
        var testo: String
        var quando: Date
    }

    private struct Copia: Codable {
        var parole: [Parola] = []
        var scambi: [Scambio] = []
        var vivo: Date?
    }

    private static let modulo = "allenamenti"
    private static let mie = "perf_domande"
    private static let sue = "perf_claude"

    private(set) var parole: [Parola] = []
    private(set) var scambi: [Scambio] = []
    /// L'ultimo segno di vita del server.
    private(set) var vivo: Date?
    private(set) var ricordi: [Ricordo] = []
    /// Le richieste ancora vive: la riga è una sola, e una non deve cancellare l'altra.
    @ObservationIgnored private var richieste: [String: J] = [:]
    @ObservationIgnored private var lavoro: Task<Void, Never>?
    @ObservationIgnored private var giro: Task<Void, Never>?
    @ObservationIgnored private var nuova = false

    init() {
        guard let c = Archivio.leggi(Copia.self, "coach") else { return }
        (parole, scambi, vivo) = (c.parole, c.scambi, c.vivo)
    }

    /// Il server scrive almeno ogni dieci minuti.
    var collegato: Bool { vivo.map { Date().timeIntervalSince($0) < 25 * 60 } ?? false }
    /// Se non ha mai scritto, va ancora installato.
    var maiVisto: Bool { vivo == nil }
    var scrive: Bool { scambi.last.map { !$0.fatto } ?? false }

    /// L'ultimo consiglio di quel giorno.
    func parola(_ giorno: Date) -> Parola? { parole.last { Calendar.current.isDate($0.quando, inSameDayAs: giorno) } }

    // MARK: Leggere

    func leggi() async {
        guard Rete.s.connesso,
              let riga = try? await Rete.s.righe("atlas_meta", "select=valore&modulo=eq.\(Self.modulo)&chiave=eq.\(Self.sue)", da: 0, a: 0).first
        else { return }
        let v = riga.valore
        func data(_ j: J) -> Date { Date(timeIntervalSince1970: j.d / 1000) }
        if v.vivo.vero { vivo = data(v.vivo) }
        ricordi = v.ricordi.list.compactMap { x in x.testo.str.map { Ricordo(id: x.id.t, testo: $0, quando: data(x.quando)) } }
        let gia = Set(parole.map(\.id))
        let lette = v.consigli.list.compactMap { x -> Parola? in
            guard let id = x.id.str, let testo = x.testo.str, !testo.isEmpty else { return nil }
            return Parola(id: id, tipo: x.tipo.t, titolo: x.titolo.t, testo: testo, quando: data(x.quando))
        }
        if lette != parole { parole = lette }
        for x in v.chat.list {
            guard let i = scambi.firstIndex(where: { $0.id == x.id.t }), !scambi[i].fatto else { continue }
            scambi[i].risposta = x.testo.t
            scambi[i].errore = x.errore.vero
            scambi[i].scelte = x.scelte.list.compactMap(\.str)
            scambi[i].fatto = x.fatto.vero
        }
        scadute()
        Archivio.scrivi(Copia(parole: parole, scambi: Array(scambi.suffix(30)), vivo: vivo), "coach")
        if let p = lette.last, !gia.contains(p.id) {
            Riquadro.aggiorna()
            await Avvisi.claude(p)
        }
    }

    /// Una domanda senza risposta non resta appesa per sempre.
    private func scadute() {
        for i in scambi.indices where !scambi[i].fatto && Date().timeIntervalSince(scambi[i].quando) > 4 * 60 {
            scambi[i].fatto = true
            scambi[i].errore = true
            if scambi[i].risposta.isEmpty { scambi[i].risposta = "Il server di casa non ha risposto. Controlla che il servizio coach sia acceso." }
        }
    }

    /// Con l'app aperta un'occhiata ogni tanto, per i consigli che arrivano da soli.
    func visibile(_ si: Bool) {
        giro?.cancel()
        guard si else { return }
        giro = Task {
            while !Task.isCancelled {
                if lavoro == nil { await leggi() }
                await Letture.s.leggi()
                try? await Task.sleep(for: .seconds(Letture.s.attesa ? 4 : 45))
            }
        }
    }

    /// Ricomincia a guardare subito: è appena partita una richiesta.
    func guarda() { visibile(true) }

    func scrivi(_ chiave: String, _ valore: J) async throws {
        guard let utente = Rete.s.sessione?.userId else { throw ErroreRete(messaggio: "prima collega Life dal profilo.") }
        try await Rete.s.upsert("atlas_meta", [.obj([
            "user_id": .str(utente), "modulo": .str(Self.modulo), "chiave": .str(chiave), "up": .num((Date().timeIntervalSince1970 * 1000).rounded()), "valore": valore,
        ])], conflitto: "user_id,modulo,chiave")
    }

    func richiedi(_ nuove: [String: J]) async throws {
        richieste.merge(nuove) { _, n in n }
        try await scrivi(Self.mie, .obj(richieste))
    }

    // MARK: Chiedere

    func chiedi(_ domanda: String) {
        let testo = domanda.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !testo.isEmpty, !scrive else { return }
        let x = Scambio(id: UUID().uuidString.lowercased(), domanda: testo, quando: Date())
        let daCapo = nuova
        nuova = false
        scambi.append(x)
        lavoro = Task {
            defer { lavoro = nil }
            do {
                // Prima i numeri freschi: Claude li legge mentre risponde.
                await Invio.s.manda(subito: true)
                try await manda(x, daCapo: daCapo)
            } catch {
                chiude(x.id, "La domanda non è partita: \(error.localizedDescription)")
                return
            }
            while !Task.isCancelled, scambi.contains(where: { $0.id == x.id && !$0.fatto }) {
                try? await Task.sleep(for: .seconds(1.5))
                await leggi()
                scadute()
            }
        }
    }

    private func manda(_ x: Scambio, daCapo: Bool) async throws {
        let ms = (x.quando.timeIntervalSince1970 * 1000).rounded()
        let d: J = .obj(["id": .str(x.id), "testo": .str(String(x.domanda.prefix(2000))), "quando": .num(ms), "nuova": .bool(daCapo)])
        try await richiedi(["domande": .arr([d])])
    }

    private func chiude(_ id: String, _ testo: String) {
        guard let i = scambi.firstIndex(where: { $0.id == id }) else { return }
        scambi[i].risposta = testo
        scambi[i].errore = true
        scambi[i].fatto = true
    }

    /// Smette di aspettare: la risposta, se arriva, resta sul server.
    func ferma() {
        lavoro?.cancel()
        lavoro = nil
        if let x = scambi.last, !x.fatto { chiude(x.id, x.risposta.isEmpty ? "Fermata." : x.risposta) }
    }

    func ricomincia() {
        ferma()
        scambi = []
        nuova = true
        Archivio.scrivi(Copia(parole: parole, scambi: [], vivo: vivo), "coach")
    }

    /// Chi esce da Life non lascia qui le sue conversazioni.
    func uscito() {
        ricomincia()
        parole = []
        ricordi = []
        richieste = [:]
        vivo = nil
        Letture.s.uscito()
        Archivio.scrivi(Copia(), "coach")
    }
}
