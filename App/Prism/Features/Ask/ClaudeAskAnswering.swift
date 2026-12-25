//
//  ClaudeAskAnswering.swift
//  Prism
//

import Foundation

/// Le risposte di Claude attraverso il comando rapido: arrivano tutte insieme,
/// quando il comando torna in Perf.
struct ClaudeAskAnswering: AskAnswering {
    /// Il testo completo da mandare, con i dati di oggi, data la conversazione.
    let testo: @MainActor @Sendable ([(utente: Bool, testo: String)]) -> String

    func stream(messages: [AskMessage], facts: AskFacts) -> AsyncThrowingStream<String, Error> {
        AsyncThrowingStream { continuation in
            Task { @MainActor in
                let messaggi = messages.map { (utente: $0.role == .user, testo: $0.text) }
                ClaudeComando.shared.chiedi(testo(messaggi), continuation)
            }
        }
    }
}
