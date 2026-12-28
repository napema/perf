import CryptoKit
import Foundation
import HealthScoring
import Observation

/// Il Fitbit Air letto da Google senza passare da Salute. Serve per la HRV, che Google Health in Salute non scrive,
/// e per avere la notte anche quando Salute è in ritardo. Sola lettura, dal telefono: nessun server in mezzo.
/// Il collegamento è dell'utente: il codice cliente lo crea nel suo progetto Google e lo scrive in Fonti dei dati.
@MainActor
@Observable
final class Google {
    static let s = Google()

    struct Accesso: Codable, Sendable {
        var cliente: String
        var access: String
        var refresh: String
        var scade: Double
    }

    /// Quello che è arrivato: misura, giorno, valore, e le notti con le fasi.
    struct Dati: Codable, Sendable {
        var giorni: [String: [String: Double]] = [:]
        var sonno: [Base.Copia.Sonno] = []
        var quando: Date?
    }

    private(set) var accesso: Accesso?
    private(set) var dati: Dati
    /// Google non accetta più l'accesso: in prova scade dopo sette giorni.
    private(set) var daRifare = false
    private(set) var errore: String?

    var collegato: Bool { accesso != nil }

    @ObservationIgnored private var inCorso: Task<Void, Never>?
    private nonisolated static let servizio = "perf.google"
    private nonisolated static let rete: URLSession = {
        let c = URLSessionConfiguration.ephemeral
        c.timeoutIntervalForRequest = 12
        return URLSession(configuration: c)
    }()

    private nonisolated static var api: String {
        #if DEBUG
        if Prova.attiva { return Config.supabaseUrl + "/google" }
        #endif
        return "https://health.googleapis.com"
    }

    private nonisolated static var gettoni: String {
        #if DEBUG
        if Prova.attiva { return Config.supabaseUrl + "/google/token" }
        #endif
        return "https://oauth2.googleapis.com/token"
    }

    init() {
        accesso = Portachiavi.leggi(Accesso.self, Self.servizio)
        dati = Archivio.leggi(Dati.self, "google") ?? Dati()
        #if DEBUG
        if Prova.attiva { accesso = Prova.scenario == .fitbit ? Accesso(cliente: "1-prova.apps.googleusercontent.com", access: "", refresh: "prova", scade: 0) : nil }
        #endif
    }

    // MARK: Il collegamento

    private nonisolated static let permessi = ["health_metrics_and_measurements.readonly", "sleep.readonly"].map { "https://www.googleapis.com/auth/googlehealth.\($0)" }

    /// Il codice cliente ripulito, o nil se non è di un'app per iPhone.
    nonisolated static func cliente(_ testo: String) -> String? {
        let t = testo.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return t.wholeMatch(of: #/[0-9]+-[a-z0-9]+\.apps\.googleusercontent\.com/#) == nil ? nil : t
    }

    /// L'indirizzo con cui Google torna a Perf: il codice cliente al contrario, come vuole Google.
    nonisolated static func schema(_ cliente: String) -> String { cliente.split(separator: ".").reversed().joined(separator: ".") }

    /// Una richiesta di accesso, con il segreto che resta sul telefono.
    struct Richiesta: Sendable {
        var cliente: String
        var stato = Google.casuale()
        var segreto = Google.casuale()

        var rimando: String { Google.schema(cliente) + ":/oauth2redirect" }

        var indirizzo: URL? {
            var c = URLComponents(string: "https://accounts.google.com/o/oauth2/v2/auth")
            let sfida = Data(SHA256.hash(data: Data(segreto.utf8))).perIndirizzo
            c?.queryItems = [
                .init(name: "client_id", value: cliente), .init(name: "redirect_uri", value: rimando), .init(name: "response_type", value: "code"),
                .init(name: "scope", value: Google.permessi.joined(separator: " ")), .init(name: "state", value: stato),
                .init(name: "code_challenge", value: sfida), .init(name: "code_challenge_method", value: "S256"),
                // Senza "consent" un secondo collegamento non darebbe il gettone che si rinnova.
                .init(name: "access_type", value: "offline"), .init(name: "prompt", value: "consent"),
            ]
            return c?.url
        }

        /// Il codice dentro l'indirizzo di ritorno. Se lo stato non è il nostro non è una nostra richiesta.
        func codice(_ ritorno: URL) throws -> String {
            let v = URLComponents(url: ritorno, resolvingAgainstBaseURL: false)?.queryItems ?? []
            func uno(_ n: String) -> String? { v.first { $0.name == n }?.value }
            guard uno("state") == stato else { throw ErroreRete(messaggio: "La risposta di Google non torna: riprova.") }
            guard let c = uno("code"), !c.isEmpty else {
                throw ErroreRete(messaggio: uno("error") == "access_denied" ? "Non hai dato il permesso." : "Google non ha dato l'accesso.")
            }
            return c
        }
    }

    nonisolated static func casuale() -> String { Data((0..<48).map { _ in UInt8.random(in: 0...255) }).perIndirizzo }

    /// La persona ha detto di sì: si scambia il codice con i gettoni.
    func concludi(_ r: Richiesta, _ ritorno: URL) async throws {
        let j = try await Self.gettone(["client_id": r.cliente, "code": r.codice(ritorno), "code_verifier": r.segreto, "redirect_uri": r.rimando, "grant_type": "authorization_code"])
        guard let a = j.access_token.str, let f = j.refresh_token.str else { throw ErroreRete(messaggio: "Google non ha dato un accesso che dura: riprova.") }
        let dati = Set(j.scope.t.split(separator: " ").map(String.init))
        guard Self.permessi.allSatisfy(dati.contains) else { throw ErroreRete(messaggio: "Mancano dei permessi: riprova e spunta tutte e due le voci.") }
        salva(Accesso(cliente: r.cliente, access: a, refresh: f, scade: Date().timeIntervalSince1970 + (j.expires_in.num ?? 3600)))
        daRifare = false
        await aggiorna(subito: true)
        await Motore.s.aggiorna(subito: true)
    }

    func scollega() {
        let vecchio = accesso?.refresh
        salva(nil)
        (dati, daRifare, errore) = (Dati(), false, nil)
        Archivio.scrivi(dati, "google")
        Task {
            // Si toglie il permesso anche da Google, non solo dal telefono.
            if let vecchio, let u = URL(string: "https://oauth2.googleapis.com/revoke") { _ = try? await Self.rete.data(for: Self.modulo(u, ["token": vecchio])) }
            await Motore.s.aggiorna(subito: true)
        }
    }

    private func salva(_ a: Accesso?) {
        accesso = a
        Portachiavi.scrivi(a, Self.servizio)
    }

    private nonisolated static func modulo(_ u: URL, _ campi: [String: String]) -> URLRequest {
        var q = URLRequest(url: u)
        q.httpMethod = "POST"
        q.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        var c = URLComponents()
        c.queryItems = campi.map { URLQueryItem(name: $0.key, value: $0.value) }
        q.httpBody = Data((c.percentEncodedQuery ?? "").replacingOccurrences(of: "+", with: "%2B").utf8)
        return q
    }

    private static func gettone(_ campi: [String: String]) async throws -> J {
        guard let u = URL(string: gettoni) else { throw ErroreRete(messaggio: "Indirizzo non valido") }
        let (d, r) = try await rete.data(for: modulo(u, campi))
        let j = J.parse(d), codice = (r as? HTTPURLResponse)?.statusCode ?? 0
        guard codice == 200 else { throw ErroreRete(messaggio: j.error.t == "invalid_grant" ? "L'accesso a Google è scaduto." : "Google ha risposto \(codice).", codice: codice) }
        return j
    }

    private func token() async throws -> String {
        guard let a = accesso else { throw ErroreRete(messaggio: "Google non è collegato.") }
        if a.scade - Date().timeIntervalSince1970 > 60 { return a.access }
        let j = try await Self.gettone(["client_id": a.cliente, "refresh_token": a.refresh, "grant_type": "refresh_token"])
        guard let nuovo = j.access_token.str else { throw ErroreRete(messaggio: "Risposta di Google non valida.") }
        salva(Accesso(cliente: a.cliente, access: nuovo, refresh: j.refresh_token.str ?? a.refresh, scade: Date().timeIntervalSince1970 + (j.expires_in.num ?? 3600)))
        return nuovo
    }

    // MARK: La lettura

    /// Legge gli ultimi giorni, o tre mesi la prima volta. Chiamate vicine aspettano la stessa.
    func aggiorna(subito: Bool = false) async { await parti(subito: subito)?.value }

    /// Aspetta Google, ma non troppo: da chiusa iOS lascia pochi secondi, e i numeri di Salute vengono prima.
    /// La lettura continua lo stesso, e quello che arriva tardi entra al giro dopo.
    func aggiorna(subito: Bool, massimo: TimeInterval) async {
        guard parti(subito: subito) != nil else { return }
        let fine = Date().addingTimeInterval(massimo)
        while inCorso != nil, Date() < fine { try? await Task.sleep(for: .milliseconds(100)) }
    }

    private func parti(subito: Bool) -> Task<Void, Never>? {
        if let inCorso { return inCorso }
        guard collegato, !daRifare || subito else { return nil }
        if !subito, let q = dati.quando {
            // Finché manca la notte di oggi si riprova spesso, poi basta ogni tanto.
            let completa = dati.giorni[Metrica.hrv.rawValue]?[Formati.iso(Date())] != nil
            if Date().timeIntervalSince(q) < (completa ? 1800 : 45) { return nil }
        }
        let t = Task {
            await leggi()
            inCorso = nil
        }
        inCorso = t
        return t
    }

    private func leggi() async {
        do {
            let token = try await self.token(), c = Calendar.current, oggi = c.startOfDay(for: Date())
            let da = c.date(byAdding: .day, value: dati.giorni.isEmpty ? -90 : -14, to: oggi) ?? oggi
            let a = c.date(byAdding: .day, value: 1, to: oggi) ?? oggi
            var nuovi = dati, riusciti = 0, guasto: Error?
            await withTaskGroup(of: (Tipo, Result<[J], Error>).self) { g in
                for t in Tipo.allCases {
                    g.addTask {
                        do { return (t, .success(try await Self.punti(t, da: da, a: a, token: token))) } catch { return (t, .failure(error)) }
                    }
                }
                for await (t, r) in g {
                    switch r {
                    case .success(let p):
                        riusciti += 1
                        nuovi.metti(t, p, da: da)
                    // Una misura che manca non deve fermare le altre.
                    case .failure(let e): guasto = e
                    }
                }
            }
            // Scollegato mentre leggeva: quello che è arrivato non si tiene.
            guard collegato else { return }
            guard riusciti > 0 else { throw guasto ?? ErroreRete(messaggio: "Google non risponde.") }
            nuovi.quando = Date()
            dati = nuovi
            Archivio.scrivi(nuovi, "google")
            errore = guasto.map { _ in "Qualche misura non è arrivata." }
        } catch let e as ErroreRete where e.accessoPerso {
            daRifare = true
            errore = "Google chiede di rifare l'accesso."
        } catch is CancellationError {
        } catch { errore = error is URLError ? "Google non risponde: riprovo alla prossima." : error.localizedDescription }
    }

    /// I tipi di Google che servono, con il nome che hanno nell'indirizzo.
    enum Tipo: String, CaseIterable, Sendable {
        case hrv = "daily-heart-rate-variability"
        case riposo = "daily-resting-heart-rate"
        case respiro = "daily-respiratory-rate"
        case ossigeno = "daily-oxygen-saturation"
        case temperatura = "daily-sleep-temperature-derivations"
        case sonno = "sleep"

        /// Dove sta il valore, e in quale misura di Perf finisce.
        var campo: (String, String, Metrica)? {
            switch self {
            case .hrv: ("dailyHeartRateVariability", "averageHeartRateVariabilityMilliseconds", .hrv)
            case .riposo: ("dailyRestingHeartRate", "beatsPerMinute", .riposo)
            case .respiro: ("dailyRespiratoryRate", "breathsPerMinute", .respiro)
            case .ossigeno: ("dailyOxygenSaturation", "averagePercentage", .ossigeno)
            case .temperatura: ("dailySleepTemperatureDerivations", "nightlyTemperatureCelsius", .polso)
            case .sonno: nil
            }
        }

        /// Nei filtri i trattini diventano trattini bassi. Il sonno si può cercare solo da quando finisce.
        func filtro(da: Date, a: Date) -> String {
            let f = self == .sonno ? "sleep.interval.civil_end_time" : rawValue.replacingOccurrences(of: "-", with: "_") + ".date"
            return "\(f) >= \"\(Formati.iso(da))\" AND \(f) < \"\(Formati.iso(a))\""
        }
    }

    /// Perché Google ha detto di no, con che cosa fare quando si può fare qualcosa.
    nonisolated static func spiega(_ codice: Int, _ j: J) -> String {
        let motivi = j.error.details.list.compactMap(\.reason.str)
        if motivi.contains("SERVICE_DISABLED") { return "Nel tuo progetto Google la Google Health API è spenta: attivala, aspetta qualche minuto e riprova." }
        if motivi.contains("ACCESS_TOKEN_SCOPE_INSUFFICIENT") { return "Mancano dei permessi: scollega Google, ricollegalo e spunta tutte e due le voci." }
        return switch codice {
        case 403: "Google non dà il permesso: controlla che la Google Health API sia attiva nel tuo progetto."
        case 429: "Google chiede di rallentare: riprovo alla prossima."
        default: "Google ha risposto \(codice)."
        }
    }

    private nonisolated static func punti(_ t: Tipo, da: Date, a: Date, token: String) async throws -> [J] {
        var tutti: [J] = [], pagina: String?
        // Un tetto alle pagine: una risposta sbagliata non deve girare all'infinito.
        for _ in 0..<20 {
            var c = URLComponents(string: "\(api)/v4/users/me/dataTypes/\(t.rawValue)/dataPoints")
            var voci = [URLQueryItem(name: "filter", value: t.filtro(da: da, a: a)), URLQueryItem(name: "pageSize", value: t == .sonno ? "25" : "100")]
            if let pagina { voci.append(URLQueryItem(name: "pageToken", value: pagina)) }
            c?.queryItems = voci
            guard let u = c?.url else { throw ErroreRete(messaggio: "Indirizzo non valido") }
            var q = URLRequest(url: u)
            q.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
            let (d, r) = try await rete.data(for: q)
            let codice = (r as? HTTPURLResponse)?.statusCode ?? 0
            let j = J.parse(d)
            guard codice == 200 else { throw ErroreRete(messaggio: spiega(codice, j)) }
            tutti += j.dataPoints.list
            guard let n = j.nextPageToken.str, !n.isEmpty else { break }
            pagina = n
        }
        return tutti
    }
}

extension Google.Dati {
    /// Le risposte di Google sopra quello che si sapeva. Contano solo i dati del Fitbit: Google Health tiene anche
    /// quelli che ha letto da Salute, e tornerebbero indietro doppi.
    mutating func metti(_ t: Google.Tipo, _ punti: [J], da: Date) {
        let suoi = punti.filter { $0.dataSource.platform.t == "FITBIT" }
        if let (oggetto, valore, metrica) = t.campo {
            var v = (giorni[metrica.rawValue] ?? [:]).filter { $0.key < Formati.iso(da) }
            for p in suoi {
                let g = p[oggetto].date
                guard let anno = g.year.int, let mese = g.month.int, let giorno = g.day.int, let n = p[oggetto][valore].num, n.isFinite, n > 0 else { continue }
                v[String(format: "%04d-%02d-%02d", anno, mese, giorno)] = n
            }
            giorni[metrica.rawValue] = v
        } else {
            sonno = sonno.filter { $0.b < da } + suoi.flatMap { Self.fasi($0.sleep) }
        }
    }

    private static func fasi(_ s: J) -> [Base.Copia.Sonno] {
        func data(_ j: J) -> Date? {
            guard let t = j.str else { return nil }
            return (try? Date(t, strategy: .iso8601)) ?? (try? Date(t, strategy: Date.ISO8601FormatStyle(includingFractionalSeconds: true)))
        }
        return s.stages.list.compactMap { f in
            guard let a = data(f.startTime), let b = data(f.endTime), b > a else { return nil }
            let fase = switch f.type.t {
            case "DEEP": "deep"
            case "REM": "rem"
            case "AWAKE", "RESTLESS": "awake"
            default: "core"
            }
            return .init(s: fase, a: a, b: b, f: Google.fonte)
        }
    }

    /// Mette i dati di Google dove servono. La HRV è solo sua: quella di due orologi non si mescola mai.
    /// Per le altre misure della notte vale il bracciale e il passato del Garmin si allinea: in Salute il Fitbit non le
    /// scrive, e un Garmin messo solo per correre darebbe un battito a riposo che non lo è.
    func sopra(_ base: Base) -> Base {
        var b = base
        let chiavi = b.giorni.map(Formati.iso)
        func serie(_ m: Metrica) -> [Double?] { chiavi.map { giorni[m.rawValue]?[$0] } }
        if serie(.hrv).contains(where: { $0 != nil }) { b.metriche[.hrv] = serie(.hrv) }
        for m in [Metrica.riposo, .respiro, .ossigeno, .polso] where serie(m).contains(where: { $0 != nil }) {
            b.metriche[m] = Polso.unaSerie([Google.fonte: serie(m), "salute": b.serie(m)], giorni: chiavi.count)
        }
        guard let primo = b.giorni.first, let ultimo = b.giorni.last else { return b }
        // La stessa notte può essere già in Salute, scritta da Google Health: allora vale quella.
        let sue = b.sonno.filter { Polso($0.source) == .fitbit }.map { ($0.start, $0.end) }.sorted { $0.0 < $1.0 }
        let nuove = sonno.filter { f in f.b > primo.addingTimeInterval(-Lettura.anticipo) && f.a < ultimo.addingTimeInterval(86_400) }
        for notte in Self.notti(nuove) {
            guard let da = notte.first?.a, let a = notte.last?.b, !sue.contains(where: { $0.0 < a && $0.1 > da }) else { continue }
            b.sonno += notte.map { ScoringSleepSample(stage: $0.s, start: $0.a, end: $0.b, source: $0.f) }
        }
        return b
    }

    /// Le fasi divise in dormite: due ore senza niente e ne comincia un'altra.
    private static func notti(_ v: [Base.Copia.Sonno]) -> [[Base.Copia.Sonno]] {
        var esito: [[Base.Copia.Sonno]] = []
        for f in v.sorted(by: { $0.a < $1.a }) {
            if let u = esito.last?.last, f.a.timeIntervalSince(u.b) < 7200 { esito[esito.count - 1].append(f) } else { esito.append([f]) }
        }
        return esito
    }
}

extension Google {
    /// Chi scrive questi dati, come lo vede `Polso`.
    nonisolated static let fonte = "com.google.health.api"
}

private extension Data {
    /// Base 64 che può stare in un indirizzo.
    var perIndirizzo: String { base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "") }
}
