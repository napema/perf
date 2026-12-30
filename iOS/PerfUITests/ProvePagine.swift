import XCTest

/// L'app intera, guidata come farebbe una persona: Salute riempita di giorni inventati, una Life finta, ogni pagina aperta e guardata.
class Prove: XCTestCase {
    var app: XCUIApplication!
    private var numero = 0

    override func setUp() {
        continueAfterFailure = true
        app = XCUIApplication()
    }

    /// Che cosa c'era sullo schermo quando una prova non passa.
    override func tearDown() {
        if let e = testRun, e.failureCount + e.unexpectedExceptionCount > 0 { foto("NON-PASSATA") }
    }

    // MARK: Attrezzi

    /// Scura, come la tiene chi la usa. Il chiaro si guarda in una prova sola.
    func apri(_ scenario: String, resta: Bool = false, saluteVera: Bool = false, chiara: Bool = false) {
        app.launchArguments = ["-prova", scenario, chiara ? "-chiara" : "-scura", "-AppleLanguages", "(it)", "-AppleLocale", "it_IT"] + (resta ? ["-resta"] : []) + (saluteVera ? [] : ["-salutefinta"])
        app.launchEnvironment["TZ"] = ProcessInfo.processInfo.environment["ORA"] ?? "Europe/Rome"
        app.launch()
        guard !resta else { return }
        let collega = app.buttons["Collega Salute"]
        XCTAssertTrue(collega.waitForExistence(timeout: 20), "la prima pagina non si vede")
        collega.tap()
        guard saluteVera else {
            // Senza dati ogni altra pagina mostrerebbe solo questa: si smette subito e si dice perché.
            continueAfterFailure = false
            XCTAssertTrue(collega.waitForNonExistence(timeout: 90), "resta ferma sulla prima pagina: \(testi.joined(separator: " | "))")
            continueAfterFailure = true
            return
        }
        // Il foglio di Salute c'è solo la prima volta, e parla la lingua del simulatore.
        for nome in ["Turn On All", "Attiva tutte", "Attiva tutto"] {
            let b = app.descendants(matching: .any)[nome].firstMatch
            if b.waitForExistence(timeout: nome == "Turn On All" ? 12 : 1) {
                b.tap()
                for si in ["Allow", "Consenti", "Fine", "Done"] where app.buttons[si].firstMatch.exists { app.buttons[si].firstMatch.tap(); break }
                break
            }
        }
    }

    /// Tutto l'albero in una volta: chiedere un elemento per volta costa secondi.
    var testi: [String] {
        func raccogli(_ e: any XCUIElementSnapshot) -> [String] {
            [e.label, e.value as? String ?? ""].filter { !$0.isEmpty } + e.children.flatMap(raccogli)
        }
        return (try? app.snapshot()).map(raccogli) ?? []
    }

    /// La foto, e quello che non deve mai comparire: valori vuoti stampati, conti impossibili.
    func guarda(_ nome: String, scorri: Int = 0, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertEqual(app.state, .runningForeground, "\(nome): l'app è caduta", file: file, line: line)
        for i in 0...scorri {
            if i > 0 {
                app.swipeUp(velocity: 900)
                Thread.sleep(forTimeInterval: 0.5)
            }
            foto("\(nome)\(scorri > 0 ? "-\(i + 1)" : "")")
        }
        let tutti = testi
        XCTAssertGreaterThan(tutti.count, 3, "\(nome): pagina vuota", file: file, line: line)
        for t in tutti {
            for brutto in ["Optional(", "nil", "nan", "NaN", "undefined", "[object", "null", "infinity"] where t.range(of: "(^|[^a-zà-ù])\(NSRegularExpression.escapedPattern(for: brutto))($|[^a-zà-ù])", options: .regularExpression) != nil {
                XCTFail("\(nome): si legge \(t)", file: file, line: line)
            }
        }
    }

    func foto(_ nome: String) {
        numero += 1
        guard let cartella = ProcessInfo.processInfo.environment["FOTO"] else { return }
        let f = String(format: "%@/%@-%02d-%@.png", cartella, name.split(separator: " ").last.map { $0.dropLast().description } ?? "p", numero, nome)
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: f))
    }

    func vai(_ pagina: String, attesa: Double = 1.6) {
        // Come il tocco su un avviso: `app.open` invece chiude Perf e la riapre da capo.
        XCUIDevice.shared.system.open(URL(string: "perf://\(pagina)")!)
        Thread.sleep(forTimeInterval: 0.6)
        let sistema = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        for n in ["Open", "Apri"] where sistema.alerts.buttons[n].firstMatch.exists { sistema.alerts.buttons[n].firstMatch.tap(); break }
        Thread.sleep(forTimeInterval: attesa)
        if app.buttons["Collega Salute"].exists { XCTFail("\(pagina): Perf è ripartita da capo") }
    }

    /// Che cosa c'è sullo schermo, da leggere quando una foto non basta.
    func scrivi(_ nome: String, _ testo: String) {
        guard let cartella = ProcessInfo.processInfo.environment["FOTO"] else { return }
        try? testo.write(toFile: "\(cartella)/\(nome).txt", atomically: true, encoding: .utf8)
    }

    func chiudiFogli() {
        for n in ["Chiudi", "Annulla", "Fatto", "Fine", "Chiudi foglio"] {
            let b = app.buttons[n].firstMatch
            if b.exists, b.isHittable { b.tap(); Thread.sleep(forTimeInterval: 0.6); return }
        }
        app.swipeDown(velocity: 1800)
        Thread.sleep(forTimeInterval: 0.6)
    }

    func c(_ testo: String, _ secondi: Double = 15) -> Bool {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS[c] %@", testo)).firstMatch.waitForExistence(timeout: secondi)
    }
}

/// Ogni pagina, piena e vuota.
final class ProveGiro: Prove {
    func testTutteLePagine() {
        apri("pieno")
        XCTAssertTrue(c("Recupero", 60))
        XCTAssertTrue(c("Consiglio di", 25), "le parole di Claude non arrivano")
        guarda("oggi", scorri: 4)
        for p in ["recupero", "sonno", "sforzo", "energia", "stress", "hrv", "riposo", "passi", "peso", "respiro"] {
            vai(p)
            guarda(p, scorri: p == "sonno" || p == "sforzo" || p == "stress" ? 3 : 1)
        }
        for p in ["fitness", "carico", "mobilita", "piano", "settimana"] {
            vai(p, attesa: 2)
            guarda(p, scorri: 2)
        }
        vai("pasti", attesa: 2.5)
        guarda("pasti", scorri: 2)
        vai("biologia")
        guarda("biologia", scorri: 2)
        for p in ["diario", "registra", "chiedi"] {
            vai(p)
            guarda(p, scorri: p == "diario" ? 1 : 0)
        }
        vai("oggi")
    }

    func testNessunDato() {
        apri("vuoto", chiara: true)
        XCTAssertTrue(c("Salute non mi dà dati", 60))
        guarda("vuoto")
        for p in ["recupero", "sonno", "sforzo", "energia", "stress", "hrv", "carico", "fitness", "biologia", "pasti"] {
            vai(p)
            guarda("vuoto-\(p)")
        }
    }
}

/// Le pagine a cui si arriva solo toccando: nessun avviso le apre.
final class ProveDentro: Prove {
    /// Da una pagina con un indirizzo si tocca una riga, scorrendo finché non si trova.
    private func entra(_ pagina: String, _ riga: String, scorri: Int = 1) {
        vai(pagina)
        let b = app.buttons.matching(NSPredicate(format: "label BEGINSWITH[c] %@ OR label BEGINSWITH[c] %@", riga, "Claude: \(riga)")).firstMatch
        // Si torna su: una pagina tiene il punto dove la si era lasciata.
        for _ in 0..<2 { app.swipeDown(velocity: 2500); Thread.sleep(forTimeInterval: 0.3) }
        for _ in 0..<9 {
            if b.exists, b.isHittable, b.frame.minY > 110, b.frame.maxY < app.frame.maxY - 150 { break }
            if b.exists, b.frame.minY <= 110 { app.swipeDown(velocity: 700) } else { app.swipeUp(velocity: 700) }
            Thread.sleep(forTimeInterval: 0.4)
        }
        guard b.exists, b.isHittable else { return XCTFail("\(pagina): non trovo \(riga)") }
        b.tap()
        Thread.sleep(forTimeInterval: 1.6)
        guarda("\(pagina)-\(riga.lowercased().replacingOccurrences(of: " ", with: "-"))", scorri: scorri)
    }

    func testDentroFitness() {
        apri("pieno")
        XCTAssertTrue(c("Recupero", 60))
        vai("fitness", attesa: 5)
        for r in ["Palestra", "Corsa", "Cardio e zone", "Muscoli", "Attività fatte", "Fitness, in breve"] { entra("fitness", r) }
        entra("carico", "Come si legge", scorri: 0)
    }

    func testDentroPastiEOggi() {
        apri("pieno")
        XCTAssertTrue(c("Recupero", 60))
        vai("pasti", attesa: 5)
        for r in ["La settimana", "Peso", "I tuoi cibi", "Obiettivi", "Che cosa mangio", "Ho mangiato altro"] { entra("pasti", r) }
        for r in ["Tutte le categorie", "Modifica Oggi", "Profilo e impostazioni"] { entra("oggi", r, scorri: r.hasPrefix("Tutte") ? 2 : 1) }
        entra("biologia", "Biologia, in breve", scorri: 0)
        entra("sonno", "Durata del sonno", scorri: 0)
    }
}

/// Quello che si fa davvero: allenarsi, chiedere, segnare.
final class ProveUso: Prove {
    func testAllenamentiEPiano() {
        apri("pieno")
        XCTAssertTrue(c("Recupero", 60))
        vai("fitness", attesa: 4)
        let esempio = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'esempio'")).firstMatch
        if esempio.waitForExistence(timeout: 8) { esempio.tap(); Thread.sleep(forTimeInterval: 2) }
        guarda("fitness-con-piano", scorri: 3)
        vai("piano", attesa: 2)
        guarda("piano-pieno", scorri: 1)
        vai("fitness", attesa: 2)
        let ricalibra = app.buttons["Ricalibra"].firstMatch
        if ricalibra.waitForExistence(timeout: 4) {
            ricalibra.tap()
            Thread.sleep(forTimeInterval: 1.5)
            guarda("ricalibra")
            chiudiFogli()
        }
        vai("seduta", attesa: 4)
        guarda("seduta")
        chiudiFogli()
        vai("settimana", attesa: 2)
        guarda("settimana-piena", scorri: 2)
        // Un allenamento preso dall'elenco.
        vai("sforzo")
        let corsa = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'corsa'")).firstMatch
        if corsa.waitForExistence(timeout: 5) { corsa.tap(); Thread.sleep(forTimeInterval: 2); guarda("allenamento", scorri: 3) }
    }

    func testChat() {
        apri("pieno")
        XCTAssertTrue(c("Recupero", 60))
        vai("chiedi")
        let campo = app.textFields.firstMatch.exists ? app.textFields.firstMatch : app.textViews.firstMatch
        XCTAssertTrue(campo.waitForExistence(timeout: 8), "non trovo dove scrivere")
        campo.tap()
        campo.typeText("Che faccio oggi?")
        let manda = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'manda' OR label CONTAINS[c] 'invia'")).firstMatch
        XCTAssertTrue(manda.waitForExistence(timeout: 5))
        manda.tap()
        XCTAssertTrue(c("Risposta di prova", 25), "la risposta non arriva")
        XCTAssertTrue(c("Accorciala", 5), "i bottoni di risposta non ci sono")
        XCTAssertFalse(testi.contains { $0.contains("**") }, "si leggono gli asterischi")
        guarda("chat")
    }

    func testRegistraEDiario() {
        apri("pieno")
        XCTAssertTrue(c("Recupero", 60))
        vai("registra")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Espresso'")).firstMatch.tap()
        XCTAssertTrue(c("Espresso segnato", 5))
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Peso'")).firstMatch.tap()
        let salva = app.buttons["Salva il peso"].firstMatch
        XCTAssertTrue(salva.waitForExistence(timeout: 5))
        salva.tap()
        XCTAssertTrue(c("Peso salvato", 8), "Salute non ha preso il peso")
        guarda("registrato")
        vai("diario")
        app.buttons["Sì"].firstMatch.tap()
        guarda("diario-segnato")
        let effetti = app.buttons["Effetti"].firstMatch
        if effetti.exists {
            effetti.tap()
            Thread.sleep(forTimeInterval: 0.6)
            guarda("diario-effetti", scorri: 1)
            app.swipeDown(velocity: 2500)
            let uno = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Alcol'")).firstMatch
            XCTAssertTrue(uno.waitForExistence(timeout: 5), "gli effetti non ci sono")
            uno.tap()
            Thread.sleep(forTimeInterval: 1.2)
            guarda("diario-effetto", scorri: 1)
        }
    }
}

/// I giorni storti, e i dati che arrivano da soli.
final class ProveCasi: Prove {
    func testSenzaNotte() {
        apri("senzanotte")
        XCTAssertTrue(c("Sforzo", 60))
        XCTAssertFalse(c("Oggi puoi spingere", 1), "senza la notte non si può dire")
        guarda("senzanotte", scorri: 2)
        vai("recupero")
        guarda("senzanotte-recupero")
        vai("sonno")
        XCTAssertTrue(c("Non vedo la notte", 4) || c("Manca la notte", 1) || c("notte", 1))
        guarda("senzanotte-sonno", scorri: 1)
        vai("energia")
        guarda("senzanotte-energia")
    }

    func testOrologioFermo() {
        apri("fermo")
        XCTAssertTrue(c("è fermo dal", 60), "Perf non si accorge che l'orologio non manda più niente")
        guarda("fermo", scorri: 1)
        app.swipeDown(velocity: 2500)
        let aiuto = app.buttons["Non basta?"].firstMatch
        if aiuto.waitForExistence(timeout: 4) { aiuto.tap(); Thread.sleep(forTimeInterval: 1.5); guarda("fonti", scorri: 2) }
    }

    func testFitbit() {
        apri("fitbit")
        XCTAssertTrue(c("Recupero", 60))
        XCTAssertFalse(c("Manca la notte", 2), "la notte del Fitbit non è arrivata")
        guarda("fitbit", scorri: 1)
        vai("hrv")
        XCTAssertFalse(testi.contains { $0.contains("999") }, "conta anche quello che Google ha letto da Salute")
        guarda("fitbit-hrv")
        vai("sonno")
        XCTAssertFalse(c("Non vedo la notte", 2))
        guarda("fitbit-sonno", scorri: 1)
    }

    func testDatoNuovoDaSolo() {
        apri("unora")
        XCTAssertTrue(c("Recupero", 60))
        vai("sforzo")
        XCTAssertFalse(c("Tennis", 1))
        XCTAssertTrue(c("Tennis", 150), "l'allenamento arrivato in Salute non si vede da solo")
        guarda("dato-nuovo", scorri: 1)
    }

    func testRiapertura() {
        apri("pieno")
        XCTAssertTrue(c("Recupero", 60))
        Thread.sleep(forTimeInterval: 6)
        app.terminate()
        apri("pieno", resta: true)
        XCTAssertTrue(c("Recupero", 6), "alla riapertura si aspetta")
        guarda("riaperta")
        XCUIDevice.shared.press(.home)
        Thread.sleep(forTimeInterval: 2)
        app.activate()
        XCTAssertTrue(c("Recupero", 6))
    }
}

/// La Salute vera del simulatore: permessi, scrittura e lettura. Se il simulatore non apre il foglio non è un difetto di Perf,
/// quindi qui si guarda e si racconta senza bocciare.
final class ProveSalute: Prove {
    func testSaluteVera() {
        apri("pieno", saluteVera: true)
        for i in 1...8 {
            if !app.buttons["Collega Salute"].exists { break }
            foto("salutevera-attesa")
            scrivi("salutevera-\(i)", app.debugDescription)
            Thread.sleep(forTimeInterval: 12)
        }
        let passata = !app.buttons["Collega Salute"].exists
        scrivi("salutevera-esito", passata ? "passata" : "ferma al permesso")
        if passata { XCTAssertTrue(c("Recupero", 60), "Salute ha risposto ma i numeri non ci sono"); guarda("salutevera", scorri: 1) }
    }
}
