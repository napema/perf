//
//  ClaudeComando.swift
//  Prism
//

import Foundation
import Observation
#if os(iOS)
import UIKit
#endif

/// Claude senza API: la domanda passa al comando rapido "Perf Claude", che la
/// dà all'app Claude con l'abbonamento della persona, e la risposta torna qui
/// con l'indirizzo di ritorno dei Comandi.
@MainActor
@Observable
final class ClaudeComando {
    static let shared = ClaudeComando()

    nonisolated static let nome = "Perf Claude"
    nonisolated static let host = "claude"

    /// Una domanda scelta fuori dalla pagina di Claude, da fare appena si apre.
    var domandaInAttesa: String?

    @ObservationIgnored private var attesa: AsyncThrowingStream<String, Error>.Continuation?

    /// Apre il comando con `testo` e tiene aperta `attesa` fino alla risposta.
    func chiedi(_ testo: String, _ continuation: AsyncThrowingStream<String, Error>.Continuation) {
        attesa?.finish(throwing: CancellationError())
        attesa = continuation
        #if os(iOS)
        guard let url = Self.indirizzo(testo) else {
            chiudi(.failure(Self.nonRiuscito))
            return
        }
        UIApplication.shared.open(url) { aperto in
            Task { @MainActor in
                if !aperto { ClaudeComando.shared.chiudi(.failure(Self.nonRiuscito)) }
            }
        }
        #else
        chiudi(.failure(Self.nonRiuscito))
        #endif
    }

    /// Prende l'indirizzo di ritorno. Falso se non è per Claude.
    func ricevi(_ url: URL) -> Bool {
        guard let esito = Self.esito(url) else { return false }
        chiudi(esito)
        return true
    }

    private func chiudi(_ esito: Result<String, AskFailure>) {
        switch esito {
        case .success(let testo):
            attesa?.yield(testo)
            attesa?.finish()
        case .failure(let errore):
            attesa?.finish(throwing: errore)
        }
        attesa = nil
    }

    // MARK: - Gli indirizzi

    nonisolated static func indirizzo(_ testo: String) -> URL? {
        var parti = URLComponents()
        parti.scheme = "shortcuts"
        parti.host = "x-callback-url"
        parti.path = "/run-shortcut"
        parti.queryItems = [
            URLQueryItem(name: "name", value: nome),
            URLQueryItem(name: "input", value: "text"),
            URLQueryItem(name: "text", value: testo),
            URLQueryItem(name: "x-success", value: "soma://\(host)/risposta"),
            URLQueryItem(name: "x-cancel", value: "soma://\(host)/annullata"),
            URLQueryItem(name: "x-error", value: "soma://\(host)/errore"),
        ]
        // Un più nella domanda arriverebbe come uno spazio.
        parti.percentEncodedQuery = parti.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        return parti.url
    }

    nonisolated static func esito(_ url: URL) -> Result<String, AskFailure>? {
        guard url.scheme == "soma", url.host == host else { return nil }
        let valori = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        switch url.lastPathComponent {
        case "risposta":
            let testo = valori.first { $0.name == "result" }?.value?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            return testo.isEmpty ? .failure(rispostaVuota) : .success(testo)
        case "annullata":
            return .failure(AskFailure(kind: .refused, title: "Domanda annullata",
                                       detail: "Il comando è stato interrotto prima della risposta.", opensSettings: false))
        default:
            return .failure(nonRiuscito)
        }
    }

    nonisolated static let nonRiuscito = AskFailure(
        kind: .server, title: "Il comando \u{201C}\(nome)\u{201D} non è partito",
        detail: "Va creato una volta sola nell'app Comandi: apri le istruzioni.", opensSettings: true)

    nonisolated static let rispostaVuota = AskFailure(
        kind: .server, title: "Claude non ha restituito testo",
        detail: "L'ultima azione del comando deve restituire la risposta di Claude.", opensSettings: true)
}

/// Che cosa Claude riceve con ogni domanda: chi è, e i numeri di oggi.
nonisolated enum ContestoClaude {
    static func testo(giornata: Giornata, serie: SomaScores?, messaggi: [(utente: Bool, testo: String)],
                      life: LifeGiornata? = nil, adesso: Date = Date()) -> String {
        var righe = [
            "Sei il coach di salute e prestazione dentro Perf, l'app personale di chi scrive.",
            "Rispondi in italiano, in modo diretto: prima la risposta, poi il perché con i numeri qui sotto, poi una sola cosa da fare. Massimo 120 parole, testo semplice senza formattazione.",
            "Se un dato manca, dillo. Non fare diagnosi. Se hai il connettore Life e la domanda riguarda impegni, allenamenti o pasti, usalo.",
            "",
            "DATI DI ADESSO (\(data(adesso)))",
        ]
        righe.append("Recupero \(voce(giornata.recupero)), sonno \(voce(giornata.sonno)), sforzo \(voce(giornata.sforzo)), stress \(voce(giornata.stress)), energia \(voce(giornata.energia)). Tutti su 100.")
        if let obiettivo = giornata.obiettivo {
            righe.append("Obiettivo di sforzo oggi: da \(obiettivo.lowerBound) a \(obiettivo.upperBound).")
        }
        righe.append("Giudizio di Perf: \(giornata.livello.titolo). \(giornata.motivo)")
        for parametro in giornata.parametri {
            guard let valore = parametro.testo else { continue }
            var riga = "\(parametro.tipo.nome): \(valore) \(parametro.tipo.unita)"
            if let fascia = parametro.fascia {
                let basso = Giornata.numero(fascia.lowerBound, decimali: parametro.tipo.decimali)
                let alto = Giornata.numero(fascia.upperBound, decimali: parametro.tipo.decimali)
                riga += " (di solito da \(basso) a \(alto))"
            }
            righe.append(riga)
        }
        if let debito = giornata.debito { righe.append("Debito di sonno: \(Giornata.durata(debito)).") }
        if let stasera = giornata.stasera {
            righe.append("Sonno che serve stanotte: \(stasera.bisogno); a letto entro le \(stasera.letto).")
        }
        if let serie {
            righe.append("Ultimi 7 giorni, dal più vecchio a oggi. Recupero: \(elenco(serie.recoverySeries)). Sonno: \(elenco(serie.sleepSeries)). Sforzo: \(elenco(serie.strainSeries)).")
        }
        if let life {
            righe.append("")
            righe.append("LA GIORNATA IN LIFE")
            if let seduta = life.seduta {
                let dove = [seduta.ora, seduta.dettagli].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: ", ")
                righe.append("Allenamento: \(seduta.titolo)\(dove.isEmpty ? "" : " (\(dove))"), \(seduta.fatta ? "fatto" : "da fare").")
            }
            righe += life.davanti(Life.ora(adesso)).prefix(8).map { "Impegno: \($0.titolo), \($0.inizio.map { "alle \($0)" } ?? "tutto il giorno")." }
            righe += life.task.prefix(8).map { "Da fare: \($0.titolo)\($0.in_ritardo == true ? ", in ritardo" : "")." }
        }
        let precedenti = messaggi.dropLast().suffix(6)
        if !precedenti.isEmpty {
            righe.append("")
            righe.append("CONVERSAZIONE FINORA")
            righe += precedenti.map { "\($0.utente ? "Io" : "Tu"): \($0.testo.prefix(600))" }
        }
        righe.append("")
        righe.append("DOMANDA: \(messaggi.last?.testo ?? "")")
        return righe.joined(separator: "\n")
    }

    static func domande(_ giornata: Giornata) -> [String] {
        let prima = switch giornata.livello {
        case .impara: "Che cosa puoi già dirmi dei miei dati?"
        case .recupera: "Perché il recupero è basso e cosa faccio oggi?"
        case .misura: "Che allenamento va bene oggi?"
        case .spingi: "Come sfrutto al meglio questa giornata?"
        }
        return [prima, "Com'è andata la notte?", "Come sta andando la settimana?"]
    }

    private static func voce(_ valore: Int?) -> String { valore.map(String.init) ?? "non disponibile" }

    private static func elenco(_ serie: [Double?]) -> String {
        serie.suffix(7).map { $0.map { "\(Int($0.rounded()))" } ?? "manca" }.joined(separator: ", ")
    }

    private static func data(_ giorno: Date) -> String {
        giorno.formatted(.dateTime.weekday(.wide).day().month(.wide).hour().minute().locale(Locale(identifier: "it_IT")))
    }
}
