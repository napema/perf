//
//  Life.swift
//  Prism
//

import Foundation
import Observation

/// La giornata come la dà Life, in sola lettura: impegni, cose da fare e
/// allenamento. Life resta l'unico proprietario, qui non si salva niente.
nonisolated struct LifeGiornata: Equatable, Sendable, Decodable {
    struct Evento: Equatable, Sendable, Decodable {
        var titolo: String
        /// "HH:MM"; nil se dura tutto il giorno.
        var inizio: String?
        var fine: String?
    }

    struct Compito: Equatable, Sendable, Decodable {
        var titolo: String
        var ora: String?
        var in_ritardo: Bool?
    }

    struct Seduta: Equatable, Sendable, Decodable {
        var titolo: String
        var ora: String?
        var stato: String?
        var dettagli: String?

        var fatta: Bool { stato == "fatto" }
    }

    struct Allenamenti: Equatable, Sendable, Decodable {
        var oggi: Seduta?
    }

    /// Il giorno di cui parla, "AAAA-MM-GG".
    var oggi: String
    var eventi: [Evento]
    var task: [Compito]
    var training: Allenamenti?

    var seduta: Seduta? { training?.oggi }

    /// Gli impegni non ancora finiti, all'ora data ("HH:MM").
    func davanti(_ ora: String) -> [Evento] {
        eventi.filter { ($0.fine ?? "99") > ora }.sorted { ($0.inizio ?? "") < ($1.inizio ?? "") }
    }

    /// Che cosa fare della seduta di oggi con questo recupero. Nil se non c'è
    /// una seduta da fare o se il recupero non si conosce ancora.
    func consiglio(_ livello: Giornata.Livello) -> String? {
        guard let seduta, !seduta.fatta else { return nil }
        switch livello {
        case .impara: return nil
        case .recupera: return "Il recupero è basso: falla facile o spostala."
        case .misura: return "Falla, ma resta dentro l'obiettivo di sforzo."
        case .spingi: return "Giornata giusta per farla a fondo."
        }
    }
}

/// Il collegamento con Life: un indirizzo personale, tenuto nel portachiavi di
/// questo iPhone, che si legge e basta.
@MainActor
@Observable
final class Life {
    static let shared = Life()

    enum Stato: Equatable { case scollegata, legge, pronta, errore }

    private(set) var stato: Stato
    private(set) var giornata: LifeGiornata?

    @ObservationIgnored private var letta: Date?
    private nonisolated static let conto = "perf.life"

    init() {
        stato = AskKeychain.read(Self.conto) == nil ? .scollegata : .legge
    }

    /// Prende l'indirizzo dal testo copiato in Life. Falso se non c'è.
    func collega(_ testo: String) -> Bool {
        guard let url = Self.indirizzo(in: testo) else { return false }
        AskKeychain.save(url.absoluteString, for: Self.conto)
        stato = .legge
        letta = nil
        Task { await leggi() }
        return true
    }

    func scollega() {
        AskKeychain.delete(Self.conto)
        giornata = nil
        letta = nil
        stato = .scollegata
    }

    /// Rilegge la giornata, al massimo una volta al minuto. Se la rete manca
    /// resta quella di prima, purché sia di oggi.
    func leggi(adesso: Date = Date()) async {
        if let letta, adesso.timeIntervalSince(letta) < 60 { return }
        guard let testo = AskKeychain.read(Self.conto), let url = URL(string: testo) else {
            stato = .scollegata
            return
        }
        var richiesta = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
        richiesta.setValue("application/json", forHTTPHeaderField: "Accept")
        do {
            let (dati, risposta) = try await URLSession.shared.data(for: richiesta)
            guard (risposta as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
            giornata = try JSONDecoder().decode(LifeGiornata.self, from: dati)
            letta = adesso
            stato = .pronta
        } catch {
            if giornata?.oggi != Self.giorno(adesso) { giornata = nil }
            stato = giornata == nil ? .errore : .pronta
        }
    }

    /// L'indirizzo dentro lo script del widget di Life, o da solo. Solo https.
    nonisolated static func indirizzo(in testo: String) -> URL? {
        let pulito = testo.trimmingCharacters(in: .whitespacesAndNewlines)
        let trovato: String
        if let segno = pulito.range(of: "INDIRIZZO = '") {
            guard let fine = pulito[segno.upperBound...].firstIndex(of: "'") else { return nil }
            trovato = String(pulito[segno.upperBound..<fine])
        } else {
            trovato = pulito
        }
        guard !trovato.contains(where: \.isWhitespace), let url = URL(string: trovato),
              url.scheme == "https", url.host?.isEmpty == false else { return nil }
        return url
    }

    nonisolated static func giorno(_ data: Date) -> String {
        let parti = Calendar.current.dateComponents([.year, .month, .day], from: data)
        return String(format: "%04d-%02d-%02d", parti.year ?? 0, parti.month ?? 0, parti.day ?? 0)
    }

    nonisolated static func ora(_ data: Date) -> String {
        let parti = Calendar.current.dateComponents([.hour, .minute], from: data)
        return String(format: "%02d:%02d", parti.hour ?? 0, parti.minute ?? 0)
    }
}
