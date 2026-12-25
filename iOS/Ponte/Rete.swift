import Foundation

// Al posto della Rete di Life: dentro Perf l'accesso è uno solo ed è di Perf. Due sessioni con lo
// stesso token si butterebbero fuori a vicenda, quindi qui si chiede il token a chi ce l'ha.

struct Sessione: Codable {
    var access: String
    var refresh: String
    var scade: Double
    var userId: String
    var email: String?
}

struct ErroreRete: LocalizedError {
    let messaggio: String
    var errorDescription: String? { messaggio }
}

final class Rete: ObservableObject {
    static let s = Rete()

    @Published private(set) var sessione: Sessione?
    var chiediToken: (() async throws -> String)?

    private let urlBase = Config.supabaseUrl
    private let sessioneURL: URLSession = {
        let c = URLSessionConfiguration.default
        c.timeoutIntervalForRequest = 30
        c.waitsForConnectivity = false
        return URLSession(configuration: c)
    }()

    var connesso: Bool { sessione != nil }
    var tokenCorrente: String? { sessione?.access }

    func imposta(utente: String?, email: String?, token: String?) {
        guard let utente, let token else {
            if sessione != nil { sessione = nil }
            return
        }
        guard sessione?.userId != utente || sessione?.access != token else { return }
        sessione = Sessione(access: token, refresh: "", scade: 0, userId: utente, email: email)
    }

    // L'accesso si fa e si toglie dalle impostazioni di Perf.
    private func altrove() -> ErroreRete { ErroreRete(messaggio: "L'accesso si gestisce dal profilo di Perf.") }
    func inviaCodice(email: String) async throws { throw altrove() }
    func verificaCodice(email: String, codice: String) async throws { throw altrove() }
    func verificaLink(_ testo: String) async throws { throw altrove() }
    func accedi(email: String, password: String) async throws { throw altrove() }
    func cambiaPassword(_ nuova: String) async throws { throw altrove() }
    func esci() {}

    func token() async throws -> String {
        guard let chiediToken, sessione != nil else { throw ErroreRete(messaggio: "Accesso non fatto") }
        return try await chiediToken()
    }

    // MARK: REST

    func chiedi(_ url: String, metodo: String, corpo: Data? = nil, intestazioni: [String: String] = [:], autenticato: Bool = true) async throws -> (Data, HTTPURLResponse) {
        guard let u = URL(string: url) else { throw ErroreRete(messaggio: "Indirizzo non valido") }
        var q = URLRequest(url: u)
        q.httpMethod = metodo
        q.httpBody = corpo
        q.setValue(Config.supabaseKey, forHTTPHeaderField: "apikey")
        q.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if autenticato { q.setValue("Bearer \(try await token())", forHTTPHeaderField: "Authorization") }
        for (k, v) in intestazioni { q.setValue(v, forHTTPHeaderField: k) }
        let (d, r) = try await sessioneURL.data(for: q)
        guard let h = r as? HTTPURLResponse else { throw ErroreRete(messaggio: "Risposta non valida") }
        if !(200..<300).contains(h.statusCode) {
            let e = J.parse(d)
            throw ErroreRete(messaggio: e.msg.str ?? e.message.str ?? e.error_description.str ?? e.error.str ?? "Errore \(h.statusCode)")
        }
        return (d, h)
    }

    func righe(_ tabella: String, _ query: String, da: Int, a: Int) async throws -> [J] {
        let (d, _) = try await chiedi("\(urlBase)/rest/v1/\(tabella)?\(query)", metodo: "GET", intestazioni: ["Range": "\(da)-\(a)", "Range-Unit": "items"])
        return J.parse(d).list
    }

    func upsert(_ tabella: String, _ righe: [J], conflitto: String = "id") async throws {
        _ = try await chiedi("\(urlBase)/rest/v1/\(tabella)?on_conflict=\(conflitto)", metodo: "POST", corpo: J.arr(righe).codificato, intestazioni: ["Prefer": "resolution=merge-duplicates"])
    }

    func elimina(_ tabella: String, ids: [String]) async throws {
        let lista = ids.joined(separator: ",")
        _ = try await chiedi("\(urlBase)/rest/v1/\(tabella)?id=in.(\(lista))", metodo: "DELETE")
    }

    func funzione(_ nome: String) async throws {
        _ = try await chiedi("\(urlBase)/functions/v1/\(nome)", metodo: "POST", corpo: Data("{}".utf8))
    }
}
