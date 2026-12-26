import CryptoKit
import Foundation
import HealthScoring

// Le parti dell'app che su Linux non esistono, ridotte al minimo. Servono solo alle prove dei conti e del collegamento a Google.

enum Config { static let supabaseUrl = "http://127.0.0.1:8787" }

enum Prova {
    enum Scenario { case fitbit }
    static let scenario: Scenario? = .fitbit
    static let attiva = true
}

struct ErroreRete: LocalizedError {
    let messaggio: String
    var codice = 0
    var accessoPerso: Bool { [400, 401, 403].contains(codice) }
    var errorDescription: String? { messaggio }
}

enum Portachiavi {
    static func leggi<T: Decodable>(_ tipo: T.Type, _ servizio: String) -> T? { nil }
    static func scrivi<T: Encodable>(_ v: T?, _ servizio: String) {}
}

enum Archivio {
    static func leggi<T: Decodable>(_ tipo: T.Type, _ nome: String) -> T? { nil }
    static func scrivi<T: Encodable>(_ v: T, _ nome: String) {}
}

struct FotoWidget {
    struct Carica { var ultima: Int; var ricaricato: Int; var consumato: Int }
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
    func aggiorna(subito: Bool = false, tutto: Bool = false) async {}
//MOTORE
}
//BASE
