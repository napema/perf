import Foundation
import Observation

/// Traccia automaticamente quando usi il telefono e valuta, il giorno dopo,
/// se hai evitato lo schermo prima di andare a letto (ora di coricamento meno la finestra scelta).
/// Funziona in modo silenzioso tramite un'automazione di Comandi rapidi (origine "app")
/// e integra anche aperture/chiusure di Perf (origine "perf").
@MainActor
@Observable
final class UsoTelefono {
    static let s = UsoTelefono()
    nonisolated static let chiaveAuto = "auto.noTelefono"

    struct Evento: Codable, Hashable, Sendable {
        var ora: Date
        var origine: String
    }

    struct Dati: Codable, Sendable {
        var eventi: [Evento] = []
        var finestraMinuti: Int = 30
    }

    struct Esito: Equatable, Sendable {
        var rispettata: Bool
        var oraLetto: Date
        var ultimoUso: Date?
        var minutiPrima: Int?
        var origine: String?
        var manuale: Bool
    }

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

    var ultimoSegnaleApp: Date? {
        dati.eventi.last { $0.origine == "app" || $0.origine == "carica" }?.ora
    }

    var ultimoSegnale: Date? {
        dati.eventi.last?.ora
    }

    var automazioneAttiva: Bool {
        ultimoSegnaleApp != nil
    }

    private init() {
        dati = Archivio.leggi(Dati.self, "usoTelefono") ?? Dati()
    }

    /// Registra un momento d'uso del telefono. Eventi ravvicinati della stessa origine
    /// vengono accorpati tenendo l'orario più recente (es. apertura seguita dalla chiusura).
    func segna(origine: String = "app", ora: Date = Date()) {
        if let ultimo = dati.eventi.last, ultimo.origine == origine, abs(ora.timeIntervalSince(ultimo.ora)) < 45 {
            if ora > ultimo.ora {
                dati.eventi[dati.eventi.count - 1].ora = ora
            }
        } else {
            dati.eventi.append(Evento(ora: ora, origine: origine))
            if dati.eventi.count > 2, dati.eventi[dati.eventi.count - 2].ora > ora {
                dati.eventi.sort { $0.ora < $1.ora }
            }
        }
        let limite = ora.addingTimeInterval(-95 * 86_400)
        if let primo = dati.eventi.first, primo.ora < limite {
            dati.eventi.removeAll { $0.ora < limite }
        }
        Archivio.scrivi(dati, "usoTelefono")
    }

    /// Converte `bedHour` (ore sopra 24 se dopo mezzanotte) in un `Date` coerente con l'ora legale.
    nonisolated static func dataLetto(giornoSera: Date, oraLetto: Double, calendario: Calendar = .current) -> Date? {
        guard oraLetto.isFinite, (12...36).contains(oraLetto) else { return nil }
        let base = calendario.startOfDay(for: giornoSera)
        if oraLetto >= 24 {
            guard let domani = calendario.date(byAdding: .day, value: 1, to: base) else { return nil }
            return domani.addingTimeInterval((oraLetto - 24) * 3600)
        }
        return base.addingTimeInterval(oraLetto * 3600)
    }

    /// Valuta una singola notte guardando la finestra di `finestraMinuti` minuti prima di `oraLetto` (più 2 minuti di tolleranza).
    /// Per evitare falsi positivi quando l'automazione non è ancora configurata, restituisce `rispettata = true`
    /// solo se nelle 24 ore precedenti è arrivato almeno un segnale da "app" o "carica".
    nonisolated static func valuta(eventi: [Evento], oraLetto: Date, finestraMinuti: Int = 30) -> Esito? {
        let finestra = max(10, min(120, finestraMinuti))
        let inizio = oraLetto.addingTimeInterval(-Double(finestra) * 60)
        let fine = oraLetto.addingTimeInterval(120)
        if let inFinestra = eventi.filter({ $0.ora >= inizio && $0.ora <= fine }).max(by: { $0.ora < $1.ora }) {
            let minPrima = max(0, Int((oraLetto.timeIntervalSince(inFinestra.ora) / 60).rounded()))
            return Esito(rispettata: false, oraLetto: oraLetto, ultimoUso: inFinestra.ora, minutiPrima: minPrima, origine: inFinestra.origine, manuale: false)
        }
        let inizioGiorno = oraLetto.addingTimeInterval(-24 * 3600)
        let precedenti = eventi.filter { ($0.origine == "app" || $0.origine == "carica") && $0.ora >= inizioGiorno && $0.ora < inizio }
        guard let ultimo = precedenti.max(by: { $0.ora < $1.ora }) else { return nil }
        let minPrima = max(0, Int((oraLetto.timeIntervalSince(ultimo.ora) / 60).rounded()))
        return Esito(rispettata: true, oraLetto: oraLetto, ultimoUso: ultimo.ora, minutiPrima: minPrima, origine: ultimo.origine, manuale: false)
    }

    /// Esito per la sera scelta (rispetta eventuale scelta manuale nel Diario).
    func esito(giornoSera: Date, storico: Storico) -> Esito? {
        let calendario = Calendar.current
        let target = calendario.startOfDay(for: giornoSera)
        guard let i = storico.giorni.firstIndex(where: { calendario.isDate($0, inSameDayAs: target) }),
              i + 1 < storico.letto.count,
              let ora = storico.letto[i + 1],
              let dLetto = Self.dataLetto(giornoSera: target, oraLetto: ora, calendario: calendario) else {
            return nil
        }
        if let manuale = Diario.s.valore(Self.chiaveAuto, target) {
            let auto = Self.valuta(eventi: dati.eventi, oraLetto: dLetto, finestraMinuti: dati.finestraMinuti)
            return Esito(rispettata: manuale >= 1, oraLetto: dLetto, ultimoUso: auto?.ultimoUso, minutiPrima: auto?.minutiPrima, origine: "manuale", manuale: true)
        }
        return Self.valuta(eventi: dati.eventi, oraLetto: dLetto, finestraMinuti: dati.finestraMinuti)
    }

    /// Esito dell'ultima notte disponibile nello storico.
    func ultimaNotte(_ storico: Storico) -> Esito? {
        guard storico.giorni.count >= 2 else { return nil }
        let sera = storico.giorni[storico.giorni.count - 2]
        return esito(giornoSera: sera, storico: storico)
    }
}
