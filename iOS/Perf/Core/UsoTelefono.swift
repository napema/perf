import Foundation
import Observation
import UIKit

/// Capisce da solo se hai usato il telefono prima di dormire. Tre prove insieme: l'automazione di Comandi rapidi (app aperte
/// e chiuse), le aperture di Perf, e se il telefono era bloccato o no ogni volta che Salute sveglia Perf.
/// iOS non dà a un'app personale il tempo di utilizzo: quando le prove non bastano la sera resta "non sicura" e non conta.
@MainActor
@Observable
final class UsoTelefono {
    static let s = UsoTelefono()
    nonisolated static let chiaveAuto = "auto.noTelefono"

    struct Evento: Codable, Hashable, Sendable {
        var ora: Date
        /// "app" (aperta o chiusa, non si sa), "aperta", "chiusa", "perf", "perf.chiusa", "sblocco", "bloccato".
        var origine: String

        var bloccato: Bool { origine == "bloccato" }
        var chiude: Bool { origine == "chiusa" || origine == "perf.chiusa" }
        var automazione: Bool { ["app", "aperta", "chiusa"].contains(origine) }
    }

    /// Che cosa si sa di una sera. Resta anche quando i singoli segnali si buttano.
    struct Sera: Codable, Hashable, Sendable {
        var letto: Date
        var ultimo: Date?
        /// Quanto prima del sonno, zero se dopo.
        var minuti: Int?
        /// Vero se si sa che dopo l'ultimo segnale il telefono è rimasto fermo.
        var certa: Bool
        /// Quante volte nell'ultima ora prima di dormire.
        var ultimaOra: Int

        /// Nil quando non si può dire.
        func rispettata(_ finestra: Int) -> Bool? {
            if let minuti, minuti <= finestra { return false }
            return certa ? true : nil
        }
    }

    struct Nota: Identifiable, Sendable {
        var giorno: String
        var sera: Sera
        var id: String { giorno }
    }

    struct Dati: Codable, Sendable {
        var eventi: [Evento] = []
        var finestraMinuti: Int = 30
        /// Le sere già giudicate, per giorno della sera.
        var sere: [String: Sera]?
        /// Senza un codice il telefono risulta sempre sbloccato, e quel segnale non vale.
        var conCodice: Bool?
    }

    struct Esito: Equatable, Sendable {
        /// Nil: le prove non bastano.
        var rispettata: Bool?
        var oraLetto: Date
        var ultimoUso: Date?
        var minutiPrima: Int?
        var manuale: Bool
    }

    enum Automazione { case mancante, attiva, ferma }

    private(set) var dati: Dati

    var finestraMinuti: Int {
        get { dati.finestraMinuti }
        set {
            let v = min(120, max(10, newValue))
            guard v != dati.finestraMinuti else { return }
            dati.finestraMinuti = v
            Archivio.scrivi(dati, "usoTelefono")
        }
    }

    var ultimoSegnaleApp: Date? { dati.eventi.last(where: \.automazione)?.ora }

    /// Due giorni senza un'app aperta non esistono: vuol dire che l'automazione si è fermata.
    var automazione: Automazione {
        guard let ultimoSegnaleApp else { return dati.sere?.isEmpty == false ? .ferma : .mancante }
        return Date().timeIntervalSince(ultimoSegnaleApp) < 2 * 86_400 ? .attiva : .ferma
    }

    private init() { dati = Archivio.leggi(Dati.self, "usoTelefono") ?? Dati() }

    /// Segnali vicini della stessa origine sono uno solo, con l'ora più recente.
    func segna(origine: String = "app", ora: Date = Date()) {
        if let u = dati.eventi.last, u.origine == origine, abs(ora.timeIntervalSince(u.ora)) < 45 {
            dati.eventi[dati.eventi.count - 1].ora = max(ora, u.ora)
        } else {
            dati.eventi.append(Evento(ora: ora, origine: origine))
            dati.eventi.sort { $0.ora < $1.ora }
        }
        // I segnali servono finché la notte non è arrivata: poi resta il giudizio.
        dati.eventi.removeAll { $0.ora < ora.addingTimeInterval(-4 * 86_400) }
        Archivio.scrivi(dati, "usoTelefono")
    }

    /// Perf è stata svegliata da chiusa: il telefono in questo momento è in uso o no?
    func guarda() {
        let libero = UIApplication.shared.isProtectedDataAvailable
        if !libero { dati.conCodice = true }
        guard !libero || dati.conCodice == true else { return }
        segna(origine: libero ? "sblocco" : "bloccato")
    }

    /// Le ultime sere giudicate con l'ora vera in cui hai preso sonno. Si chiama a ogni lettura di Salute.
    func giudica(_ storico: Storico) {
        guard !dati.eventi.isEmpty, storico.letto.count == storico.giorni.count else { return }
        var sere = dati.sere ?? [:]
        for i in storico.giorni.indices.dropLast().suffix(4) {
            guard let ora = storico.letto[i + 1], let letto = Self.dataLetto(giornoSera: storico.giorni[i], oraLetto: ora),
                  // Una sera con i segnali in parte già buttati non si rigiudica.
                  letto.timeIntervalSinceNow > -3 * 86_400, let s = Self.sera(dati.eventi, letto: letto) else { continue }
            sere[Formati.iso(storico.giorni[i])] = s
        }
        if let limite = storico.giorni.first.map(Formati.iso) { sere = sere.filter { $0.key >= limite } }
        guard sere != dati.sere else { return }
        dati.sere = sere
        Archivio.scrivi(dati, "usoTelefono")
    }

    /// Converte l'ora di andare a letto (sopra 24 dopo mezzanotte) in una data, anche quando cambia l'ora legale.
    nonisolated static func dataLetto(giornoSera: Date, oraLetto: Double, calendario: Calendar = .current) -> Date? {
        guard oraLetto.isFinite, (12...36).contains(oraLetto) else { return nil }
        let base = calendario.startOfDay(for: giornoSera)
        guard oraLetto >= 24 else { return base.addingTimeInterval(oraLetto * 3600) }
        return calendario.date(byAdding: .day, value: 1, to: base)?.addingTimeInterval((oraLetto - 24) * 3600)
    }

    /// Quanto prima di dormire è stato l'ultimo uso. Un uso entro un'ora dopo l'inizio del sonno conta: chi guarda
    /// il telefono fermo a letto all'orologio sembra già addormentato.
    nonisolated static func sera(_ eventi: [Evento], letto: Date) -> Sera? {
        let finestra = eventi.filter { $0.ora > letto.addingTimeInterval(-86_400) && $0.ora <= letto.addingTimeInterval(3600) }
        let usi = finestra.filter { !$0.bloccato }
        guard let ultimo = usi.max(by: { $0.ora < $1.ora }) else { return nil }
        let minuti = max(0, Int((letto.timeIntervalSince(ultimo.ora) / 60).rounded()))
        // Un'app aperta e poi più niente può essere un video di un'ora: serve la prova che si è fermato.
        // Passando da un'app all'altra la chiusura e l'apertura arrivano insieme: quella chiusura non è una fine.
        let chiuso = ultimo.chiude && !usi.contains { !$0.chiude && abs($0.ora.timeIntervalSince(ultimo.ora)) < 5 }
        let fermo = finestra.contains { $0.bloccato && $0.ora > ultimo.ora }
        let certa = usi.contains(where: \.automazione) && (chiuso || fermo || minuti >= 120)
        // Senza l'automazione un uso visto vale, un uso non visto non dice niente.
        guard certa || usi.contains(where: \.automazione) || minuti <= 60 else { return nil }
        return Sera(letto: letto, ultimo: ultimo.ora, minuti: minuti, certa: certa, ultimaOra: usi.filter { $0.ora >= letto.addingTimeInterval(-3600) }.count)
    }

    /// Quello che conta per gli effetti: prima la scelta fatta a mano, poi le prove.
    func rispettata(_ giornoSera: String, manuale: Double?) -> Bool? {
        manuale.map { $0 >= 1 } ?? dati.sere?[giornoSera]?.rispettata(dati.finestraMinuti)
    }

    func esito(giornoSera: Date, storico: Storico) -> Esito? {
        guard let i = storico.indice(giornoSera), i + 1 < storico.letto.count, let ora = storico.letto[i + 1],
              let letto = Self.dataLetto(giornoSera: storico.giorni[i], oraLetto: ora) else { return nil }
        let s = dati.sere?[Formati.iso(giornoSera)], manuale = Diario.s.valore(Self.chiaveAuto, giornoSera)
        guard s != nil || manuale != nil else { return nil }
        return Esito(rispettata: rispettata(Formati.iso(giornoSera), manuale: manuale), oraLetto: letto, ultimoUso: s?.ultimo, minutiPrima: s?.minuti, manuale: manuale != nil)
    }

    /// Esito dell'ultima notte nello storico.
    func ultimaNotte(_ storico: Storico) -> Esito? {
        storico.giorni.dropLast().last.flatMap { esito(giornoSera: $0, storico: storico) }
    }

    /// Le ultime sere di cui si sa qualcosa, la più vecchia prima.
    func ultime(_ quante: Int) -> [Nota] {
        (dati.sere ?? [:]).sorted { $0.key < $1.key }.suffix(quante).map { Nota(giorno: $0.key, sera: $0.value) }
    }
}
