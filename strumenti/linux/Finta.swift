import CryptoKit
import Foundation
import HealthKit
import HealthScoring
import LifeModuli
import Observation
import SwiftUI

// Le parti dell'app che su Linux non esistono, ridotte al minimo. Servono solo alle prove.

enum Config {
    static let supabaseUrl = "http://127.0.0.1:8787"
    static let supabaseKey = "prova"
}

enum Prova {
    enum Scenario { case fitbit }
    static let scenario: Scenario? = .fitbit
    static let attiva = true
    static let effetti: [Effetto]? = nil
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
    static func orologio() async -> Orologio? { Orologio(app: "Google Health", ultimo: Date().addingTimeInterval(-600)) }
//OROLOGIO
}

/// Dove porterebbe un tocco su un avviso.
@MainActor
final class Giro {
    static let s = Giro()
    var ultimo = ""
    func vai(_ pagina: String, _ id: String = "", daFuori: Bool = false) { ultimo = "\(pagina)/\(id)" }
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
    func leggi() {}
    func attendi() async {}
//SEDUTA
    func collega() {}
    func uscito() {}
}

/// La Salute del telefono, inventata: risponde quello che dicono le prove, o niente se il telefono è bloccato.
enum Salute {
    @TaskLocal static var minuti: @Sendable (Metrica, Date, Date) -> [ScoringTimedValue] = { _, _, _ in [] }
    static func campioni(_ m: Metrica, da: Date, a: Date, di primo: Polso? = nil) async -> [ScoringTimedValue] { minuti(m, da, a) }
    /// Metri, passi e watt scritti dentro un allenamento.
    @TaskLocal static var tratti: @Sendable (HKQuantityType.Nome) -> [ScoringTimedValue] = { _ in [] }
    static func dentro(_ a: Allenamento, _ tipo: HKQuantityType, _ unita: HKUnit) async -> [ScoringTimedValue] { tratti(tipo.nome) }

    @MainActor static var risponde: ([Date], Date) -> Lettura = { g, _ in Lettura(giorni: g) }
    /// Quanti giorni ha chiesto ogni lettura.
    @MainActor static var chieste: [Int] = []
    @MainActor static var ascolta: (@Sendable (String) async -> Void)?

    static func giorni(_ adesso: Date) -> [Date] {
        let c = Calendar.current, oggi = c.startOfDay(for: adesso)
        return (0..<215).compactMap { c.date(byAdding: .day, value: $0 - 214, to: oggi) }
    }
    @MainActor static func leggi(_ giorni: [Date], adesso: Date) async -> Lettura {
        chieste.append(giorni.count)
        try? await Task.sleep(for: .seconds(0.2))
        return risponde(giorni, adesso)
    }
    static func chiediPermesso() async throws {}
    static func daRichiedere() async -> Bool { false }
    @MainActor static func osserva(_ f: @escaping @Sendable (String) async -> Void) { ascolta = f }
//SALUTE
}

//FINITA
//GIUDIZIO
//BASE

extension Color {
    init(esadecimale: Int) { self.init() }
    static let verde = Color(), lilla = Color(), arancio = Color(), ambra = Color(), azzurro = Color(), corallo = Color()
}
extension Punteggio { var colore: Color { Color() } }
extension Carico.Stato { var colore: Color { Color() } }
