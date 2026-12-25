import Foundation
import LifeModuli
import Observation

/// Allenamenti e Mobilità di Life, vivi dentro Perf. Perf ci mette la sessione e
/// ne prende zone, muscoli e piano; i dati restano quelli di Life.
@MainActor
@Observable
final class Moduli {
    static let s = Moduli()

    private(set) var pronti = false
    private(set) var muscoli: [PonteLife.Muscolo] = []

    /// A ogni cambio di sessione, e a ogni apertura.
    func collega() {
        let r = Rete.s
        PonteLife.collega(utente: r.sessione?.userId, email: r.sessione?.email, accesso: r.sessione?.access) { try await Rete.s.token() }
        if r.connesso { PonteLife.avvia { Moduli.s.cambiato() } }
    }

    func visibile(_ si: Bool) { PonteLife.visibile(si) }

    func uscito() {
        collega()
        PonteLife.dimentica()
        muscoli = []
    }

    private func cambiato() {
        pronti = true
        muscoli = PonteLife.muscoli
        // Le zone sono una scelta sola, quella di Life. Se cambiano si rifanno i conti.
        if let z = PonteLife.zone, z.limiti != Preferenze.limitiLife || z.fcMassima != Preferenze.fcMassimaLife {
            Preferenze.limitiLife = z.limiti
            Preferenze.fcMassimaLife = z.fcMassima
            Task { await Motore.s.aggiorna(subito: true) }
        }
    }

    func giri(_ a: Allenamento) -> [PonteLife.Giro] {
        guard a.corsa, let km = a.km else { return [] }
        return PonteLife.giri(data: Formati.iso(a.inizio), km: km)
    }
}
