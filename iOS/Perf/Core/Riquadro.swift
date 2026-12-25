import Foundation
import WidgetKit

/// Tiene aggiornato il widget con la giornata di oggi.
@MainActor
enum Riquadro {
    static func aggiorna() {
        guard let g = Motore.s.oggi else { return }
        let parola = Coach.s.parola(g.giorno)
        let seduta = LifeDati.s.seduta(g.giorno)
        let f = FotoWidget(
            giorno: g.giorno, quando: g.calcolata, recupero: g.recupero, sonno: g.sonno, sforzo: g.sforzo, energia: g.energia,
            obiettivoDa: g.obiettivoDa, obiettivoA: g.obiettivoA, titolo: g.livello.titolo,
            seduta: seduta.map { $0.fatto ? "\($0.titolo), fatta" : $0.titolo },
            sedutaOra: seduta.flatMap { $0.tuttoIlGiorno || $0.fatto ? nil : Formati.ora($0.inizio) },
            aLetto: g.aLettoEntro.map { Formati.ora($0) },
            consiglio: parola?.testo ?? Intelligenza.s.consiglio(.oggi, g) ?? g.consiglioSforzo, consiglioDiClaude: parola != nil)
        if f.scrivi() { WidgetCenter.shared.reloadAllTimelines() }
    }
}
