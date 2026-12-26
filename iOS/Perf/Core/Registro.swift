import Foundation
import Observation

/// Le ultime volte che Perf si è aggiornata, e perché. Da chiusa non si vede niente: questo è il solo modo per sapere se succede davvero.
@MainActor
@Observable
final class Registro {
    static let s = Registro()

    struct Voce: Codable, Hashable, Identifiable, Sendable {
        var quando: Date
        var perche: String
        /// Vero se l'app non era aperta.
        var daChiusa: Bool
        var riuscita: Bool
        var id: Date { quando }
    }

    private(set) var voci: [Voce]

    private init() { voci = Archivio.leggi([Voce].self, "registro") ?? [] }

    func segna(_ perche: String, daChiusa: Bool, riuscita: Bool) {
        voci = Self.aggiunte(voci, Voce(quando: Date(), perche: perche, daChiusa: daChiusa, riuscita: riuscita))
        Archivio.scrivi(voci, "registro")
    }

    /// Garmin scrive a pezzi: più dati nello stesso minuto sono una sola sincronizzazione.
    nonisolated static func aggiunte(_ voci: [Voce], _ v: Voce) -> [Voce] {
        var v = v, prima = voci
        if let u = voci.first, u.daChiusa == v.daChiusa, u.riuscita == v.riuscita, v.quando.timeIntervalSince(u.quando) < 90 {
            if !u.perche.contains(v.perche) { v.perche = "\(u.perche), \(v.perche)" } else { v.perche = u.perche }
            prima.removeFirst()
        }
        return Array(([v] + prima).prefix(40))
    }

    var ultimaDaChiusa: Voce? { voci.first { $0.daChiusa && $0.riuscita } }
}
