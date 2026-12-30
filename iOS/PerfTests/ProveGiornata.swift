import Foundation
import HealthScoring
import Testing
@testable import Perf

@Suite("La giornata")
struct ProveGiornata {
    func calcola(_ b: Base, _ adesso: Date) async throws -> Giornata {
        try #require(await Motore.calcola(b, giorno: Finti.c.startOfDay(for: adesso), adesso: adesso)).0
    }

    @Test("Con la notte ci sono recupero, sonno ed energia", arguments: [8.0, 12, 18.5, 23.9])
    func piena(ora: Double) async throws {
        let adesso = Finti.giorno("2026-12-10", ora), g = try await calcola(Finti.base(adesso: adesso), adesso)
        for x in [g.recupero, g.sonno, g.energia, g.sforzo] {
            let v = try #require(x)
            #expect((0...100).contains(v))
        }
        let n = try #require(g.notte)
        #expect(abs(n.aLetto - 7.91) < 0.2 && n.dormite <= n.aLetto && n.dormite > 6)
        let efficienza = try #require(n.efficienza)
        #expect((60...100).contains(efficienza))
        #expect(!g.motivo.isEmpty && !g.consiglioSforzo.isEmpty && !g.titolo.isEmpty)
        #expect(Finti.c.isDate(n.fine, inSameDayAs: adesso))
    }

    @Test("Senza la notte niente recupero, sonno ed energia: mai quelli di ieri")
    func senzaNotte() async throws {
        let adesso = Finti.giorno("2026-12-10", 12), g = try await calcola(Finti.base(adesso: adesso, senzaUltimaNotte: true), adesso)
        #expect(g.recupero == nil && g.sonno == nil && g.energia == nil && g.notte == nil && g.stressSonno == nil)
        #expect(g.sforzo != nil)
        #expect(g.obiettivoStimato && g.obiettivoDa != nil)
        #expect(g.livello == .impara && g.titolo == "Recupero non misurato")
        #expect(g.motivo.contains("Manca la notte"))
    }

    @Test("Passata la mezzanotte, prima di dormire, non c'è ancora il recupero di oggi")
    func mezzanotte() async throws {
        let adesso = Finti.giorno("2026-12-10", 0.3), g = try await calcola(Finti.base(adesso: adesso, senzaUltimaNotte: true), adesso)
        #expect(g.recupero == nil && g.notte == nil)
        #expect((g.sforzo ?? 0) < 10, "lo sforzo di ieri non passa a oggi")
        #expect(g.allenamenti.isEmpty)
    }

    @Test("Con due orologi la notte è una sola")
    func dueOrologi() async throws {
        let adesso = Finti.giorno("2026-12-10", 12)
        var b = Finti.base(adesso: adesso)
        let solo = try await calcola(b, adesso)
        for d in b.giorni.suffix(3) { b.sonno += Finti.notte(d, fonte: "com.fitbit.FitbitMobile", da: -0.6, a: 7.1) }
        let due = try await calcola(b, adesso)
        let n = try #require(due.notte), uno = try #require(solo.notte)
        #expect(abs(n.dormite - uno.dormite) < 0.4)
        #expect(n.dormite <= n.aLetto)
    }

    @Test("Chi ha appena cominciato non fa cadere niente", arguments: [0, 1, 2, 5])
    func pochiGiorni(notti: Int) async throws {
        let adesso = Finti.giorno("2026-12-10", 12)
        var b = Finti.base(adesso: adesso)
        let da = b.giorni[b.giorni.count - 1 - notti].addingTimeInterval(12 * 3600)
        b.sonno = b.sonno.filter { $0.start > da }
        b.allenamenti = []
        for m in Metrica.allCases { b.metriche[m] = b.serie(m).enumerated().map { i, v in i >= b.giorni.count - notti ? v : nil } }
        let g = try await calcola(b, adesso)
        #expect(g.inTaratura)
        if notti == 0 { #expect(g.recupero == nil) }
        #expect(!g.motivo.isEmpty && !g.consiglioSforzo.isEmpty)
    }

    @Test("I giorni del cambio dell'ora", arguments: ["2026-03-29", "2026-10-25"])
    func oraLegale(giorno: String) async throws {
        let adesso = Finti.giorno(giorno, 13), b = Finti.base(adesso: adesso), g = try await calcola(b, adesso)
        #expect(b.giorni.allSatisfy { Finti.c.component(.hour, from: $0) == 0 })
        let n = try #require(g.notte)
        #expect(g.recupero != nil && (5...10).contains(n.dormite))
    }

    @Test("Superato l'obiettivo non si legge più che si può spingere")
    func oltre() async throws {
        let adesso = Finti.giorno("2026-12-10", 20)
        var g = try await calcola(Finti.base(adesso: adesso), adesso)
        (g.recupero, g.obiettivoDa, g.obiettivoA, g.sforzo) = (80, 40, 60, 50)
        #expect(g.titolo == "Oggi puoi spingere")
        g.sforzo = 71
        #expect(g.titolo == "Per oggi basta così" && g.consiglioSforzo.contains("superato"))
        g.recupero = 20
        #expect(g.titolo == "Oggi recupera")
    }

    @Test("Un battito a riposo impossibile non entra nei conti")
    func riposoImpossibile() {
        let adesso = Finti.giorno("2026-12-10", 12)
        var b = Finti.base(adesso: adesso, senzaUltimaNotte: true)
        b.metriche[.riposo]?[99] = 61
        b.metriche[.riposo]?[98] = 80
        b.togliRiposiImpossibili(adesso: adesso)
        #expect(b.serie(.riposo)[99] == nil && b.serie(.riposo)[98] == nil && b.serie(.riposo)[97] != nil)
    }

    @Test("Il VO2 max stimato è credibile")
    func vo2() throws {
        var b = Finti.base(adesso: Finti.giorno("2026-12-10", 12))
        b.stimaVO2()
        #expect(b.vo2Stimato)
        let v = try #require(b.serie(.vo2).compactMap { $0 }.last)
        #expect((30...75).contains(v))
    }

    @Test("Il riepilogo per Claude è completo e senza numeri rotti")
    @MainActor func riepilogo() async throws {
        for senza in [false, true] {
            let adesso = Finti.giorno("2026-12-10", 12), g = try await calcola(Finti.base(adesso: adesso, senzaUltimaNotte: senza), adesso)
            var s = Storico()
            s.giorni = [g.giorno]
            let j = Invio.riepilogo(g, s, effetti: [], diario: .init(), eta: nil, esami: [:]), t = j.testoJSON
            #expect(j.oggi.data.t == "2026-12-10")
            #expect(j.oggi.recupero.isNull == senza && j.oggi.notte.isNull == senza)
            for x in ["nan", "inf", "Optional"] { #expect(!t.contains(x)) }
            #expect(t.utf8.count < 60_000)
        }
    }
}

@Suite("Momenti, testi e conti")
@MainActor
struct ProveTesti {
    @Test("Ogni ora ha il suo momento, con un testo", arguments: 0..<24)
    func ore(h: Int) async throws {
        let adesso = Finti.giorno("2026-12-10", Double(h) + 0.5)
        let g = try #require(await Motore.calcola(Finti.base(adesso: adesso, senzaUltimaNotte: h < 7), giorno: Finti.c.startOfDay(for: adesso), adesso: adesso)).0
        let p = ParteGiorno.di(adesso)
        #expect(p == (h < 5 || h >= 22 ? .notte : h < 11 ? .mattina : h < 15 ? .mezzogiorno : h < 19 ? .pomeriggio : .sera))
        let m = Momenti.riserva(p, g)
        #expect(!m.titolo.isEmpty && !m.testo.isEmpty && !m.diClaude)
    }

    @Test("Orari e durate")
    func formati() {
        #expect(Formati.ora(23.99) == "00:00" && Formati.ora(-0.5) == "23:30" && Formati.ora(24.5) == "00:30")
        #expect(Formati.ora(Optional<Double>.none) == "-" && Formati.ora(.nan) == "-")
        #expect(Formati.durata(7.999) == "8 h 00" && Formati.durata(0.5) == "30 min")
        #expect(Formati.numero(.infinity) == "-")
        #expect(Formati.esatto(0.87) == "0,87" && Formati.esatto(88) == "88" && Formati.esatto(13.25) == "13,25")
        for d in ["2026-01-01", "2028-02-29", "2026-12-31"] { #expect(Formati.daISO(d).map(Formati.iso) == d) }
        #expect(Formati.daISO("ieri") == nil)
    }

    @Test("Ogni andamento regge sia vuoto sia pieno")
    func tendenze() {
        for (_, l) in Tendenza.gruppi {
            for t in l {
                let s = t.serie()
                #expect(!t.nome.isEmpty && s.giorni.allSatisfy { $0.valore?.isFinite ?? true }, "\(t.nome)")
                #expect(!t.testo(0).isEmpty && !t.testo(-3.2).isEmpty && !t.scarto(1.1).isEmpty)
            }
        }
    }

    @Test("Il carico: taratura, crescita, scarico")
    func carico() {
        #expect(Carico.quadro([]).stato == .taratura)
        #expect(Carico.quadro(Array(repeating: 0, count: 90)).stato == .taratura)
        let regolare = Carico.quadro((0..<90).map { $0 % 2 == 0 ? 60 : 0 })
        #expect([.mantieni, .produttivo].contains(regolare.stato))
        #expect(Carico.quadro((0..<90).map { $0 < 80 ? ($0 % 2 == 0 ? 40 : 0) : 180 }).stato == .troppo)
        // La parola non contraddice mai i numeri che le stanno accanto.
        for ultimi in stride(from: 0.0, through: 160, by: 4) {
            let q = Carico.quadro((0..<90).map { $0 < 83 ? ($0 % 2 == 0 ? 60 : 0) : ultimi })
            guard let o = q.ottimale else { continue }
            let v = q.faticaOggi.rounded()
            if v > o.upperBound.rounded() { #expect([.affaticato, .troppo].contains(q.stato), "\(v), \(o)") }
            else if v < o.lowerBound.rounded() { #expect([.picco, .calo].contains(q.stato), "\(v), \(o)") }
            else { #expect([.mantieni, .produttivo].contains(q.stato), "\(v), \(o), \(q.stato)") }
        }
        #expect(Carico.trimp(minuti: 40, fc: 40, fcMassima: 200, cardio: true) == 0)
        #expect(Carico.sforzo(0, forma: 0) == 0 && Carico.sforzo(5000, forma: 10) <= 100)
    }

    @Test("Gli effetti del diario distinguono uno scarto chiaro da un caso")
    func effettiDiario() throws {
        // Meno di cinque giorni per parte non produce risultato.
        #expect(Effetto.scarto([80, 81, 82, 83], [60, 61, 62, 63, 64]) == nil)
        // Scarto netto positivo: l'intervallo non tocca lo zero.
        let netto = try #require(Effetto.scarto([80, 82, 79, 81, 78], [60, 62, 59, 61, 58]))
        #expect(netto.chiaro && netto.da > 0 && abs(netto.valore - 20) < 0.01)
        #expect(abs(netto.mediaSi - 80) < 0.01 && abs(netto.mediaNo - 60) < 0.01)
        // Media +9 ma molto dispersa: l'intervallo tocca lo zero.
        let caso = try #require(Effetto.scarto([92, 38, 86, 34, 70], [52, 58, 54, 56, 55]))
        #expect(!caso.chiaro && caso.da <= 0 && caso.a >= 0)
        // Varianza zero: uguale non è chiaro, diverso è chiaro.
        let pari = try #require(Effetto.scarto([70, 70, 70, 70, 70], [70, 70, 70, 70, 70]))
        #expect(!pari.chiaro && pari.margine == 0)
        let fisso = try #require(Effetto.scarto([80, 80, 80, 80, 80], [60, 60, 60, 60, 60]))
        #expect(fisso.chiaro && fisso.margine == 0)
        // Valori critici della t di Student: calano al crescere dei gradi di libertà.
        let t4 = Effetto.t99(4), t10 = Effetto.t99(10), t30 = Effetto.t99(30), t60 = Effetto.t99(60)
        #expect(t4 > t10 && t10 > t30 && t30 > t60)
        #expect(abs(t4 - 4.6041) < 0.001 && abs(t10 - 3.1693) < 0.001 && abs(t30 - 2.7500) < 0.001 && abs(t60 - 2.6603) < 0.01)

        // Ordinamento: un effetto chiaro +8 viene prima di uno incerto +12.
        let d = Diario.s
        let primaChiara = "prova.chiara", primaIncerta = "prova.incerta"
        let vecchieVoci = d.dati.voci.map(\.id)
        var s = Storico()
        let base = Finti.giorni(21, fino: Finti.giorno("2026-12-10", 12))
        s.giorni = base
        var rec = Array<Double?>(repeating: 60, count: 21)
        let son = Array<Double?>(repeating: 70, count: 21)
        // Giorni 0..9 per "prova.chiara" (sì 0..4 -> giorno dopo 68, no 5..9 -> giorno dopo 60).
        for i in 1...5 { rec[i] = 68 }
        for i in 6...10 { rec[i] = 60 }
        // Giorni 10..19 per "prova.incerta" (sì 10..14 -> +12 medio ma rumore alto, no 15..19 -> 60).
        let rumore: [Double] = [100, 40, 96, 44, 80]
        for i in 0..<5 { rec[11 + i] = rumore[i] }
        for i in 0..<5 { rec[16 + i] = 60 }
        s.punteggi[Punteggio.recupero.rawValue] = rec
        s.punteggi[Punteggio.sonno.rawValue] = son
        var hrv = Array<Double?>(repeating: 60, count: 21)
        var riposo = Array<Double?>(repeating: 55, count: 21)
        for i in 1...5 {
            hrv[i] = 72
            riposo[i] = 51
        }
        s.metriche[Metrica.hrv.rawValue] = hrv
        s.metriche[Metrica.riposo.rawValue] = riposo
        s.metriche[Metrica.passi.rawValue] = Array(repeating: nil, count: 21)

        // Crea e pulisce le voci temporanee dopo il controllo.
        d.crea(primaChiara, momento: .sera, simbolo: "snowflake", tipo: .quantita, unita: "min", passo: 1, soglia: 1)
        d.crea(primaIncerta, momento: .sera)
        guard let voceChiara = d.dati.voci.last(where: { $0.nome == primaChiara }),
              let idIncerta = d.dati.voci.last(where: { $0.nome == primaIncerta })?.id else {
            Issue.record("Voci di prova non create")
            return
        }
        let idChiara = voceChiara.id
        #expect(voceChiara.simbolo == "snowflake" && voceChiara.tipo == .quantita && voceChiara.unita == "min")
        defer {
            for i in 0..<20 {
                d.segna(idChiara, nil, base[i])
                d.segna(idIncerta, nil, base[i])
            }
            for id in d.dati.voci.map(\.id) where !vecchieVoci.contains(id) { d.togli(id) }
        }
        for i in 0..<10 { d.segna(idChiara, i < 5 ? 1 : 0, base[i]) }
        for i in 10..<20 { d.segna(idIncerta, i < 15 ? 1 : 0, base[i]) }
        let effetti = d.effetti(s)
        let eC = try #require(effetti.first { $0.id == idChiara })
        let eI = try #require(effetti.first { $0.id == idIncerta })
        #expect(eC.chiaro && !eI.chiaro)
        #expect(eC.hrv?.chiaro == true && abs((eC.hrv?.valore ?? 0) - 12) < 0.01)
        #expect(eC.riposo?.chiaro == true && abs((eC.riposo?.valore ?? 0) + 4) < 0.01)
        #expect(eC.principale != nil && eC.segnali.count == 4)
        let idxC = try #require(effetti.firstIndex { $0.id == idChiara })
        let idxI = try #require(effetti.firstIndex { $0.id == idIncerta })
        #expect(idxC < idxI)

        // Il riepilogo per Claude espone chiaro e margine senza valori rotti.
        let g = Giornata(giorno: base[20], calcolata: base[20], sforzo: 20, recupero: 60, sonno: 70, energia: 70, stress: 30, obiettivoDa: nil, obiettivoA: nil, notti: 20, termini: [], notte: nil, bisognoStanotte: 8, curvaEnergia: [], curvaStress: [], battito: [], zone: [], parametri: [], valori: [:], allenamenti: [], ritmo: nil, stressVeglia: nil, stressSonno: nil)
        let riepilogo = Invio.riepilogo(g, s, effetti: effetti, diario: d.dati, eta: nil, esami: [:])
        let j = riepilogo.effetti_sul_giorno_dopo
        let testi = j.testoJSON
        #expect(testi.contains("\"chiaro\":true") && testi.contains("\"chiaro\":false"))
        #expect(testi.contains("\"recupero_chiaro\"") && testi.contains("\"recupero_margine\""))
        #expect(testi.contains("\"hrv_ms\"") && testi.contains("\"hrv_chiaro\""))
        #expect(testi.contains("\"riposo_bpm\"") && testi.contains("\"riposo_chiaro\""))
        for x in ["nan", "inf", "Optional"] { #expect(!testi.contains(x)) }
    }

    @Test("L'età regge senza dati")
    func eta() { #expect(EtaBiologica.calcola(Storico(), zone: [:]) == nil) }

    @Test("Gli avvisi sono pochi, distanti e nel futuro")
    func avvisi() {
        for t in Avvisi.Tipo.allCases { UserDefaults.standard.removeObject(forKey: "perf.avvisi.\(t.rawValue)") }
        UserDefaults.standard.set(true, forKey: "perf.avvisi")
        defer { UserDefaults.standard.removeObject(forKey: "perf.avvisi") }
        func v(_ t: Avvisi.Tipo, _ minuti: Double) -> Avvisi.Voce { .init(tipo: t, chi: "\(minuti)", quando: Date().addingTimeInterval(minuti * 60), titolo: "t", testo: "t", apri: "perf://oggi") }
        let s = Avvisi.scelti([v(.mattina, -30), v(.seduta, 60), v(.aperta, 100), v(.aperta, 300), v(.sera, 330), v(.settimana, 340)])
        #expect(s.map(\.tipo) == [.seduta, .aperta, .sera])
        #expect(Set(s.map(\.id)).count == s.count && s.allSatisfy { $0.id.hasPrefix("perf.") })
    }

    @Test("Ogni indirizzo perf:// porta alla sua pagina")
    func indirizzi() throws {
        let g = Giro.s
        for (u, s) in [("perf://pasti", Giro.Scheda.pasti), ("perf://biologia", .biologia), ("perf://carico", .fitness), ("perf://piano", .fitness), ("perf://recupero", .oggi), ("perf://hrv", .oggi), ("perf://boh", .oggi), ("perf://allenamento/manca", .fitness)] {
            g.apri(try #require(URL(string: u)))
            #expect(g.scheda == s, "\(u)")
        }
        g.apri(try #require(URL(string: "perf://recupero")))
        #expect(g.percorso.count == 1)
        g.apri(try #require(URL(string: "https://esempio.it")))
        #expect(g.percorso.count == 1)
        g.apri(try #require(URL(string: "perf://chiedi")))
        #expect(g.chiedi && !g.diario)
        g.apri(try #require(URL(string: "perf://effetti")))
        #expect(g.diario && g.paginaDiario == 1)
        g.apri(try #require(URL(string: "perf://diario")))
        #expect(g.diario && g.paginaDiario == 0)
        g.apri(try #require(URL(string: "perf://oggi")))
        #expect(!g.chiedi && g.percorso.isEmpty)
    }
}

@Suite("Life e Claude")
struct ProveRete {
    @Test("Una risposta arrivata tardi vale ancora")
    func tardi() {
        var s = Coach.Scambio(id: "a", domanda: "?", quando: Date())
        let x: J = ["id": "a", "testo": "Eccola", "fatto": true, "scelte": ["Sì", "No"]]
        #expect(Coach.aggiornato(s, x).risposta == "Eccola")
        (s.fatto, s.errore, s.scaduta, s.risposta) = (true, true, true, "Non ha risposto")
        let y = Coach.aggiornato(s, x)
        #expect(y.risposta == "Eccola" && !y.errore && y.scaduta == nil && y.scelte == ["Sì", "No"])
        #expect(Coach.aggiornato(s, ["id": "a", "testo": "a metà"]) == s)
        s.scaduta = nil
        #expect(Coach.aggiornato(s, x) == s, "quella fermata a mano resta ferma")
    }

    @Test("Solo gli errori passeggeri si ritentano")
    func ritenta() {
        for c in [429, 500, 502, 503] { #expect(Rete.passeggero(c)) }
        for c in [200, 400, 401, 404, 409] { #expect(!Rete.passeggero(c)) }
        #expect(Rete.passeggero(URLError.Code.networkConnectionLost) && !Rete.passeggero(URLError.Code.cancelled))
    }

    @Test("Se un pezzo di Life non arriva gli altri si aggiornano")
    func pezzi() {
        func i(_ id: String, _ t: Impegno.Tipo) -> Impegno { Impegno(id: id, tipo: t, titolo: id, inizio: Date(), fine: nil, tuttoIlGiorno: false, fatto: false, dettaglio: nil) }
        let r = LifeDati.uniti([i("e1", .evento), i("s1", .allenamento)], [(.evento, .failure(URLError(.timedOut))), (.compito, .success([i("t2", .compito)])), (.allenamento, .success([]))])
        #expect(r.map(\.id) == ["e1", "t2"])
    }

    @Test("Le ripetizioni del calendario")
    func ripetizioni() {
        func date(_ r: String, _ da: String, _ ora: Double, _ a: String, _ b: String) -> [String] {
            let v = Ripetizione(r).occorrenze(da: Finti.giorno(da, ora), fra: Finti.giorno(a), e: Finti.giorno(b))
            for d in v { #expect(Finti.c.component(.hour, from: d) == Int(ora), "l'ora non cambia con l'ora legale") }
            return v.map(Formati.iso)
        }
        #expect(date("FREQ=WEEKLY;BYDAY=MO,WE", "2026-10-05", 9, "2026-10-19", "2026-11-03") == ["2026-10-19", "2026-10-21", "2026-10-26", "2026-10-28", "2026-11-02"])
        #expect(date("FREQ=WEEKLY;INTERVAL=2", "2026-12-01", 18, "2026-12-01", "2027-01-01") == ["2026-12-01", "2026-12-15", "2026-12-29"])
        #expect(date("FREQ=DAILY;COUNT=3", "2026-12-01", 8, "2026-12-02", "2026-12-31") == ["2026-12-02", "2026-12-03"])
        #expect(date("FREQ=DAILY;UNTIL=20261203T220000Z", "2026-12-01", 8, "2026-12-01", "2026-12-31").count == 3)
        #expect(date("FREQ=MONTHLY", "2026-10-15", 8, "2026-12-01", "2027-01-31") == ["2026-12-15", "2027-01-15"])
        #expect(date("FREQ=YEARLY", "2020-12-26", 8, "2026-12-20", "2026-12-31") == ["2026-12-26"])
    }

    @Test("Un file che non è una traccia si rifiuta senza cadere")
    @MainActor func traccia() throws {
        let f = URL.temporaryDirectory.appending(path: "prova.gpx")
        for t in ["", "ciao", "<gpx></gpx>", "<gpx><trk><trkseg><trkpt lat=\"x\" lon=\"9\"></trkpt></trkseg></trk></gpx>"] {
            try Data(t.utf8).write(to: f)
            #expect(throws: (any Error).self) { try Percorso.importa(f) }
        }
    }
}
