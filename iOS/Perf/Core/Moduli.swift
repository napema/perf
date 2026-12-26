import Foundation
import LifeModuli
import Observation
import UIKit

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
    /// I pasti di oggi con i bersagli del giorno.
    private(set) var pasti: PonteLife.FotoPasti?
    /// Le sedute di ogni giorno, dalla settimana scorsa alla prossima.
    private(set) var piano: [String: [PonteLife.Seduta]] = [:]
    /// Le sedute perse negli ultimi sette giorni, dalla più recente.
    private(set) var saltate: [PonteLife.Seduta] = []
    /// Sale a ogni novità di Life: chi legge a richiesta si aggiorna.
    private(set) var versione = 0
    @ObservationIgnored private var pesato = ""

    /// La prima seduta di oggi ancora aperta; se sono tutte fatte, l'ultima.
    var sedutaDiOggi: PonteLife.Seduta? {
        let s = piano[Formati.iso(Date())] ?? []
        return s.first { !$0.finita() && $0.stato != .saltata } ?? s.last
    }

    /// A ogni cambio di sessione, e a ogni apertura.
    func collega() {
        let r = Rete.s
        PonteLife.collega(utente: r.sessione?.userId, email: r.sessione?.email, accesso: r.sessione?.access) { try await Rete.s.token() }
        if r.connesso { PonteLife.avvia { Moduli.s.cambiato() } }
    }

    func visibile(_ si: Bool) { PonteLife.visibile(si) }

    /// Quando iOS sveglia Perf in sottofondo nessuno ha ancora acceso Life: senza sedute e pasti
    /// avvisi e widget direbbero che oggi non c'è niente.
    func attendi() async {
        guard !pronti, Rete.s.connesso else { return }
        if UIApplication.shared.applicationState == .background { PonteLife.visibile(false) }
        collega()
        for _ in 0..<32 where !pronti && !Task.isCancelled { try? await Task.sleep(for: .seconds(0.25)) }
    }

    /// Life c'è ma non ha ancora parlato: non si può dire "niente in programma".
    var muti: Bool { Rete.s.connesso && !pronti }

    func uscito() {
        collega()
        PonteLife.dimentica()
        muscoli = []
        foto = PonteLife.Foto()
        settimana = nil
        pasti = nil
        piano = [:]
        saltate = []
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
        portaPeso()
        let p = PonteLife.pasti()
        if p != pasti { pasti = p }
        let scorsa = PonteLife.settimana(-1)
        var giorni: [String: [PonteLife.Seduta]] = [:]
        for w in [scorsa, s, PonteLife.settimana(1)] { for g in w?.giorni ?? [] { giorni[g.data] = g.sedute } }
        if giorni != piano { piano = giorni }
        let perse = Self.perse([scorsa, s])
        if perse != saltate { saltate = perse }
        versione += 1
    }

    /// La pesata arrivata da Salute vale anche per i pasti: il numero è uno solo.
    private func portaPeso() {
        guard let u = Motore.s.storico.ultimo(.peso), Calendar.current.isDateInToday(u.giorno), pesato != Formati.iso(u.giorno), PonteLife.pasti()?.peso.pesatoOggi == false else { return }
        pesato = Formati.iso(u.giorno)
        _ = PonteLife.pesata((u.valore * 10).rounded() / 10)
    }

    private static func perse(_ settimane: [PonteLife.Settimana?]) -> [PonteLife.Seduta] {
        let da: String = Formati.iso(Date().addingTimeInterval(-7 * 86_400))
        let a: String = Formati.iso(Date())
        var trovate: [PonteLife.Seduta] = []
        for settimana in settimane {
            guard let settimana else { continue }
            for giorno in settimana.giorni {
                for x in giorno.sedute where x.stato == .saltata && x.data >= da && x.data <= a {
                    // Una corsa arrivata da Salute conta anche se Life non l'ha ancora vista.
                    if x.haCorsa, !x.haPalestra, let d = Formati.daISO(x.data), Motore.s.corsa(d) != nil { continue }
                    trovate.append(x)
                }
            }
        }
        return trovate.sorted { $0.data > $1.data }
    }

    func giri(_ a: Allenamento) -> [PonteLife.Giro] {
        guard a.corsa, let km = a.km else { return [] }
        return PonteLife.giri(data: Formati.iso(a.inizio), km: km)
    }
}
