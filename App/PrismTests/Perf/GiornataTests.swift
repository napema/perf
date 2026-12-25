//
//  GiornataTests.swift
//  PrismTests
//

import Foundation
import Testing
@testable import Prism

/// Numeri inventati: nessun dato reale nei test.
@Suite("Giornata")
struct GiornataTests {
    @Test("Le soglie del recupero", arguments: [(33, Giornata.Livello.recupera), (34, .misura), (66, .misura), (67, .spingi)])
    func soglie(_ recupero: Int, _ atteso: Giornata.Livello) {
        #expect(Giornata.Livello(recupero: recupero) == atteso)
    }

    @Test("Senza dati la pagina lo dice e non inventa zeri")
    func vuota() {
        let giornata = Giornata(scores: nil, inputs: nil)
        #expect(giornata.livello == .impara)
        #expect(giornata.recupero == nil)
        #expect(giornata.obiettivo == nil)
        #expect(giornata.parametri.allSatisfy { $0.testo == nil && $0.posizione == nil })
    }

    @Test("Il consiglio segue l'obiettivo")
    func consiglio() {
        #expect(Giornata.consiglio(sforzo: 20, obiettivo: 30...45).contains("10 punti"))
        #expect(Giornata.consiglio(sforzo: 40, obiettivo: 30...45).contains("nell'obiettivo"))
        #expect(Giornata.consiglio(sforzo: 60, obiettivo: 30...45).contains("superato"))
    }

    @Test("La fascia ignora oggi e vuole cinque giorni")
    func fascia() {
        #expect(Giornata.fascia([50, 50, 50, 50, 90], minimo: 4) == nil)
        #expect(Giornata.fascia([50, 50, 50, 50, 50, 90], minimo: 4) == 46...54)
    }

    @Test("Le ore girano dopo mezzanotte")
    func ore() {
        #expect(Giornata.ora(23.2) == "23:10")
        #expect(Giornata.ora(24.5) == "00:30")
        #expect(Giornata.durata(7.5) == "7 h 30")
    }

    @Test("La domanda arriva intera al comando")
    func andata() throws {
        let url = try #require(ClaudeComando.indirizzo("5 + 5 & è?"))
        let testo = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "text" }?.value
        #expect(testo == "5 + 5 & è?")
        #expect(url.absoluteString.contains("%2B"))
    }

    @Test("La risposta torna, e un altro indirizzo non è per Claude")
    func ritorno() throws {
        let buona = try #require(URL(string: "soma://claude/risposta?result=Corri%20piano"))
        #expect(ClaudeComando.esito(buona) == .success("Corri piano"))
        let vuota = try #require(URL(string: "soma://claude/risposta"))
        #expect(ClaudeComando.esito(vuota) == .failure(ClaudeComando.rispostaVuota))
        let altra = try #require(URL(string: "soma://sleep"))
        #expect(ClaudeComando.esito(altra) == nil)
    }
}
