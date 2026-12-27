import Foundation
import LifeModuli
import UIKit
import UserNotifications

/// Gli avvisi di Perf: corpo, allenamento e pasti. Task e impegni li manda Life, qui non si ripetono.
/// Sono locali, perché con l'Apple ID gratuito dal server non arriva niente: si mettono in coda in anticipo,
/// ognuno alla sua ora, e si riscrivono ogni volta che Perf si sveglia con dati nuovi. Toccarne uno apre la sua pagina.
@MainActor
enum Avvisi {
    enum Tipo: String, CaseIterable, Identifiable {
        case mattina, seduta, aperta, fatto, sera, settimana
        var id: String { rawValue }
        var nome: String {
            switch self {
            case .mattina: "Che giornata è"
            case .seduta: "Prima della seduta"
            case .aperta: "Seduta rimasta aperta"
            case .fatto: "Com'è andato l'allenamento"
            case .sera: "Ora di andare a letto"
            case .settimana: "La settimana, la domenica"
            }
        }
    }

    struct Voce {
        var tipo: Tipo
        /// Il giorno, o la seduta: due avvisi uguali hanno lo stesso nome e il secondo prende il posto del primo.
        var chi: String
        var quando: Date
        var titolo: String
        var testo: String
        var apri: String
        var gruppo = ""
        /// Prende il posto di uno già arrivato: senza suono.
        var zitto = false
        var id: String { "perf.\(tipo.rawValue).\(chi)" }
    }

    private static var centro: UNUserNotificationCenter { .current() }
    private static var d: UserDefaults { .standard }
    private static var davanti: Bool { UIApplication.shared.applicationState == .active }
    private static let postino = Postino()
    private static var inCorso = false
    private static var ancora = false

    // MARK: Accenderli

    static var accesi: Bool { d.bool(forKey: "perf.avvisi") }
    static var chiesti: Bool { d.object(forKey: "perf.avvisi") != nil }
    static func acceso(_ t: Tipo) -> Bool { accesi && (d.object(forKey: "perf.avvisi.\(t.rawValue)") as? Bool ?? true) }

    static func imposta(_ t: Tipo, _ si: Bool) {
        d.set(si, forKey: "perf.avvisi.\(t.rawValue)")
        Task { await aggiorna() }
    }

    /// Falso se iOS ha detto di no: si cambia solo dalle Impostazioni del telefono.
    static func accendi(_ si: Bool) async -> Bool {
        guard si else {
            d.set(false, forKey: "perf.avvisi")
            await svuota()
            return true
        }
        let ok = (try? await centro.requestAuthorization(options: [.alert, .sound])) ?? false
        d.set(ok, forKey: "perf.avvisi")
        await aggiorna()
        return ok
    }

    /// All'avvio, prima che iOS consegni il tocco su un avviso.
    nonisolated static func prepara() {
        MainActor.assumeIsolated {
            centro.delegate = postino
            let corta = UNNotificationAction(identifier: "corta", title: "Fai la versione corta", options: [.foreground])
            let sposta = UNNotificationAction(identifier: "sposta", title: "Spostala", options: [.foreground])
            centro.setNotificationCategories([
                UNNotificationCategory(identifier: "aperta", actions: [corta, sposta], intentIdentifiers: []),
                UNNotificationCategory(identifier: "apertaSenzaCorta", actions: [sposta], intentIdentifiers: []),
            ])
            Task { await togliVecchi() }
        }
    }

    /// La prima Perf aveva lo stesso nome per iOS: i suoi promemoria in inglese sono rimasti in coda, e si ripetono
    /// ogni giorno. Qui via tutto quello che non è di questa app. `life.recupero` è il timer fra le serie.
    private static func togliVecchi() async {
        func estraneo(_ id: String) -> Bool { !id.hasPrefix("perf.") && !id.hasPrefix("life.recupero") }
        let attesa = await centro.pendingNotificationRequests().map(\.identifier).filter(estraneo)
        let arrivati = await centro.deliveredNotifications().map(\.request.identifier).filter(estraneo)
        centro.removePendingNotificationRequests(withIdentifiers: attesa)
        centro.removeDeliveredNotifications(withIdentifiers: arrivati)
    }

    private static func svuota(tranne: [String] = []) async {
        let miei = await centro.pendingNotificationRequests().map(\.identifier).filter { id in id.hasPrefix("perf.") && !tranne.contains { id.hasPrefix($0) } }
        centro.removePendingNotificationRequests(withIdentifiers: miei)
    }

    // MARK: La coda

    /// Dopo ogni lettura: riscrive la coda di oggi e di domani con quello che si sa adesso.
    static func aggiorna() async {
        // Due giri insieme si cancellerebbero a vicenda: il secondo aspetta il primo.
        if inCorso { ancora = true; return }
        inCorso = true
        repeat {
            ancora = false
            await rifai()
        } while ancora
        inCorso = false
    }

    private static func rifai() async {
        await togliVecchi()
        guard accesi else { return await svuota() }
        guard let g = Motore.s.oggi else { return }
        let voci = scelti(tutti(g))
        // Se Life non ha ancora risposto le sedute già in coda restano dove sono.
        await svuota(tranne: Moduli.s.muti ? ["perf.seduta.", "perf.aperta."] : [])
        for v in voci { await manda(v) }
        await mattinaArrivata(g)
        await allenamentoFatto()
    }

    private static func manda(_ v: Voce) async {
        let c = UNMutableNotificationContent()
        c.title = v.titolo
        c.body = v.testo
        c.sound = v.zitto ? nil : .default
        c.interruptionLevel = v.zitto ? .passive : .active
        c.threadIdentifier = "perf"
        c.categoryIdentifier = v.gruppo
        c.userInfo = ["apri": v.apri, "seduta": v.tipo == .aperta ? v.chi : ""]
        let fra = v.quando.timeIntervalSinceNow
        let trigger = fra < 1 ? nil : UNTimeIntervalNotificationTrigger(timeInterval: fra, repeats: false)
        try? await centro.add(UNNotificationRequest(identifier: v.id, content: c, trigger: trigger))
    }

    /// Che cosa vale la pena dire oggi e domani, ognuno alla sua ora.
    static func tutti(_ g: Giornata) -> [Voce] {
        let c = Calendar.current, oggi = c.startOfDay(for: Date())
        var voci: [Voce] = []
        for n in 0...1 {
            guard let giorno = c.date(byAdding: .day, value: n, to: oggi) else { continue }
            let iso = Formati.iso(giorno)
            if let v = mattina(g, giorno, domani: n == 1) { voci.append(v) }
            if let v = senzaNotte(g, giorno, domani: n == 1) { voci.append(v) }
            for s in Moduli.s.piano[iso] ?? [] where s.stato == .daFare && !s.finita() { voci += seduta(s, giorno) }
            if let v = sera(g, giorno, domani: n == 1) { voci.append(v) }
            if c.component(.weekday, from: giorno) == 1 { voci.append(settimana(giorno)) }
        }
        return voci
    }

    /// Pochi e distanti: due ore fra uno e l'altro, tranne quello per dormire. Vince quello che viene prima,
    /// perché quello del mattino dice già anche la seduta.
    static func scelti(_ tutti: [Voce]) -> [Voce] {
        let adesso = Date()
        var esito: [Voce] = []
        for var v in tutti.filter({ acceso($0.tipo) }).sorted(by: { $0.quando < $1.quando }) {
            v.quando = libera(v.quando)
            guard v.quando > adesso.addingTimeInterval(30) else { continue }
            if v.tipo != .sera, let u = esito.last, v.quando.timeIntervalSince(u.quando) < 7200 { continue }
            esito.append(v)
        }
        return esito
    }

    /// Mai addosso a un promemoria di Life o all'inizio di un impegno: si anticipa di dieci minuti alla volta.
    private static func libera(_ quando: Date) -> Date {
        let occupati = LifeDati.s.promemoria + LifeDati.s.impegni.filter { !$0.tuttoIlGiorno && $0.tipo == .evento }.map(\.inizio)
        var q = quando
        for _ in 0..<6 {
            guard occupati.contains(where: { abs($0.timeIntervalSince(q)) < 600 }) else { return q }
            q = q.addingTimeInterval(-600)
        }
        return quando
    }

    // MARK: Uno per uno

    private static func alle(_ ore: Double, _ giorno: Date) -> Date { giorno.addingTimeInterval(ore * 3600) }

    private static func minuti(_ testo: String?) -> Double? {
        let p = (testo ?? "").split(separator: ":").compactMap { Double($0) }
        return p.count == 2 ? p[0] * 60 + p[1] : nil
    }

    /// Un quarto d'ora dopo la sveglia di sempre.
    private static func oraDelMattino(_ g: Giornata, _ giorno: Date) -> Date { alle(max(6.75, min(11, (g.ritmo?.sveglia ?? 7.5) + 0.25)), giorno) }

    private static func mattina(_ g: Giornata, _ giorno: Date, domani: Bool) -> Voce? {
        let iso = Formati.iso(giorno)
        // Chi ha già aperto Perf stamattina con la notte dentro sa tutto.
        if !domani, d.string(forKey: "perf.avviso.letta") == iso { return nil }
        let r = domani ? nil : g.recupero
        let detta = domani ? Letture.s.frasi(Date())?.domattina : Letture.s.momento(.mattina, giorno)?.testo
        let testo = (detta?.isEmpty == false ? detta : nil) ?? programma(giorno)
        return Voce(tipo: .mattina, chi: iso, quando: oraDelMattino(g, giorno), titolo: r.map { "Recupero \($0). \(g.livello.titolo)" } ?? "Buongiorno", testo: borsa(testo, giorno), apri: "perf://oggi")
    }

    /// La seduta e il primo impegno, in una frase.
    private static func programma(_ giorno: Date) -> String {
        let s = LifeDati.s.del(giorno).first { $0.tipo == .allenamento && !$0.fatto }
        let primo = LifeDati.s.del(giorno).first { !$0.tuttoIlGiorno && $0.tipo == .evento }
        let parti = [s.map { "\($0.titolo) alle \(Formati.ora($0.inizio))." } ?? "Niente seduta oggi.", primo.map { "Il primo impegno è alle \(Formati.ora($0.inizio)): \($0.titolo)." }]
        return parti.compactMap { $0 }.joined(separator: " ")
    }

    /// La borsa si prepara la mattina, se in settimana si va in palestra dopo gli impegni.
    private static func borsa(_ testo: String, _ giorno: Date) -> String {
        guard !Calendar.current.isDateInWeekend(giorno), let s = Moduli.s.piano[Formati.iso(giorno)]?.first(where: { $0.stato == .daFare && $0.haPalestra }),
              (minuti(s.ora) ?? 1050) >= 720, !testo.localizedCaseInsensitiveContains("borsa") else { return testo }
        return testo + " Prendi la borsa."
    }

    /// Alle dieci, se la notte non è arrivata. Una volta ogni tre giorni: chi dorme senza orologio lo sa.
    private static func senzaNotte(_ g: Giornata, _ giorno: Date, domani: Bool) -> Voce? {
        let iso = Formati.iso(giorno), chiave = "perf.avviso.notte", quando = alle(10, giorno)
        let segnato = d.string(forKey: chiave)
        if !domani, g.recupero != nil {
            if segnato == iso, Date() < quando { d.removeObject(forKey: chiave) }
            return nil
        }
        if let segnato, segnato != iso, let prima = Formati.daISO(segnato), abs(giorno.timeIntervalSince(prima)) < 3.5 * 86_400 { return nil }
        guard quando > Date(), Motore.s.orologio != nil else { return nil }
        d.set(iso, forKey: chiave)
        return Voce(tipo: .mattina, chi: "notte\(iso)", quando: quando, titolo: "La notte non è arrivata", testo: "Apri \(Preferenze.appOrologio), aspetta che finisca, poi Perf: senza sonno il recupero non c'è.", apri: "perf://sonno")
    }

    private static func seduta(_ s: PonteLife.Seduta, _ giorno: Date) -> [Voce] {
        let c = Calendar.current
        let inizio = minuti(s.ora) ?? (c.isDateInWeekend(giorno) ? 630 : 1050)
        let quando = giorno.addingTimeInterval((inizio - 60) * 60)
        let detta = c.isDateInToday(giorno) ? Letture.s.frasi(giorno)?.seduta : nil
        let testo = (detta?.isEmpty == false ? detta : Letture.s.seduta(s.id)?.breve) ?? (s.quanto.isEmpty ? "Tocca per vedere com'è fatta." : s.quanto.primaMaiuscola + ".")
        var voci = [Voce(tipo: .seduta, chi: s.id, quando: quando, titolo: "Tra un'ora: \(s.titolo)", testo: testo, apri: "perf://seduta/\(s.id)")]

        // Se non risulta fatta, un'ora e mezza dopo la fine e mai oltre le nove di sera.
        let oltre = giorno.addingTimeInterval(min((inizio + max(20, s.minuti) + 90) * 60, 21 * 3600))
        let altro = Motore.s.storico.allenamenti.contains { $0.minuti >= 15 && $0.inizio > giorno.addingTimeInterval((inizio - 240) * 60) && c.isDate($0.inizio, inSameDayAs: giorno) }
        if oltre > quando.addingTimeInterval(7200), !altro {
            let corta = s.haMinima ? "C'è la versione corta\(s.minutiMinima.map { ", \($0) minuti" } ?? ""), oppure la sposti." : "Se oggi non va, spostala: il piano si sistema."
            voci.append(Voce(tipo: .aperta, chi: s.id, quando: oltre, titolo: "\(s.titolo) è ancora aperta", testo: Momenti.forseFatta(s) + corta, apri: "perf://seduta/\(s.id)", gruppo: s.haMinima ? "aperta" : "apertaSenzaCorta"))
        }
        return voci
    }

    private static func sera(_ g: Giornata, _ giorno: Date, domani: Bool) -> Voce? {
        guard let ore = g.aLettoEntro else { return nil }
        // Dopo mezzanotte l'ora giusta è quella del giorno dopo.
        let quando = alle((ore < 12 ? ore + 24 : ore) - 0.75, giorno)
        let detta = domani ? nil : Letture.s.frasi(giorno)?.sera
        let testo = (detta?.isEmpty == false ? detta : nil) ?? "Ti servono \(Formati.durata(g.bisognoStanotte)) di sonno.\(prossimaMattina(giorno))"
        return Voce(tipo: .sera, chi: Formati.iso(giorno), quando: quando, titolo: "A letto entro le \(Formati.ora(ore))", testo: testo, apri: "perf://sonno")
    }

    private static func prossimaMattina(_ giorno: Date) -> String {
        guard let poi = Calendar.current.date(byAdding: .day, value: 1, to: giorno), let v = LifeDati.s.del(poi).first(where: { !$0.tuttoIlGiorno && $0.tipo != .compito }) else { return "" }
        return " Domani si parte alle \(Formati.ora(v.inizio)): \(v.titolo)."
    }

    private static func settimana(_ giorno: Date) -> Voce {
        var testo = "Guarda com'è andata e che cosa cambia nella prossima."
        if let s = Moduli.s.settimana, s.previste > 0 {
            testo = "\(s.giorni.flatMap(\.sedute).count(where: { $0.finita() })) sedute fatte su \(s.previste). " + testo
        }
        if let l = Letture.s.settimana, l.al == Formati.iso(giorno) { testo = l.lettura.breve }
        return Voce(tipo: .settimana, chi: Formati.iso(giorno), quando: alle(19, giorno), titolo: "La tua settimana", testo: testo, apri: "perf://settimana")
    }

    // MARK: Quelli che dipendono da un dato appena arrivato

    /// L'avviso del mattino può partire prima della notte: quando arriva il recupero si riscrive, senza suono.
    private static func mattinaArrivata(_ g: Giornata) async {
        let c = Calendar.current, iso = Formati.iso(Date()), ora = c.component(.hour, from: Date())
        guard let r = g.recupero, c.isDateInToday(g.giorno), (5..<13).contains(ora) else { return }
        if davanti {
            // Chi sta già guardando Perf non ha bisogno dell'avviso.
            d.set(iso, forKey: "perf.avviso.letta")
            let suoi = ["perf.mattina.\(iso)", "perf.mattina.notte\(iso)"]
            centro.removePendingNotificationRequests(withIdentifiers: suoi)
            centro.removeDeliveredNotifications(withIdentifiers: suoi)
            return
        }
        guard acceso(.mattina), Date() > oraDelMattino(g, c.startOfDay(for: Date())), d.string(forKey: "perf.avviso.letta") != iso, d.string(forKey: "perf.avviso.recupero") != iso else { return }
        d.set(iso, forKey: "perf.avviso.recupero")
        let testo = Letture.s.momento(.mattina, g.giorno)?.testo ?? programma(c.startOfDay(for: Date()))
        await manda(Voce(tipo: .mattina, chi: iso, quando: Date(), titolo: "Recupero \(r). \(g.livello.titolo)", testo: borsa(testo, Date()), apri: "perf://oggi", zitto: true))
    }

    /// Quando Claude ha finito di guardare un allenamento di oggi.
    private static func allenamentoFatto() async {
        guard acceso(.fatto), let a = Motore.s.storico.allenamenti.first(where: { Calendar.current.isDateInToday($0.inizio) && $0.minuti >= 15 }),
              let l = Letture.s.allenamento(a), Date().timeIntervalSince(a.fine) < 6 * 3600, d.string(forKey: "perf.avviso.fatto") != a.id else { return }
        d.set(a.id, forKey: "perf.avviso.fatto")
        guard !davanti, Calendar.current.component(.hour, from: Date()) < 22 else { return }
        await manda(Voce(tipo: .fatto, chi: "ultimo", quando: Date(), titolo: l.titolo.isEmpty ? "\(a.nome), com'è andata" : l.titolo, testo: l.breve, apri: "perf://allenamento/\(a.id)"))
    }
}

/// Riceve i tocchi sugli avvisi e porta alla pagina giusta.
final class Postino: NSObject, UNUserNotificationCenterDelegate {
    func userNotificationCenter(_ centro: UNUserNotificationCenter, willPresent n: UNNotification, withCompletionHandler fine: @escaping (UNNotificationPresentationOptions) -> Void) {
        // Il timer fra le serie deve suonare anche con l'app davanti.
        fine(n.request.identifier.hasPrefix("life.recupero") ? [.banner, .list, .sound] : [.banner, .list])
    }

    func userNotificationCenter(_ centro: UNUserNotificationCenter, didReceive r: UNNotificationResponse, withCompletionHandler fine: @escaping () -> Void) {
        let info = r.notification.request.content.userInfo
        let azione = r.actionIdentifier, apri = info["apri"] as? String, seduta = info["seduta"] as? String ?? ""
        Task { @MainActor in
            switch azione {
            case "corta": Giro.s.vai("corta", seduta, daFuori: true)
            case "sposta": Giro.s.vai("ricalibra", daFuori: true)
            default: if let apri, let u = URL(string: apri) { Giro.s.apri(u) }
            }
        }
        fine()
    }
}
