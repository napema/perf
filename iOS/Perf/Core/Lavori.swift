import Foundation
import LifeModuli
import Observation

/// Le cose che si chiedono a Claude da un tasto: stimare un pasto, proporre idee, scrivere il menu, preparare
/// una seduta. Le fa il server di casa; qui si lascia la richiesta e si aspetta la risposta. Non cambia mai niente da solo.
@MainActor
@Observable
final class Lavori {
    static let s = Lavori()

    enum Tipo: String, Sendable { case stima, idee, menu, seduta }

    struct Idea: Identifiable, Hashable, Sendable {
        var nome: String
        var perche: String
        var cibi: [PonteLife.Cibo]
        var id: String { nome }
        var macro: PonteLife.Macro { cibi.reduce(PonteLife.Macro()) { $0 + $1.macro } }
    }

    struct Passo: Hashable, Sendable {
        var nome: String
        var quanto: String
    }

    struct Seduta: Hashable, Sendable {
        var tipo: String
        var titolo: String
        var sottotitolo: String
        var perche: String
        var attenzione: String
        var minuti: Int
        var km: Double?
        var data: String
        var ora: String?
        var passi: [Passo]
        var corta: String?
    }

    enum Esito: Sendable {
        case stima([PonteLife.Cibo], nota: String)
        case idee([Idea])
        /// Il menu nella forma che Life sa leggere.
        case menu(String, nota: String)
        case seduta(id: String, Seduta)
        case errore(String)
    }

    private static let chiave = "perf_lavori"
    @ObservationIgnored private var chieste: [J] = []

    var disponibile: Bool { Rete.s.connesso && Coach.s.collegato }

    func chiedi(_ tipo: Tipo, _ campi: [String: J]) async -> Esito {
        let id = UUID().uuidString.lowercased()
        var d = campi
        d["id"] = .str(id)
        d["tipo"] = .str(tipo.rawValue)
        d["quando"] = Self.ms
        chieste = Array((chieste + [.obj(d)]).suffix(3))
        do {
            // I pasti e il piano appena toccati devono essere già in Life quando Claude li guarda.
            await Invio.s.manda(subito: true)
            try await Coach.s.richiedi(["richieste": .arr(chieste)])
        } catch { return .errore("La richiesta non è partita: \(error.localizedDescription)") }
        let limite: Double = tipo == .stima || tipo == .idee ? 120 : 300
        guard let r = await aspetta(id, secondi: limite, finche: { $0.fatto.vero }) else {
            return .errore(Task.isCancelled ? "Fermata." : "Il server di casa non ha risposto. Riprova tra poco.")
        }
        if let e = r.errore.str { return .errore(e) }
        switch tipo {
        case .stima: return .stima(Self.cibi(r.voci), nota: r.nota.t)
        case .idee: return .idee(r.idee.list.map { Idea(nome: $0.nome.t, perche: $0.perche.t, cibi: Self.cibi($0.voci)) })
        case .menu: return .menu(J.obj(["giorni": r.giorni]).testoJSON, nota: r.nota.t)
        case .seduta: return .seduta(id: id, Self.seduta(r))
        }
    }

    /// La seduta preparata entra nel piano solo adesso. Torna che cosa è andato storto, se qualcosa va storto.
    func metti(_ id: String) async -> String? {
        do { try await Coach.s.richiedi(["applica": .obj(["id": .str(id), "quali": .arr([.str("m1")]), "quando": Self.ms])]) } catch { return error.localizedDescription }
        let r = await aspetta(id, secondi: 60) { $0.nelPiano.vero || $0.errore.vero }
        guard let r else { return "Il server di casa non ha risposto. Guarda nel piano prima di riprovare." }
        return r.nelPiano.vero ? nil : r.errore.str ?? "Non è entrata nel piano."
    }

    private static var ms: J { .num((Date().timeIntervalSince1970 * 1000).rounded()) }

    private func aspetta(_ id: String, secondi: Double, finche: (J) -> Bool) async -> J? {
        let fine = Date().addingTimeInterval(secondi)
        while !Task.isCancelled, Date() < fine {
            try? await Task.sleep(for: .seconds(2))
            guard let riga = try? await Rete.s.righe("atlas_meta", "select=valore&modulo=eq.allenamenti&chiave=eq.\(Self.chiave)", da: 0, a: 0).first else { continue }
            let mio = riga.valore[id]
            if !mio.isNull, finche(mio) { return mio }
        }
        return nil
    }

    private static func cibi(_ j: J) -> [PonteLife.Cibo] {
        j.list.map { PonteLife.Cibo(nome: $0.nome.t, porzione: $0.porzione.t, macro: .init(kcal: $0.kcal.d, p: $0["p"].d, c: $0["c"].d, g: $0["g"].d)) }
    }

    private static func seduta(_ r: J) -> Seduta {
        let s = r.seduta
        let corsa = s.passi.list.map { p -> Passo in
            if p.tipo.t == "ripeti" { return Passo(nome: "\(p.volte.int ?? 1) volte", quanto: p.passi.list.map { $0.nome.t.lowercased() }.joined(separator: ", ")) }
            let secondi = p.secondi.num ?? p.durataSec.num, metri = p.metri.num
            let quanto = metri.map { $0 >= 1000 ? "\(Formati.numero($0 / 1000, decimali: 1)) km" : "\(Formati.numero($0)) m" } ?? secondi.map { Formati.durata($0 / 3600) } ?? ""
            return Passo(nome: p.nome.str ?? "Tratto", quanto: quanto)
        }
        let pesi = s.esercizi.list.map { Passo(nome: $0.nome.t, quanto: "\($0.serieTarget.int ?? 3) x \($0.ripTarget.str ?? "10")") }
        let m = s.versioneMinima
        return Seduta(tipo: s.tipo.t, titolo: s.titolo.t, sottotitolo: s.sottotitolo.t, perche: s.perche.t, attenzione: r.attenzione.t, minuti: s.minuti.int ?? 0, km: s.km.num, data: s.data.t, ora: s.ora.str,
                      passi: corsa + pesi, corta: m.isNull ? nil : "\(m.titolo.t), \(m.minuti.int ?? 0) min")
    }
}
