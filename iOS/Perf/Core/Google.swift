import CryptoKit
import Foundation
import HealthScoring
import Observation

/// Il Fitbit Air letto da Google senza passare da Salute. Serve per la HRV (che Google Health in Salute non scrive),
/// per la batteria e lo stato del bracciale, e per avere notte, battito, passi e calorie anche quando Salute è in ritardo.
/// Sola lettura, dal telefono: nessun server in mezzo.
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
        /// Gli ambiti concessi da Google (nil per i collegamenti fatti prima dell'estensione).
        var permessi: [String]?
    }

    struct Dispositivo: Codable, Equatable, Sendable {
        var nome: String
        var batteria: Int?
        var statoBatteria: String?
        var ultimaSync: Date?
        var firmware: String?
    }

    /// Quello che è arrivato: misure giornaliere, notti con fasi, battito/HRV nel sonno e stato del bracciale.
    struct Dati: Codable, Sendable {
        var giorni: [String: [String: Double]] = [:]
        var sonno: [Base.Copia.Sonno] = []
        var quando: Date?
        var dispositivo: Dispositivo?
        var battito: [Punto] = []
        var hrvNotte: [Punto] = []

        init(giorni: [String: [String: Double]] = [:], sonno: [Base.Copia.Sonno] = [], quando: Date? = nil, dispositivo: Dispositivo? = nil, battito: [Punto] = [], hrvNotte: [Punto] = []) {
            self.giorni = giorni
            self.sonno = sonno
            self.quando = quando
            self.dispositivo = dispositivo
            self.battito = battito
            self.hrvNotte = hrvNotte
        }

        enum Chiavi: String, CodingKey { case giorni, sonno, quando, dispositivo, battito, hrvNotte }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: Chiavi.self)
            giorni = try c.decodeIfPresent([String: [String: Double]].self, forKey: .giorni) ?? [:]
            sonno = try c.decodeIfPresent([Base.Copia.Sonno].self, forKey: .sonno) ?? []
            quando = try c.decodeIfPresent(Date.self, forKey: .quando)
            dispositivo = try c.decodeIfPresent(Dispositivo.self, forKey: .dispositivo)
            battito = try c.decodeIfPresent([Punto].self, forKey: .battito) ?? []
            hrvNotte = try c.decodeIfPresent([Punto].self, forKey: .hrvNotte) ?? []
        }
    }

    private(set) var accesso: Accesso?
    private(set) var dati: Dati
    /// Google non accetta più l'accesso: in prova scade dopo sette giorni.
    private(set) var daRifare = false
    /// Mancano i permessi nuovi (attività e impostazioni per batteria, passi, calorie e VO2 max).
    private(set) var daAmpliare = false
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
        if let p = accesso?.permessi {
            daAmpliare = !Self.permessi.allSatisfy(Set(p).contains)
        }
        #if DEBUG
        if Prova.attiva { accesso = Prova.scenario == .fitbit ? Accesso(cliente: "1-prova.apps.googleusercontent.com", access: "", refresh: "prova", scade: 0, permessi: Self.permessi) : nil }
        #endif
    }

    // MARK: Il collegamento

    nonisolated static let permessiBase = ["health_metrics_and_measurements.readonly", "sleep.readonly"].map { "https://www.googleapis.com/auth/googlehealth.\($0)" }
    nonisolated static let permessi = ["health_metrics_and_measurements.readonly", "sleep.readonly", "activity_and_fitness.readonly", "settings.readonly"].map { "https://www.googleapis.com/auth/googlehealth.\($0)" }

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
    /// Accetta anche consenso parziale se ci sono almeno sonno e parametri base.
    func concludi(_ r: Richiesta, _ ritorno: URL) async throws {
        let j = try await Self.gettone(["client_id": r.cliente, "code": r.codice(ritorno), "code_verifier": r.segreto, "redirect_uri": r.rimando, "grant_type": "authorization_code"])
        guard let a = j.access_token.str, let f = j.refresh_token.str else { throw ErroreRete(messaggio: "Google non ha dato un accesso che dura: riprova.") }
        let concessi = Set(j.scope.t.split(separator: " ").map(String.init))
        guard Self.permessiBase.allSatisfy(concessi.contains) else { throw ErroreRete(messaggio: "Mancano i permessi di base: riprova e spunta tutte le voci.") }
        salva(Accesso(cliente: r.cliente, access: a, refresh: f, scade: Date().timeIntervalSince1970 + (j.expires_in.num ?? 3600), permessi: Array(concessi).sorted()))
        daRifare = false
        daAmpliare = !Self.permessi.allSatisfy(concessi.contains)
        await aggiorna(subito: true)
        await Motore.s.aggiorna(subito: true)
    }

    func scollega() {
        let vecchio = accesso?.refresh
        salva(nil)
        (dati, daRifare, daAmpliare, errore) = (Dati(), false, false, nil)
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
        salva(Accesso(cliente: a.cliente, access: nuovo, refresh: j.refresh_token.str ?? a.refresh, scade: Date().timeIntervalSince1970 + (j.expires_in.num ?? 3600), permessi: a.permessi))
        return nuovo
    }

    // MARK: La lettura

    /// Legge gli ultimi giorni, o tre mesi la prima volta. Chiamate vicine aspettano la stessa.
    func aggiorna(subito: Bool = false) async { await parti(subito: subito)?.value }

    /// Aspetta Google, ma non troppo: da chiusa iOS lascia pochi secondi, e i numeri di Salute vengono prima.
    /// La lettura continua lo stesso, e quello che arriva tardi entra al giro dopo.
    func aggiorna(subito: Bool, massimo: TimeInterval) async {
        guard parti(subito: subito, chiusa: massimo <= 6) != nil else { return }
        let fine = Date().addingTimeInterval(massimo)
        while inCorso != nil, Date() < fine { try? await Task.sleep(for: .milliseconds(100)) }
    }

    private func parti(subito: Bool, chiusa: Bool = false) -> Task<Void, Never>? {
        if let inCorso { return inCorso }
        guard collegato, !daRifare || subito else { return nil }
        if !subito, let q = dati.quando {
            // Finché manca la notte di oggi si riprova spesso; quando Perf si apre controlla ogni trenta secondi.
            let completa = dati.giorni[Metrica.hrv.rawValue]?[Formati.iso(Date())] != nil
            if Date().timeIntervalSince(q) < (completa ? (chiusa ? 600 : 30) : 30) { return nil }
        }
        let t = Task {
            await leggi()
            inCorso = nil
        }
        inCorso = t
        return t
    }

    private enum EsitoLettura: Sendable {
        case tipo(Tipo, Result<[J], Error>)
        case somma(Somma, Result<[J], Error>)
        case dispositivi(Result<[J], Error>)
        case battito(Result<[J], Error>)
        case hrvNotte(Result<[J], Error>)
    }

    private func leggi() async {
        do {
            let token = try await self.token(), c = Calendar.current, oggi = c.startOfDay(for: Date())
            let da = c.date(byAdding: .day, value: dati.giorni.isEmpty ? -90 : -14, to: oggi) ?? oggi
            let daAttivita = c.date(byAdding: .day, value: -14, to: oggi) ?? oggi
            let daOre = Date().addingTimeInterval(-36 * 3600)
            let a = c.date(byAdding: .day, value: 1, to: oggi) ?? oggi
            var nuovi = dati, riusciti = 0, guasto: Error?, mancaEsteso = false, estesiOk = true
            await withTaskGroup(of: EsitoLettura.self) { g in
                for t in Tipo.allCases {
                    g.addTask {
                        do { return .tipo(t, .success(try await Self.punti(t, da: da, a: a, token: token))) } catch { return .tipo(t, .failure(error)) }
                    }
                }
                for s in Somma.allCases {
                    g.addTask {
                        do { return .somma(s, .success(try await Self.somma(s, da: daAttivita, a: a, token: token))) } catch { return .somma(s, .failure(error)) }
                    }
                }
                g.addTask {
                    do { return .dispositivi(.success(try await Self.dispositivi(token: token))) } catch { return .dispositivi(.failure(error)) }
                }
                g.addTask {
                    do { return .battito(.success(try await Self.campioni("heart-rate", da: daOre, token: token, pagine: 6))) } catch { return .battito(.failure(error)) }
                }
                g.addTask {
                    do { return .hrvNotte(.success(try await Self.campioni("heart-rate-variability", da: daOre, token: token, pagine: 4))) } catch { return .hrvNotte(.failure(error)) }
                }
                for await esito in g {
                    switch esito {
                    case .tipo(let t, .success(let p)):
                        if !t.opzionale { riusciti += 1 }
                        nuovi.metti(t, p, da: da)
                    case .tipo(let t, .failure(let e)):
                        if t.opzionale {
                            estesiOk = false
                            if Self.ePermessoMancante(e) { mancaEsteso = true }
                        } else {
                            guasto = e
                        }
                    case .somma(let s, .success(let p)):
                        nuovi.mettiSomma(s, p, da: daAttivita)
                    case .somma(_, .failure(let e)):
                        estesiOk = false
                        if Self.ePermessoMancante(e) { mancaEsteso = true }
                    case .dispositivi(.success(let l)):
                        if let d = Self.dispositivo(da: l) { nuovi.dispositivo = d }
                    case .dispositivi(.failure(let e)):
                        estesiOk = false
                        if Self.ePermessoMancante(e) { mancaEsteso = true }
                    case .battito(.success(let p)):
                        nuovi.mettiBattito(p, da: daOre)
                    case .battito(.failure):
                        break
                    case .hrvNotte(.success(let p)):
                        nuovi.mettiHrvNotte(p, da: daOre)
                    case .hrvNotte(.failure):
                        break
                    }
                }
            }
            // Scollegato mentre leggeva: quello che è arrivato non si tiene.
            guard collegato else { return }
            guard riusciti > 0 else { throw guasto ?? ErroreRete(messaggio: "Google non risponde.") }
            if mancaEsteso { daAmpliare = true } else if estesiOk { daAmpliare = false }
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

    /// I tipi giornalieri e il sonno di Google, con il nome che hanno nell'indirizzo.
    enum Tipo: String, CaseIterable, Sendable {
        case hrv = "daily-heart-rate-variability"
        case riposo = "daily-resting-heart-rate"
        case respiro = "daily-respiratory-rate"
        case ossigeno = "daily-oxygen-saturation"
        case temperatura = "daily-sleep-temperature-derivations"
        case vo2 = "daily-vo2-max"
        case sonno = "sleep"

        var opzionale: Bool { self == .vo2 }

        /// Dove sta il valore, e in quale misura di Perf finisce.
        var campo: (String, String, Metrica)? {
            switch self {
            case .hrv: ("dailyHeartRateVariability", "averageHeartRateVariabilityMilliseconds", .hrv)
            case .riposo: ("dailyRestingHeartRate", "beatsPerMinute", .riposo)
            case .respiro: ("dailyRespiratoryRate", "breathsPerMinute", .respiro)
            case .ossigeno: ("dailyOxygenSaturation", "averagePercentage", .ossigeno)
            case .temperatura: ("dailySleepTemperatureDerivations", "nightlyTemperatureCelsius", .polso)
            case .vo2: ("dailyVo2Max", "vo2Max", .vo2)
            case .sonno: nil
            }
        }

        /// Nei filtri i trattini diventano trattini bassi. Il sonno si può cercare solo da quando finisce.
        func filtro(da: Date, a: Date) -> String {
            let f = self == .sonno ? "sleep.interval.civil_end_time" : rawValue.replacingOccurrences(of: "-", with: "_") + ".date"
            return "\(f) >= \"\(Formati.iso(da))\" AND \(f) < \"\(Formati.iso(a))\""
        }
    }

    /// I totali giornalieri di attività letti con `dailyRollUp`.
    enum Somma: String, CaseIterable, Sendable {
        case passi = "steps"
        case energia = "active-energy-burned"
        case distanza = "distance"
        case minutiAttivi = "active-zone-minutes"
    }

    private nonisolated static func ePermessoMancante(_ e: Error) -> Bool {
        (e as? ErroreRete)?.codice == 403 && e.localizedDescription.contains("Mancano dei permessi")
    }

    /// Perché Google ha detto di no, con che cosa fare quando si può fare qualcosa.
    nonisolated static func spiega(_ codice: Int, _ j: J) -> String {
        let motivi = j.error.details.list.compactMap(\.reason.str)
        if motivi.contains("SERVICE_DISABLED") { return "Nel tuo progetto Google la Google Health API è spenta: attivala, aspetta qualche minuto e riprova." }
        if motivi.contains("ACCESS_TOKEN_SCOPE_INSUFFICIENT") { return "Mancano dei permessi: scollega Google, ricollegalo e spunta tutte le voci." }
        return switch codice {
        case 403: "Google non dà il permesso: controlla che la Google Health API sia attiva nel tuo progetto."
        case 429: "Google chiede di rallentare: riprovo alla prossima."
        default: "Google ha risposto \(codice)."
        }
    }

    /// Estrae il Fitbit Air (o il primo dispositivo disponibile) da `pairedDevices`.
    nonisolated static func dispositivo(da lista: [J]) -> Dispositivo? {
        guard !lista.isEmpty else { return nil }
        func eFitbit(_ j: J) -> Bool {
            let testo = [j.displayName.t, j.deviceVersion.t, j.model.t, j.manufacturer.t, j.type.t].joined(separator: " ").lowercased()
            return testo.contains("fitbit") || testo.contains("air")
        }
        let scelto = lista.first(where: eFitbit) ?? lista[0]
        let nome = scelto.displayName.str ?? scelto.deviceVersion.str ?? scelto.model.str ?? "Fitbit"
        let batteria = scelto.batteryLevel.int.map { min(100, max(0, $0)) }
        let statoBatteria = scelto.batteryStatus.str
        let ultimaSync = scelto.lastSyncTime.str.flatMap(dataISO)
        let firmware = scelto.firmwareVersion.str ?? scelto.softwareVersion.str
        return Dispositivo(nome: nome, batteria: batteria, statoBatteria: statoBatteria, ultimaSync: ultimaSync, firmware: firmware)
    }

    nonisolated static func dataISO(_ t: String) -> Date? {
        (try? Date(t, strategy: .iso8601)) ?? (try? Date(t, strategy: Date.ISO8601FormatStyle(includingFractionalSeconds: true)))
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
            guard codice == 200 else { throw ErroreRete(messaggio: spiega(codice, j), codice: codice) }
            tutti += j.dataPoints.list
            guard let n = j.nextPageToken.str, !n.isEmpty else { break }
            pagina = n
        }
        return tutti
    }

    private nonisolated static func dispositivi(token: String) async throws -> [J] {
        var c = URLComponents(string: "\(api)/v4/users/me/pairedDevices")
        c?.queryItems = [URLQueryItem(name: "pageSize", value: "25")]
        guard let u = c?.url else { throw ErroreRete(messaggio: "Indirizzo non valido") }
        var q = URLRequest(url: u)
        q.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        let (d, r) = try await rete.data(for: q)
        let codice = (r as? HTTPURLResponse)?.statusCode ?? 0
        let j = J.parse(d)
        guard codice == 200 else { throw ErroreRete(messaggio: spiega(codice, j), codice: codice) }
        return j.pairedDevices.list
    }

    private nonisolated static func somma(_ s: Somma, da: Date, a: Date, token: String) async throws -> [J] {
        func civile(_ d: Date) -> [String: Any] {
            let p = Calendar.current.dateComponents([.year, .month, .day], from: d)
            return [
                "date": ["year": p.year ?? 2026, "month": p.month ?? 1, "day": p.day ?? 1],
                "time": ["hours": 0, "minutes": 0, "seconds": 0, "nanos": 0],
            ]
        }
        var tutti: [J] = [], pagina: String?
        guard let u = URL(string: "\(api)/v4/users/me/dataTypes/\(s.rawValue)/dataPoints:dailyRollUp") else { throw ErroreRete(messaggio: "Indirizzo non valido") }
        for _ in 0..<5 {
            var corpo: [String: Any] = [
                "range": ["start": civile(da), "end": civile(a)],
                "windowSizeDays": 1,
                "pageSize": 100,
            ]
            if let pagina { corpo["pageToken"] = pagina }
            var q = URLRequest(url: u)
            q.httpMethod = "POST"
            q.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
            q.setValue("application/json", forHTTPHeaderField: "Content-Type")
            q.httpBody = try JSONSerialization.data(withJSONObject: corpo)
            let (d, r) = try await rete.data(for: q)
            let codice = (r as? HTTPURLResponse)?.statusCode ?? 0
            let j = J.parse(d)
            guard codice == 200 else { throw ErroreRete(messaggio: spiega(codice, j), codice: codice) }
            tutti += j.rollupDataPoints.list
            guard let n = j.nextPageToken.str, !n.isEmpty else { break }
            pagina = n
        }
        return tutti
    }

    private nonisolated static func campioni(_ tipo: String, da: Date, token: String, pagine: Int) async throws -> [J] {
        var tutti: [J] = [], pagina: String?
        let filtro = "\(tipo.replacingOccurrences(of: "-", with: "_")).sample_time.physical_time >= \"\(da.formatted(.iso8601))\""
        for _ in 0..<pagine {
            var c = URLComponents(string: "\(api)/v4/users/me/dataTypes/\(tipo)/dataPoints")
            var voci = [URLQueryItem(name: "filter", value: filtro), URLQueryItem(name: "pageSize", value: "100")]
            if let pagina { voci.append(URLQueryItem(name: "pageToken", value: pagina)) }
            c?.queryItems = voci
            guard let u = c?.url else { throw ErroreRete(messaggio: "Indirizzo non valido") }
            var q = URLRequest(url: u)
            q.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
            let (d, r) = try await rete.data(for: q)
            let codice = (r as? HTTPURLResponse)?.statusCode ?? 0
            let j = J.parse(d)
            guard codice == 200 else { throw ErroreRete(messaggio: spiega(codice, j), codice: codice) }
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
                guard let anno = g.year.int, let mese = g.month.int, let giorno = g.day.int else { continue }
                let n = p[oggetto][valore].num ?? (t == .vo2 ? p[oggetto].value.num : nil)
                guard let n, n.isFinite, n > 0 else { continue }
                v[String(format: "%04d-%02d-%02d", anno, mese, giorno)] = n
            }
            giorni[metrica.rawValue] = v
        } else {
            sonno = sonno.filter { $0.b < da } + suoi.flatMap { Self.fasi($0.sleep) }
        }
    }

    /// Salva i totali giornalieri di attività restituiti da `dailyRollUp`.
    mutating func mettiSomma(_ t: Google.Somma, _ punti: [J], da: Date) {
        let isoDa = Formati.iso(da)
        let metrica: Metrica = switch t {
        case .passi: .passi
        case .energia: .energia
        case .distanza: .distanza
        case .minutiAttivi: .esercizio
        }
        var v = (giorni[metrica.rawValue] ?? [:]).filter { $0.key < isoDa }
        for p in punti {
            guard let chiave = Self.dataChiave(p) else { continue }
            let valore: Double? = switch t {
            case .passi:
                p.steps.countSum.num ?? p.steps.count.num
            case .energia:
                p.activeEnergyBurned.kcalSum.num ?? p.activeEnergyBurned.kilocaloriesSum.num ?? p.activeEnergyBurned.caloriesSum.num ?? p.activeEnergyBurned.valueSum.num
            case .distanza:
                (p.distance.metersSum.num ?? p.distance.distanceMetersSum.num ?? p.distance.millimetersSum.num.map { $0 / 1000 }).map { $0 / 1000 }
            case .minutiAttivi: {
                let a = p.activeZoneMinutes
                let parti = [a.sumInFatBurnHeartZone.num, a.sumInCardioHeartZone.num, a.sumInPeakHeartZone.num].compactMap { $0 }
                return !parti.isEmpty ? parti.reduce(0, +) : (a.minutesSum.num ?? a.totalMinutesSum.num ?? a.valueSum.num)
            }()
            }
            guard let valore, valore.isFinite, valore >= 0 else { continue }
            v[chiave] = valore
        }
        giorni[metrica.rawValue] = v
    }

    /// Salva il battito intraday del Fitbit (ultime 48 ore).
    mutating func mettiBattito(_ punti: [J], da: Date) {
        let taglio = Date().addingTimeInterval(-48 * 3600)
        var mappa = Dictionary(uniqueKeysWithValues: battito.filter { $0.ora >= taglio && $0.ora < da }.map { ($0.ora, $0.valore) })
        for p in punti where p.dataSource.platform.t == "FITBIT" {
            let h = p.heartRate
            guard let iso = h.sampleTime.physicalTime.str ?? h.sampleTime.str,
                  let ora = Google.dataISO(iso),
                  let bpm = h.beatsPerMinute.num ?? h.bpm.num ?? h.value.num,
                  bpm.isFinite, (25...240).contains(bpm) else { continue }
            mappa[ora] = bpm
        }
        battito = mappa.map { Punto(ora: $0.key, valore: $0.value) }.sorted { $0.ora < $1.ora }
    }

    /// Salva la HRV ogni 5 minuti del Fitbit (ultime 72 ore).
    mutating func mettiHrvNotte(_ punti: [J], da: Date) {
        let taglio = Date().addingTimeInterval(-72 * 3600)
        var mappa = Dictionary(uniqueKeysWithValues: hrvNotte.filter { $0.ora >= taglio && $0.ora < da }.map { ($0.ora, $0.valore) })
        for p in punti where p.dataSource.platform.t == "FITBIT" {
            let h = p.heartRateVariability
            guard let iso = h.sampleTime.physicalTime.str ?? h.sampleTime.str,
                  let ora = Google.dataISO(iso),
                  let ms = h.rootMeanSquareOfSuccessiveDifferencesMilliseconds.num ?? h.rmssdMilliseconds.num ?? h.rmssd.num ?? h.value.num,
                  ms.isFinite, ms > 0, ms < 400 else { continue }
            mappa[ora] = ms
        }
        hrvNotte = mappa.map { Punto(ora: $0.key, valore: $0.value) }.sorted { $0.ora < $1.ora }
    }

    private static func dataChiave(_ p: J) -> String? {
        for g in [p.date, p.range.start.date, p.start.date] {
            if let anno = g.year.int, let mese = g.month.int, let giorno = g.day.int {
                return String(format: "%04d-%02d-%02d", anno, mese, giorno)
            }
        }
        if let iso = p.startTime.str ?? p.interval.civilStartTime.str, iso.count >= 10 {
            return String(iso.prefix(10))
        }
        return nil
    }

    private static func fasi(_ s: J) -> [Base.Copia.Sonno] {
        return s.stages.list.compactMap { f in
            guard let a = f.startTime.str.flatMap(Google.dataISO), let b = f.endTime.str.flatMap(Google.dataISO), b > a else { return nil }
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
    /// Per le altre misure della notte vale il bracciale e il passato del Garmin si allinea.
    /// Per passi, calorie, distanza e minuti attivi riempie i buchi e negli ultimi due giorni tiene il valore più recente.
    func sopra(_ base: Base) -> Base {
        var b = base
        let chiavi = b.giorni.map(Formati.iso)
        func serie(_ m: Metrica) -> [Double?] { chiavi.map { giorni[m.rawValue]?[$0] } }
        if serie(.hrv).contains(where: { $0 != nil }) { b.metriche[.hrv] = serie(.hrv) }
        for m in [Metrica.riposo, .respiro, .ossigeno, .polso] where serie(m).contains(where: { $0 != nil }) {
            b.metriche[m] = Polso.unaSerie([Google.fonte: serie(m), "salute": b.serie(m)], giorni: chiavi.count)
        }
        if serie(.vo2).contains(where: { $0 != nil }) {
            let salute = b.serie(.vo2), g = serie(.vo2)
            b.metriche[.vo2] = chiavi.indices.map { salute[$0] ?? g[$0] }
        }
        for m in [Metrica.passi, .energia, .distanza, .esercizio] where serie(m).contains(where: { $0 != nil }) {
            let salute = b.serie(m), g = serie(m)
            b.metriche[m] = chiavi.indices.map { i in
                let recente = i >= chiavi.count - 2
                switch (salute[i], g[i]) {
                case (let s?, let gv?): return recente ? max(s, gv) : s
                case (let s?, nil): return s
                case (nil, let gv?): return gv
                case (nil, nil): return nil
                }
            }
        }
        b.battitoGoogle = battito.map { ScoringTimedValue(start: $0.ora, end: $0.ora, value: $0.valore) }
        b.hrvGoogle = hrvNotte.map { ScoringTimedValue(start: $0.ora, end: $0.ora, value: $0.valore) }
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
