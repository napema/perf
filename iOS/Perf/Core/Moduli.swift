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
    private(set) var sedute: [PonteLife.Seduta] = []

    /// A ogni cambio di sessione, e a ogni apertura.
    func collega() {
        let r = Rete.s
        PonteLife.collega(utente: r.sessione?.userId, email: r.sessione?.email, accesso: r.sessione?.access) { try await Rete.s.token() }
        if r.connesso { PonteLife.avvia { Moduli.s.cambiato() } }
    }

    func visibile(_ si: Bool) { PonteLife.visibile(si) }

    func uscito() {
        PonteLife.dimentica()
        collega()
        muscoli = []
        sedute = []
    }

    private func cambiato() {
        pronti = true
        muscoli = PonteLife.muscoli
        let c = Calendar.current, oggi = Date()
        let da = c.date(byAdding: .day, value: -7, to: oggi) ?? oggi, a = c.date(byAdding: .day, value: 14, to: oggi) ?? oggi
        sedute = PonteLife.sedute(da: Formati.iso(da), a: Formati.iso(a))
        // Le zone sono una scelta sola, quella di Life. Se cambiano si rifanno i conti.
        if let z = PonteLife.zone, z.limiti != Preferenze.limitiLife || z.fcMassima != Preferenze.fcMassimaLife {
            Preferenze.limitiLife = z.limiti
            Preferenze.fcMassimaLife = z.fcMassima
            Task { await Motore.s.aggiorna(subito: true) }
        }
    }

    /// La seduta del piano di oggi: prima quella ancora da fare.
    var sedutaDiOggi: PonteLife.Seduta? {
        let oggi = sedute.filter { $0.data == Formati.iso(Date()) }
        return oggi.first { !$0.fatta } ?? oggi.first
    }

    func giri(_ a: Allenamento) -> [PonteLife.Giro] {
        guard a.corsa, let km = a.km else { return [] }
        return PonteLife.giri(data: Formati.iso(a.inizio), km: km)
    }
}
