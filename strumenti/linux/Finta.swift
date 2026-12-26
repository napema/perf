import CryptoKit
import Foundation
import HealthScoring
import LifeModuli
import Observation

// Le parti dell'app che su Linux non esistono, ridotte al minimo. Servono solo alle prove.

enum Config {
    static let supabaseUrl = "http://127.0.0.1:8787"
    static let supabaseKey = "prova"
}

enum Prova {
    enum Scenario { case fitbit }
    static let scenario: Scenario? = .fitbit
    static let attiva = true
    static let buona = Sessione(access: "prova", refresh: "prova", scade: 4_000_000_000, userId: "00000000-0000-4000-8000-000000000001", email: "prova@esempio.it")
    nonisolated(unsafe) static var sessione = buona
}

enum Portachiavi {
    static func leggi<T: Decodable>(_ tipo: T.Type, _ servizio: String) -> T? { nil }
    static func scrivi<T: Encodable>(_ v: T?, _ servizio: String) {}
}

/// In memoria, ma passando davvero da JSON: se una cosa non torna identica si vede qui.
enum Archivio {
    nonisolated(unsafe) private static var file: [String: Data] = [:]
    private static let blocco = NSLock()
    static func leggi<T: Decodable>(_ tipo: T.Type, _ nome: String) -> T? { blocco.withLock { file[nome] }.flatMap { try? JSONDecoder().decode(tipo, from: $0) } }
    static func scrivi<T: Encodable>(_ v: T, _ nome: String) {
        let d = try? JSONEncoder().encode(v)
        blocco.withLock { file[nome] = d }
    }
}

enum Intelligenza {
//PAGINA
}

enum Fonti {
//OROLOGIO
}

/// Dove porterebbe un tocco su un avviso.
@MainActor
final class Giro {
    static let s = Giro()
    var ultimo = ""
    func vai(_ pagina: String, _ id: String = "") { ultimo = "\(pagina)/\(id)" }
    func apri(_ u: URL) { ultimo = u.absoluteString }
}

@MainActor
final class Moduli {
    static let s = Moduli()
    var muscoli: [PonteLife.Muscolo] = []
    var settimana: PonteLife.Settimana?
    var pasti: PonteLife.FotoPasti?
    var piano: [String: [PonteLife.Seduta]] = [:]
    var saltate: [PonteLife.Seduta] = []
    var muti = false
//SEDUTA
    func collega() {}
    func uscito() {}
}

/// Il battito e le calorie minuto per minuto, che sul telefono darebbe Salute.
enum Salute {
    @TaskLocal static var minuti: @Sendable (Metrica, Date, Date) -> [ScoringTimedValue] = { _, _, _ in [] }
    static func campioni(_ m: Metrica, da: Date, a: Date) async -> [ScoringTimedValue] { minuti(m, da, a) }
//SALUTE
}

@MainActor
final class Motore {
    static let s = Motore()
    var storico = Storico()
    var oggi: Giornata?
    var orologio: Fonti.Orologio?
    var eta: EtaBiologica.Esito?
    func aggiorna(subito: Bool = false, tutto: Bool = false) async {}
//CORSA
//MOTORE
}
//FINITA
//GIUDIZIO
//BASE
