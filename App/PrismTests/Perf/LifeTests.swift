//
//  LifeTests.swift
//  PrismTests
//

import Foundation
import Testing
@testable import Prism

/// La giornata di Life: come si legge, e che cosa se ne ricava. Dati inventati.
@Suite("Life")
struct LifeTests {
    private static let json = """
    {"oggi":"2027-01-10","titolo":"domenica 10 gennaio","eventi":[
      {"id":"b","titolo":"Cena","inizio":"20:00","fine":"22:00","colore":"#fff"},
      {"id":"a","titolo":"Lezione","inizio":"09:00","fine":"11:00"},
      {"id":"c","titolo":"Festa","inizio":null,"fine":null}],
     "task":[{"id":"t","titolo":"Spesa","ora":null,"in_ritardo":true}],
     "training":{"oggi":{"id":"s","titolo":"Corsa lenta","ora":"18:00","stato":"da_fare","dettagli":"8 km"},"prossime":[]}}
    """

    private func giornata() throws -> LifeGiornata {
        try JSONDecoder().decode(LifeGiornata.self, from: Data(Self.json.utf8))
    }

    @Test("Legge impegni, cose da fare e allenamento")
    func legge() throws {
        let giornata = try giornata()
        #expect(giornata.seduta?.titolo == "Corsa lenta")
        #expect(giornata.task.first?.in_ritardo == true)
        #expect(giornata.davanti("12:00").map(\.titolo) == ["Festa", "Cena"])
    }

    @Test("Senza allenamenti si legge lo stesso")
    func senzaAllenamenti() throws {
        let corto = #"{"oggi":"2027-01-10","eventi":[],"task":[]}"#
        let giornata = try JSONDecoder().decode(LifeGiornata.self, from: Data(corto.utf8))
        #expect(giornata.seduta == nil)
        #expect(giornata.consiglio(.spingi) == nil)
    }

    @Test("Il consiglio segue il recupero, e tace a seduta fatta")
    func consiglio() throws {
        var giornata = try giornata()
        #expect(giornata.consiglio(.impara) == nil)
        #expect(giornata.consiglio(.recupera) != giornata.consiglio(.spingi))
        giornata.training?.oggi?.stato = "fatto"
        #expect(giornata.consiglio(.spingi) == nil)
    }

    @Test("Trova l'indirizzo nello script, e accetta solo https")
    func indirizzo() {
        let script = "// Life\nconst INDIRIZZO = 'https://esempio.test/w?k=1';\nconst CODICE = 'https://altro.test/c.js';"
        #expect(Life.indirizzo(in: script)?.absoluteString == "https://esempio.test/w?k=1")
        #expect(Life.indirizzo(in: " https://esempio.test/w ")?.host == "esempio.test")
        #expect(Life.indirizzo(in: "http://esempio.test/w") == nil)
        #expect(Life.indirizzo(in: "ciao a tutti") == nil)
    }
}
