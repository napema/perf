import Foundation
import UIKit
import UserNotifications

/// Gli avvisi di Perf. Sono locali: con l'Apple ID gratuito dal server non arriva
/// niente. Quelli con un orario partono sempre, gli altri quando iOS sveglia Perf.
@MainActor
enum Avvisi {
    enum Tipo: String, CaseIterable, Identifiable {
        case mattina, letto, orologio, claude
        var id: String { rawValue }
        var nome: String {
            switch self {
            case .mattina: "Recupero del mattino"
            case .letto: "Ora di andare a letto"
            case .orologio: "Orologio fermo"
            case .claude: "Consigli di Claude"
            }
        }
    }

    private static var centro: UNUserNotificationCenter { .current() }
    private static var d: UserDefaults { .standard }

    static var accesi: Bool { d.bool(forKey: "perf.avvisi") }
    static var chiesti: Bool { d.object(forKey: "perf.avvisi") != nil }

    static func acceso(_ t: Tipo) -> Bool { accesi && (d.object(forKey: "perf.avvisi.\(t.rawValue)") as? Bool ?? true) }

    static func imposta(_ t: Tipo, _ si: Bool) {
        d.set(si, forKey: "perf.avvisi.\(t.rawValue)")
        if !si { centro.removePendingNotificationRequests(withIdentifiers: [id(t)]) }
        Task { await aggiorna() }
    }

    /// Falso se iOS ha detto di no: si cambia solo dalle Impostazioni del telefono.
    static func accendi(_ si: Bool) async -> Bool {
        guard si else {
            d.set(false, forKey: "perf.avvisi")
            centro.removePendingNotificationRequests(withIdentifiers: Tipo.allCases.map(id))
            return true
        }
        let ok = (try? await centro.requestAuthorization(options: [.alert, .sound])) ?? false
        d.set(ok, forKey: "perf.avvisi")
        await aggiorna()
        return ok
    }

    private static func id(_ t: Tipo) -> String { "perf.\(t.rawValue)" }
    private static var davanti: Bool { UIApplication.shared.applicationState == .active }

    private static func manda(_ t: Tipo, _ titolo: String, _ testo: String, quando: Date? = nil) async {
        let c = UNMutableNotificationContent()
        c.title = titolo
        c.body = testo
        c.sound = .default
        let trigger = quando.map { UNTimeIntervalNotificationTrigger(timeInterval: max(1, $0.timeIntervalSinceNow), repeats: false) }
        try? await centro.add(UNNotificationRequest(identifier: id(t), content: c, trigger: trigger))
    }

    /// Dopo ogni lettura: rimette in coda quelli con un orario e manda quello del mattino.
    static func aggiorna() async {
        guard accesi, let g = Motore.s.oggi else { return }
        let c = Calendar.current, adesso = Date()

        centro.removePendingNotificationRequests(withIdentifiers: [id(.letto), id(.orologio)])
        if acceso(.letto), let ore = g.aLettoEntro {
            // Dopo mezzanotte l'ora giusta è quella di domani.
            let base = c.startOfDay(for: adesso).addingTimeInterval((ore < 12 ? ore + 24 : ore) * 3600)
            let quando = base.addingTimeInterval(-40 * 60)
            if quando > adesso {
                await manda(.letto, "A letto entro le \(Formati.ora(ore))", "Stanotte ti servono \(Formati.durata(g.bisognoStanotte)) di sonno.", quando: quando)
            }
        }
        if acceso(.orologio), let o = Motore.s.orologio {
            var quando = o.ultimo.addingTimeInterval(20 * 3600)
            let ora = c.component(.hour, from: quando)
            if ora >= 22 || ora < 8, let nove = c.nextDate(after: quando, matching: DateComponents(hour: 9), matchingPolicy: .nextTime) { quando = nove }
            if quando > adesso {
                await manda(.orologio, "Perf è senza dati nuovi", "Non arriva niente da quasi un giorno. Apri \(o.app), poi Perf.", quando: quando)
            }
        }

        let ora = c.component(.hour, from: adesso), oggi = Formati.iso(adesso)
        guard acceso(.mattina), let r = g.recupero, (5..<13).contains(ora), d.string(forKey: "perf.avviso.mattina") != oggi else { return }
        d.set(oggi, forKey: "perf.avviso.mattina")
        // Chi sta già guardando Perf non ha bisogno dell'avviso.
        guard !davanti else { return }
        await manda(.mattina, "Recupero \(r). \(g.livello.titolo)", g.consiglioSforzo)
    }

    static func claude(_ p: Coach.Parola) async {
        guard acceso(.claude), !davanti, Date().timeIntervalSince(p.quando) < 6 * 3600 else { return }
        await manda(.claude, p.titolo.isEmpty ? "Claude" : p.titolo, p.testo)
    }
}
