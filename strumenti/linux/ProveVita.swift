import Foundation
import HealthScoring
import LifeModuli
import Testing
import UIKit
import UserNotifications
import WidgetKit
@testable import Perf

/// Tutto quello che sta attorno ai conti: Life, la chat, i lavori, i consigli del momento, gli avvisi e il widget.
/// Life e Claude sono finti, il codice è quello dell'app.
@Suite("La vita dell'app", .serialized)
@MainActor
struct ProveVita {
    let oggi = Formati.iso(Date()), ora = Calendar.current.component(.hour, from: Date())

    init() async throws {
        Prova.sessione = Prova.buona
        let adesso = Date()
        let b = Finti.base(adesso: adesso, senzaUltimaNotte: ora < 7)
        let (g, r) = try #require(await Motore.calcola(b, giorno: Finti.c.startOfDay(for: adesso), adesso: adesso))
        let m = Motore.s
        (m.giornate, m.grezza, m.pieno, m.letturaBase, m.stato) = ([Finti.c.startOfDay(for: adesso): g], nil, nil, nil, .pronto)
        Motore.s.storico = Motore.storico(b, r, oggi: g)
        Motore.s.storico.lungo = b.lungo(adesso: adesso)
        Motore.s.orologio = .init(app: "Google Health", ultimo: adesso.addingTimeInterval(-900))
        Moduli.s.piano = [oggi: [FintaLife.seduta("s1", oggi)]]
        Moduli.s.pasti = FintaLife.pasti(oggi, proteine: 140)
        Moduli.s.muti = false
    }

    /// Un testo che si può leggere: niente pezzi vuoti, doppi punti o parole del codice.
    func leggibile(_ t: String, _ dove: String) {
        #expect(!t.isEmpty, "\(dove): vuoto")
        for x in ["Optional", "..", "  ", " .", " ,", ",."] { #expect(!t.contains(x), "\(dove): \(t)") }
        for x in t.lowercased().split(whereSeparator: { !$0.isLetter }) { #expect(!["nil", "nan", "null", "inf"].contains(String(x)), "\(dove): \(t)") }
    }

    @Test("Da Life arrivano impegni, sedute e cose da fare, ognuno nel suo giorno")
    func life() async throws {
        let utente = Prova.buona.userId
        func seduta(_ id: String, _ d: [String: J]) -> J { .obj(["id": .str(id), "user_id": .str(utente), "modulo": "allenamenti", "tipo": "seduteV2", "dati": .obj(d)]) }
        try await Rete.s.upsert("atlas_record", [
            seduta("s1", ["data": .str(oggi), "ora": "18:00", "titolo": "Soglia", "minuti": 50, "stato": "previsto"]),
            seduta("s2", ["data": .str(oggi), "titolo": "Saltata", "stato": "saltato"]),
            seduta("s3", ["data": "boh", "titolo": "Rotta"]),
        ])
        await LifeDati.s.aggiorna(subito: true)
        #expect(LifeDati.s.errore == nil)
        let v = LifeDati.s.del(Date())
        #expect(v.map(\.titolo) == ["Lezione", "Soglia", "Comprare il pane"], "\(v.map(\.titolo))")
        #expect(v.map { Formati.ora($0.inizio) } == ["09:00", "18:00", "21:00"])
        #expect(LifeDati.s.seduta(Date())?.fine?.timeIntervalSince(v[1].inizio) == 3000)
        #expect(LifeDati.s.del(Date().addingTimeInterval(86_400)).map(\.titolo) == ["Lezione", "Cena con amici"])
    }

    @Test("Una domanda in chat ha la sua risposta, con i bottoni, e i numeri partono prima")
    func chat() async throws {
        let c = Coach.s
        c.ricomincia()
        c.chiedi("  ")
        #expect(c.scambi.isEmpty)
        c.chiedi("Che cosa faccio oggi?")
        c.chiedi("Una seconda mentre scrive")
        #expect(c.scambi.count == 1 && c.scrive)
        for _ in 0..<60 where c.scrive { try await Task.sleep(for: .seconds(0.25)) }
        let x = try #require(c.scambi.last)
        #expect(x.fatto && !x.errore && x.risposta.contains("Risposta di prova") && x.scelte == ["Va bene", "Accorciala"], "\(x)")
        #expect(c.collegato && !c.maiVisto && c.ricordi.map(\.testo) == ["Ha un test a gennaio"])
        let r = try await Rete.s.righe("riepiloghi", "select=dati&modulo=eq.perf", da: 0, a: 0)
        #expect(r.first?.dati.oggi.data.t == oggi)
    }

    @Test("Quello che Claude ha scritto si legge tutto, e la seconda volta non si rilegge")
    func letture() async throws {
        let l = Letture.s, g = Finti.c.startOfDay(for: Date())
        await l.leggi()
        let p = try #require(l.pagina(.oggi, g))
        #expect(p.parti.count == 2 && p.punti.count == 2 && p.fare == "Fai la seduta prevista.")
        #expect(l.misura(.hrv, g) == "Nella tua fascia." && l.settimana?.scoperte.count == 1 && l.memoria == "Preferisce correre la mattina.")
        for m in ParteGiorno.allCases { #expect(l.momento(m, g)?.diClaude == true) }
        #expect(l.frasi(g)?.sera == "Domani si corre." && !l.analizza && !l.attesa)
        let vecchio = Letture.Lettura(titolo: "", breve: "a", analisi: "Prima frase. Seconda frase. Terza frase.", fare: "", punti: [])
        #expect(vecchio.parti.count == 2)
        l.uscito()
        #expect(l.pagina(.oggi, g) == nil && l.memoria.isEmpty)
        await l.leggi()
        #expect(l.pagina(.oggi, g) != nil)
    }

    @Test("I lavori chiesti da un tasto tornano nella forma giusta")
    func lavori() async throws {
        let l = Lavori.s
        guard case .stima(let cibi, let nota) = await l.chiedi(.stima, ["testo": "riso e pollo"]) else { Issue.record("stima"); return }
        #expect(cibi.map(\.nome) == ["Riso e pollo", "Mela"] && cibi[0].macro.p == 42 && nota == "A occhio.")
        guard case .idee(let idee) = await l.chiedi(.idee, [:]) else { Issue.record("idee"); return }
        #expect(idee.first?.macro.kcal == 540)
        guard case .menu(let testo, _) = await l.chiedi(.menu, [:]) else { Issue.record("menu"); return }
        #expect(J.parse(testo).giorni.list.count == 1)
        guard case .seduta(let id, let s) = await l.chiedi(.seduta, ["testo": "facile"]) else { Issue.record("seduta"); return }
        #expect(s.passi.map(\.quanto) == ["10 min", "forte, piano", "3 km"] || s.passi.map(\.quanto) == ["10 min", "forte, piano", "3,0 km"], "\(s.passi)")
        #expect(s.corta == "Venti minuti, 20 min" && s.minuti == 40)
        #expect(await l.metti(id) == nil)
    }

    @Test("Senza Claude ogni momento ha un consiglio leggibile, in ogni situazione")
    func momenti() async throws {
        let piena = try #require(Motore.s.oggi)
        var senza = piena
        (senza.recupero, senza.sonno, senza.notte, senza.ritmo) = (nil, nil, nil, nil)
        let sedute: [[PonteLife.Seduta]] = [[], [FintaLife.seduta("a", oggi)], [FintaLife.seduta("b", oggi, ora: nil, corsa: false, palestra: true, corta: false)], [FintaLife.seduta("c", oggi, stato: .fatta)], [FintaLife.seduta("d", oggi, stato: .saltata)]]
        let pasti = [nil, FintaLife.pasti(oggi, proteine: 140), FintaLife.pasti(oggi, proteine: 90), FintaLife.pasti(oggi, proteine: 90, vuota: "cena"), FintaLife.pasti(oggi, proteine: 170, vuota: "pranzo")]
        let porte: Set = ["sonno", "recupero", "seduta", "energia", "pasti", "carico"]
        for s in sedute {
            for p in pasti {
                for muti in [false, true] {
                    Moduli.s.piano = [oggi: muti ? [] : s]
                    Moduli.s.pasti = muti ? nil : p
                    Moduli.s.muti = muti
                    for g in [piena, senza] {
                        for parte in ParteGiorno.allCases {
                            let m = Momenti.riserva(parte, g), dove = "\(parte) \(s.first?.id ?? "niente")"
                            leggibile(m.titolo, dove)
                            leggibile(m.testo, dove)
                            #expect(porte.contains(m.porta), "\(dove): \(m.porta)")
                            #expect(m.titolo.count < 40 && m.testo.count < 170, "\(dove): lungo, \(m.testo)")
                        }
                    }
                }
            }
        }
    }

    @Test("Una corsa ancora aperta ricorda Garmin Connect solo a chi il Garmin lo usa")
    func ancoraAperta() async throws {
        let corsa = FintaLife.seduta("a", oggi), pesi = FintaLife.seduta("b", oggi, corsa: false, palestra: true)
        #expect(Momenti.forseFatta(corsa).contains("Garmin") && Momenti.forseFatta(pesi).isEmpty)
        Motore.s.storico.allenamenti = Motore.s.storico.allenamenti.map { var a = $0; a.fonte = "Google Health"; return a }
        #expect(Momenti.forseFatta(corsa).isEmpty)
    }

    @Test("Il consiglio di Claude lascia il posto quando la seduta è fatta")
    func superato() async throws {
        await Letture.s.leggi()
        var g = try #require(Motore.s.oggi)
        g.allenamenti = []
        #expect(Momenti.momento(.sera, g).diClaude)
        Moduli.s.piano = [oggi: [FintaLife.seduta("s1", oggi, stato: .fatta)]]
        #expect(Momenti.momento(.sera, g).diClaude, "parla di pasti: vale ancora")
    }

    @Test("Gli avvisi veri: pochi, all'ora giusta, mai doppi, e niente resti della vecchia app")
    func avvisi() async throws {
        let d = UserDefaults.standard, centro = UNUserNotificationCenter.current()
        for k in ["letta", "recupero", "fatto", "notte"] { d.removeObject(forKey: "perf.avviso.\(k)") }
        for t in Avvisi.Tipo.allCases { d.removeObject(forKey: "perf.avvisi.\(t.rawValue)") }
        (centro.attesa, centro.arrivati) = ([], [])
        try await centro.add(.init(identifier: "soma.morning", content: .init(), trigger: .init(timeInterval: 500, repeats: true)))
        try await centro.add(.init(identifier: "life.recupero.1", content: .init(), trigger: .init(timeInterval: 60, repeats: false)))
        await LifeDati.s.aggiorna(subito: true)
        let domani = Formati.iso(Date().addingTimeInterval(86_400))
        Moduli.s.piano = [oggi: [FintaLife.seduta("s1", oggi)], domani: [FintaLife.seduta("s9", domani, titolo: "Lento")]]
        #expect(await Avvisi.accendi(true))
        func coda() -> [(id: String, quando: Date, titolo: String, testo: String)] {
            centro.attesa.filter { $0.identifier.hasPrefix("perf.") }.map { ($0.identifier, Date().addingTimeInterval($0.trigger?.timeInterval ?? 0), $0.content.title, $0.content.body) }.sorted { $0.quando < $1.quando }
        }
        let prima = coda()
        #expect(!centro.attesa.contains { $0.identifier == "soma.morning" } && centro.attesa.contains { $0.identifier == "life.recupero.1" })
        #expect((2...9).contains(prima.count), "\(prima.map(\.id))")
        for v in prima {
            leggibile(v.titolo, v.id)
            leggibile(v.testo, v.id)
            let h = Finti.c.component(.hour, from: v.quando)
            #expect(v.id.contains(".sera.") ? h >= 20 || h < 3 : (6...21).contains(h), "\(v.id) alle \(Formati.ora(v.quando))")
            #expect(!LifeDati.s.promemoria.contains { abs($0.timeIntervalSince(v.quando)) < 540 })
        }
        for giorno in [oggi, domani] {
            let suoi = prima.filter { Formati.iso($0.quando) == giorno }
            #expect(suoi.count <= 5, "\(giorno): \(suoi.map(\.id))")
        }
        for (a, b) in zip(prima, prima.dropFirst()) where !b.id.contains(".sera.") { #expect(b.quando.timeIntervalSince(a.quando) >= 7190, "\(a.id) e \(b.id)") }
        await Avvisi.aggiorna()
        #expect(coda().map(\.id) == prima.map(\.id), "rifarli non li raddoppia")
        // Life non ha ancora risposto: le sedute già in coda non spariscono.
        let sedute = prima.map(\.id).filter { $0.contains(".seduta.") || $0.contains(".aperta.") }
        (Moduli.s.muti, Moduli.s.piano) = (true, [:])
        await Avvisi.aggiorna()
        #expect(sedute.allSatisfy { id in coda().contains { $0.id == id } })
        #expect(await Avvisi.accendi(false))
        #expect(coda().isEmpty)
        print("ALLE \(ora):", prima.map { "\(Formati.ora($0.quando)) \($0.titolo): \($0.testo)" }.joined(separator: " | "))
    }

    @Test("Il widget riceve tutto e si ridisegna solo se cambia qualcosa")
    func widget() async throws {
        await LifeDati.s.aggiorna(subito: true)
        Riquadro.aggiorna()
        let f = try #require(FotoWidget.leggi()), volte = WidgetCenter.shared.volte
        #expect(Set((f.misure ?? [:]).keys) == ["recupero", "sonno", "sforzo", "stress", "carico", "riposo", "hrv", "passi", "seduta", "letto"])
        for (k, m) in f.misure ?? [:] { leggibile(m.valore, k); if !m.nota.isEmpty { leggibile(m.nota, k) } }
        #expect(f.momenti?.count == 5)
        for h in 0..<24 { #expect(f.adesso(Finti.c.startOfDay(for: Date()).addingTimeInterval(Double(h) * 3600)) != nil) }
        Riquadro.aggiorna()
        #expect(WidgetCenter.shared.volte == volte)
        Motore.s.giornate[Finti.c.startOfDay(for: Date())]?.sforzo = 99
        Riquadro.aggiorna()
        #expect(WidgetCenter.shared.volte == volte + 1)
    }

    @Test("La rete: riprova se il server è in affanno, rinnova l'accesso una volta sola, e dice quando va rifatto")
    func rete() async throws {
        let r = try await Rete.s.righe("guasto\(ora)x\(Int.random(in: 0...9999))", "select=volte", da: 0, a: 0)
        #expect(r.first?.volte.d == 3)
        Prova.sessione.scade = 0
        let nuova = Rete()
        let prima = try await stato("rinnovi")
        async let a = nuova.token(), b = nuova.token(), c = nuova.token()
        let tre = try await [a, b, c]
        #expect(tre == ["nuovo", "nuovo", "nuovo"])
        #expect(try await stato("rinnovi") == prima + 1)
        Prova.sessione.refresh = "scaduto"
        let persa = Rete()
        await #expect(throws: (any Error).self) { try await persa.token() }
        #expect(persa.daRifare && persa.connesso)
    }

    func stato(_ k: String) async throws -> Double { J.parse(try await Rete.s.chiedi("\(Config.supabaseUrl)/rest/v1/stato", metodo: "GET").0)[k].d }

    @Test("Il diario: segnare, copiare ieri, effetti sul giorno dopo, e la copia su Life che torna")
    func diario() async throws {
        let d = Diario.s, ieri = Date().addingTimeInterval(-86_400)
        d.segna("alcol", 2, ieri)
        d.segna(Diario.hrv, 61, ieri)
        d.copiaIeri(Date())
        #expect(d.valore("alcol", Date()) == 2 && d.valore(Diario.hrv, Date()) == nil && d.segnate(ieri) == 1)
        d.aggiungi("alcol", -5)
        #expect(d.valore("alcol", Date()) == 0)
        let s = Motore.s.storico
        for (i, g) in s.giorni.suffix(40).enumerated() { d.segna("lettura", i % 2 == 0 ? 1 : 0, g) }
        let e = try #require(d.effetti(s).first { $0.id == "lettura" })
        #expect(e.pronto && e.si >= 15 && e.no >= 15 && (e.recupero?.valore.isFinite ?? false) && (e.recupero?.margine ?? -1) >= 0)
        #expect((e.recupero?.mediaSi.isFinite ?? false) && (e.recupero?.mediaNo.isFinite ?? false))
        await Invio.s.manda(subito: true)
        if case .errore(let x) = Invio.s.stato { Issue.record("\(x)") }
        let p = try await Rete.s.righe("riepiloghi", "select=dati&modulo=eq.perf", da: 0, a: 0)
        let effJSON = try #require(p.first).dati.effetti_sul_giorno_dopo.testoJSON
        #expect(effJSON.contains("recupero_margine") && effJSON.contains("recupero_chiaro") && effJSON.contains("chiaro"))
        let r = try await Rete.s.righe("riepiloghi", "select=dati&modulo=eq.perf_diario", da: 0, a: 0)
        let copia = try JSONDecoder().decode(Diario.Dati.self, from: try #require(r.first).dati.copia.codificato)
        #expect(copia.giorni.count == d.dati.giorni.count && copia.voci == d.voci)
    }

    @Test("Ogni andamento: un valore al giorno, la norma dove c'è, e parole leggibili")
    func andamenti() async throws {
        for (gruppo, l) in Tendenza.gruppi {
            for t in l {
                for lunga in [false, true] {
                    let s = t.serie(lunga: lunga)
                    #expect(s.giorni.allSatisfy { ($0.valore ?? 0).isFinite && ($0.basso ?? 0) <= ($0.alto ?? 0) }, "\(t.nome)")
                    if let u = s.ultimo, let v = u.valore {
                        leggibile(t.testo(v), t.nome)
                        if let x = t.stato(u) { leggibile(x.testo, t.nome) }
                    }
                    if let c = s.cambio(30) { leggibile(t.scarto(c), t.nome) }
                    #expect(s.medie(ultimi: 30).count <= 31)
                }
                leggibile(t.spiegazione, "\(gruppo), \(t.nome)")
                #expect(t.sorelle.contains(t))
                // Le fasce coprono tutto senza buchi: ogni giorno finisce in una sola.
                for (a, b) in zip(t.fette, t.fette.dropFirst()) { #expect(a.a == b.da, "\(t.nome)") }
            }
        }
        #expect(Tendenza.durata.serie().ultimo != nil && Tendenza.metrica(.hrv).serie().ultimo != nil && Tendenza.cardio.serie(lunga: true).giorni.count == Motore.s.storico.lungo?.giorni.count)
        // Il grassetto di Claude non lascia asterischi in giro, nemmeno mentre scrive.
        #expect(Formati.scritto("**Va bene.** Corri.\n\n- Uno\n* **Due**") == "**Va bene.** Corri.\n\n• Uno\n• **Due**")
        #expect(Formati.scritto("## Domani\nOggi **ripo") == "**Domani**\nOggi **ripo**")
        #expect(Formati.scritto("Oggi **") == "Oggi ")
        #expect(Formati.scritto("3 * 8 min, -2 kg") == "3 * 8 min, -2 kg")
        // Chi si pesa una volta alla settimana deve comunque sapere dove sta andando.
        let oggi = Calendar.current.startOfDay(for: Date())
        var peso = Serie(giorni: (0..<90).map { i in Serie.Giorno(id: Calendar.current.date(byAdding: .day, value: i - 89, to: oggi) ?? oggi, valore: i % 7 == 0 ? 70 + Double(i) / 30 : nil) })
        #expect(peso.cambio(30) == nil)
        peso.rada = true
        let salito = try #require(peso.cambio(30))
        #expect(abs(salito - 1) < 0.25, "\(salito)")
    }

    @Test("Un numero rotto non fa cadere niente")
    func rotti() {
        #expect(J.num(.nan).int == nil && J.num(1e300).int == nil && J.str("inf").int == nil && J.num(3.9).int == 3 && J.num(-3.9).int == -3)
        #expect(J.obj(["a": .num(.infinity)]).testoJSON == "{\"a\":null}")
    }
}

/// Il motore vero con una Salute finta: quello che succede quando il telefono è in tasca.
extension ProveVita {
    /// Salute con questi giorni dentro. Con `muta` non risponde, come a telefono bloccato.
    func salute(_ b: Base, muta: Bool = false, senzaSonno: Bool = false) {
        Salute.risponde = { giorni, _ in
            guard !muta else { return Lettura(giorni: giorni) }
            var l = Finti.lettura(b, ultimi: min(giorni.count, b.giorni.count))
            if senzaSonno { l.sonno = nil }
            return l
        }
        Salute.chieste = []
        Preferenze.saluteChiesta = true
        UIApplication.shared.applicationState = .background
    }

    @Test("Una sincronizzazione a pezzi, da chiusa: due letture al massimo, e i numeri arrivano a Life e al widget")
    func aPezzi() async throws {
        let m = Motore.s, adesso = Date()
        var b = Finti.base(215, adesso: adesso, senzaUltimaNotte: ora < 7)
        salute(b)
        let (chiesti, resi) = (UIApplication.shared.chiesti, UIApplication.shared.resi), widget = WidgetCenter.shared.volte
        m.avvia()
        let suona = try #require(Salute.ascolta)
        // Come fa Garmin: sette tipi di dato in due secondi, e l'allenamento per ultimo.
        await withTaskGroup(of: Void.self) { g in
            for (i, t) in ["sonno", "battito", "battito a riposo", "passi", "peso", "hrv", "allenamenti"].enumerated() {
                if i == 6 {
                    let corsa = Finti.corsa(adesso, ore: -1, minuti: 30, km: 6, id: "nuova")
                    b.allenamenti.append(corsa)
                    let nuova = b
                    Salute.risponde = { giorni, _ in Finti.lettura(nuova, ultimi: min(giorni.count, nuova.giorni.count)) }
                }
                g.addTask { await suona(t) }
                try? await Task.sleep(for: .seconds(0.3))
            }
        }
        #expect(Salute.chieste.count == 2, "\(Salute.chieste)")
        #expect(Salute.chieste.first == 215 && (Salute.chieste.last ?? 215) < 30, "la seconda è solo il pezzo nuovo")
        let (presi, dati) = (UIApplication.shared.chiesti - chiesti, UIApplication.shared.resi - resi)
        #expect(presi == 7 && dati == 7, "il tempo chiesto a iOS si restituisce sempre")
        #expect(m.storico.allenamenti.contains { $0.id == "nuova" } && !m.ricalcola && m.inCorso == nil && !m.inAttesa)
        if Finti.c.isDate(adesso.addingTimeInterval(-3600), inSameDayAs: adesso) { #expect(m.oggi?.allenamenti.contains { $0.id == "nuova" } == true) }
        #expect(WidgetCenter.shared.volte > widget)
        #expect(Registro.s.voci.first?.daChiusa == true && Registro.s.voci.first?.riuscita == true)
        let r = try await Rete.s.righe("riepiloghi", "select=dati&modulo=eq.perf", da: 0, a: 0)
        #expect(r.first?.dati.allenamenti.list.contains { $0.km.d == 6 && $0.minuti.d == 30 } == true)
    }

    @Test("A telefono bloccato non si perde niente, e appena si sblocca si riparte")
    func bloccato() async throws {
        let m = Motore.s, b = Finti.base(215, adesso: Date(), senzaUltimaNotte: ora < 7)
        salute(b)
        await m.aggiorna(subito: true)
        let prima = try #require(m.oggi)
        salute(b, muta: true)
        await m.aggiorna(subito: true, perche: "sonno")
        #expect(m.oggi == prima && m.stato == .pronto && Registro.s.voci.first?.riuscita == false)
        salute(b, senzaSonno: true)
        await m.aggiorna(subito: true)
        #expect(m.oggi?.notte?.dormite == prima.notte?.dormite && m.oggi?.recupero == prima.recupero)
        salute(b)
        await m.aggiorna(perche: "sonno")
        #expect(m.oggi != nil && m.stato == .pronto)
    }

    @Test("Svegliata da spenta riparte dalla copia e legge solo gli ultimi giorni")
    func daSpenta() async throws {
        let b = Finti.base(215, adesso: Date(), senzaUltimaNotte: ora < 7)
        salute(b)
        await Motore.s.aggiorna(subito: true)
        let prima = try #require(Motore.s.oggi)
        let nuova = Motore()
        #expect(nuova.stato == .pronto && nuova.oggi?.recupero == prima.recupero && nuova.storico.giorni.count == Motore.s.storico.giorni.count)
        salute(b)
        await nuova.aggiorna(perche: "battito")
        #expect(Salute.chieste.count == 1 && (Salute.chieste.first ?? 215) < 30, "\(Salute.chieste)")
        #expect(nuova.oggi?.recupero == prima.recupero && nuova.oggi?.sonno == prima.sonno)
        #expect(nuova.storico.serie(.passi) == Motore.s.storico.serie(.passi))
    }

    @Test("Chi apre Perf senza niente in Salute vede una pagina vuota, non un errore")
    func vuoto() async throws {
        let m = Motore.s
        m.giornate = [:]
        Archivio.scrivi(Int?.none, "base")
        salute(Base(giorni: Salute.giorni(Date()), metriche: [:], sonno: [], allenamenti: []))
        let (accesso, dati) = (Google.s.accesso, Google.s.dati)
        (Google.s.accesso, Google.s.dati) = (nil, .init())
        defer { (Google.s.accesso, Google.s.dati) = (accesso, dati) }
        await m.aggiorna(subito: true)
        #expect(m.stato == .vuoto && m.oggi == nil && !m.ricalcola)
    }
}
