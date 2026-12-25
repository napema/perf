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
    /// Sedute, palestra, corsa e mobilità di Life, pronte da mostrare.
    private(set) var foto = PonteLife.Foto()
    private(set) var settimana: PonteLife.Settimana?
    /// Sale a ogni novità di Life: chi legge a richiesta si aggiorna.
    private(set) var versione = 0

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
        foto = PonteLife.Foto()
        settimana = nil
    }

    private func cambiato() {
        pronti = true
        leggi()
        // Le zone sono una scelta sola, quella di Life. Se cambiano si rifanno i conti.
        if let z = PonteLife.zone, z.limiti != Preferenze.limitiLife || z.fcMassima != Preferenze.fcMassimaLife {
            Preferenze.limitiLife = z.limiti
            Preferenze.fcMassimaLife = z.fcMassima
            Task { await Motore.s.aggiorna(subito: true) }
        }
    }

    /// Anche quando arrivano corse nuove da Salute: la mobilità dopo la corsa dipende da lì.
    func leggi() {
        guard pronti else { return }
        let nuovi = PonteLife.muscoli
        if nuovi != muscoli { muscoli = nuovi }
        if let f = PonteLife.foto(corsoOggi: Motore.s.corsa(Date()) != nil), f != foto { foto = f }
        let s = PonteLife.settimana(0)
        if s != settimana { settimana = s }
        versione += 1
    }

    func giri(_ a: Allenamento) -> [PonteLife.Giro] {
        guard a.corsa, let km = a.km else { return [] }
        return PonteLife.giri(data: Formati.iso(a.inizio), km: km)
    }
}
