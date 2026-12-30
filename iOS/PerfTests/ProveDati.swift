import Foundation
import HealthScoring
import Testing
@testable import Perf

@Suite("Dati da Salute")
struct ProveDati {
    let adesso = Finti.giorno("2026-12-10", 12)

    @Test("Rileggere solo gli ultimi giorni dà lo stesso risultato che rileggere tutto")
    func pezzoUgualeATutto() {
        let piena = Finti.base(adesso: adesso)
        let unita = Finti.lettura(piena, ultimi: 14).sopra(piena, giorni: piena.giorni)
        for m in Metrica.allCases { #expect(unita.serie(m) == piena.serie(m), "\(m)") }
        #expect(unita.sonno.sorted { $0.start < $1.start } == piena.sonno.sorted { $0.start < $1.start })
        #expect(unita.allenamenti == piena.allenamenti)
    }

    @Test("Il giorno dopo si aggiunge il giorno nuovo e cade il più vecchio")
    func giornoDopo() {
        let ieri = Finti.base(adesso: Finti.giorno("2026-12-09", 23)), oggi = Finti.base(adesso: adesso)
        let u = Finti.lettura(oggi, ultimi: 14).sopra(ieri, giorni: oggi.giorni)
        #expect(u.giorni == oggi.giorni)
        #expect(u.serie(.riposo).count == oggi.giorni.count)
        #expect(u.serie(.riposo).allSatisfy { $0 != nil })
        #expect(!u.sonno.contains { $0.end <= oggi.giorni[0].addingTimeInterval(-Lettura.anticipo) })
        #expect(Set(u.sonno).count == u.sonno.count, "nessuna fase doppia")
        #expect(Set(u.allenamenti.map(\.id)).count == u.allenamenti.count)
    }

    @Test("Se Salute non risponde sul sonno, la notte già letta resta")
    func sonnoSenzaRisposta() {
        let b = Finti.base(adesso: adesso)
        var l = Finti.lettura(b, ultimi: 14)
        l.sonno = nil
        #expect(l.sopra(b, giorni: b.giorni).sonno.count == b.sonno.count)
        l.sonno = []
        #expect(l.sopra(b, giorni: b.giorni).sonno.count < b.sonno.count, "vuoto davvero, invece, cancella")
    }

    @Test("Una misura o gli allenamenti senza risposta tengono i valori di prima")
    func misuraSenzaRisposta() {
        let b = Finti.base(adesso: adesso)
        var l = Finti.lettura(b, ultimi: 14)
        l.metriche[.riposo] = nil
        l.allenamenti = nil
        let u = l.sopra(b, giorni: b.giorni)
        #expect(u.serie(.riposo) == b.serie(.riposo))
        #expect(u.allenamenti == b.allenamenti)
        #expect(!l.completa && !l.fallita)
        #expect(Lettura(giorni: b.giorni).fallita)
    }

    @Test("Un allenamento cancellato in Salute sparisce anche da Perf")
    func allenamentoCancellato() {
        let b = Finti.base(adesso: adesso)
        var l = Finti.lettura(b, ultimi: 14)
        let via = l.allenamenti?.removeLast()
        #expect(!l.sopra(b, giorni: b.giorni).allenamenti.contains { $0.id == via?.id })
    }

    @Test("Quanti giorni rileggere")
    func quantiGiorni() {
        let g = Finti.giorni(215, fino: adesso)
        #expect(Base.daRileggere(ultimo: nil, giorni: g).count == 215)
        #expect(Base.daRileggere(ultimo: g[214], giorni: g).count == 14)
        #expect(Base.daRileggere(ultimo: g[213], giorni: g).count == 14)
        #expect(Base.daRileggere(ultimo: g[194], giorni: g).count == 28)
        #expect(Base.daRileggere(ultimo: g[0].addingTimeInterval(-86_400 * 40), giorni: g).count == 215)
        #expect(Base.daRileggere(ultimo: g[214].addingTimeInterval(86_400 * 3), giorni: g).count == 215, "orologio del telefono tornato indietro")
    }

    @Test("La copia sul disco torna identica")
    func copia() throws {
        let b = Finti.base(adesso: adesso)
        let c = try JSONDecoder().decode(Base.Copia.self, from: JSONEncoder().encode(Base.Copia(b, pieno: adesso, fcMassima: 200)))
        #expect(c.base.sonno == b.sonno)
        #expect(c.base.allenamenti == b.allenamenti)
        #expect(c.base.serie(.peso) == b.serie(.peso))
        #expect(c.pieno == adesso)
    }

    @Test("Due orologi insieme non raddoppiano le calorie")
    func dueOrologi() {
        let g = Finti.giorno("2026-12-10")
        func fila(_ fonte: String, _ passo: Double, _ v: Double, da: Double = 8, a: Double = 12) -> [(ScoringTimedValue, String)] {
            stride(from: da * 3600, to: a * 3600, by: passo).map { (ScoringTimedValue(start: g.addingTimeInterval($0), end: g.addingTimeInterval($0 + passo), value: v), fonte) }
        }
        let garmin = fila("com.garmin.connect.mobile", 900, 10), fitbit = fila("com.fitbit.FitbitMobile", 60, 0.7)
        let uno = Polso.unoSolo(garmin + fitbit)
        let somma: Double = uno.reduce(0) { $0 + $1.value }
        #expect(abs(somma - 168) < 0.01)
        #expect(uno == uno.sorted { $0.start < $1.start })
        #expect(Polso.unoSolo(garmin).count == garmin.count)
        #expect(Polso.unoSolo([]).isEmpty)
        // Tolto il bracciale a metà mattina, l'altro continua.
        let misto = Polso.unoSolo(garmin + fila("com.fitbit.FitbitMobile", 60, 0.7, a: 10))
        #expect(misto.last?.value == 10)
        // Durante la corsa vale chi l'ha registrata; se ha perso mezza corsa, l'altro.
        #expect(Polso.unoSolo(fila("com.garmin.connect.mobile", 60, 150, da: 7, a: 8) + fila("com.fitbit.FitbitMobile", 60, 140, da: 7, a: 8), primo: .garmin).allSatisfy { $0.value == 150 })
        #expect(Polso.unoSolo(fila("com.garmin.connect.mobile", 60, 150, da: 7, a: 7.3) + fila("com.fitbit.FitbitMobile", 60, 140, da: 7, a: 8), primo: .garmin).allSatisfy { $0.value == 140 })
        #expect(Polso("Connect") == .garmin && Polso("Google Health") == .fitbit && Polso("com.apple.health.x") == .altro)
    }

    @Test("Il Garmin messo solo per correre non sposta il battito a riposo")
    func soloPerCorrere() {
        // Dieci giorni insieme, poi il Garmin misura solo la corsa e scrive un riposo troppo alto.
        let garmin: [Double?] = (0..<90).map { $0 < 40 ? 52 : $0 % 2 == 0 ? 75 : nil }
        let fitbit: [Double?] = (0..<90).map { $0 >= 30 && $0 != 70 ? 55 : nil }
        let s = Polso.unaSerie(["com.garmin.connect.mobile": garmin, "com.fitbit.FitbitMobile": fitbit], giorni: 90)
        #expect(s[10] == 55 && s[80] == 55)
    }

    @Test("Una notte vista da due orologi vale una volta, ed è quella del bracciale")
    func unaNotte() {
        var b = Finti.base(adesso: adesso)
        let oggi = b.giorni[b.giorni.count - 1], prima = b.sonno
        b.unaNotteSola()
        #expect(b.sonno.count == prima.count, "con un orologio solo non cambia niente")
        b.sonno += Finti.notte(oggi, fonte: "com.fitbit.FitbitMobile", da: -0.5, a: 7)
        b.unaNotteSola()
        let ultima = b.sonno.filter { $0.end > oggi }
        #expect(!ultima.isEmpty && ultima.allSatisfy { Polso($0.source) == .fitbit })
        #expect(b.sonno.contains { Polso($0.source) == .garmin }, "le notti di prima restano")
        // Bracciale scarico dopo un'ora: vale il Garmin.
        b.sonno = prima + [ScoringSleepSample(stage: "core", start: oggi, end: oggi.addingTimeInterval(3600), source: "com.fitbit.FitbitMobile")]
        b.unaNotteSola()
        #expect(b.sonno.contains { $0.end > oggi && Polso($0.source) == .garmin })
    }

    @Test("Cambiando orologio il battito a riposo non fa un salto")
    func cambioOrologio() {
        let garmin: [Double?] = (0..<40).map { $0 < 34 ? 52 + Double($0 % 3) : nil }
        let fitbit: [Double?] = (0..<40).map { $0 >= 28 ? 56 + Double($0 % 3) : nil }
        let s = Polso.unaSerie(["com.garmin.connect.mobile": garmin, "com.fitbit.FitbitMobile": fitbit], giorni: 40)
        #expect(s.allSatisfy { $0 != nil })
        #expect(s[39] == fitbit[39], "vale il numero dell'orologio nuovo")
        #expect(abs((s[10] ?? 0) - ((garmin[10] ?? 0) + 4)) < 0.01, "il passato si allinea")
        #expect(Polso.unaSerie([:], giorni: 5).count == 5)
        #expect(Polso.unaSerie(["a": garmin], giorni: 40) == garmin)
    }

    @Test("Anche senza giorni insieme il passato si allinea, ma non prima di tre giorni")
    func cambioSecco() {
        func serie(_ nuovi: Int) -> [Double?] {
            let garmin: [Double?] = (0..<40).map { $0 < 40 - nuovi ? 52 + Double($0 % 3) : nil }
            let fitbit: [Double?] = (0..<40).map { $0 >= 40 - nuovi ? 57 + Double($0 % 3) : nil }
            return Polso.unaSerie(["com.garmin.connect.mobile": garmin, "com.fitbit.FitbitMobile": fitbit], giorni: 40)
        }
        #expect(serie(2)[10] == 53)
        for n in [3, 6, 12] { #expect(abs((serie(n)[10] ?? 0) - 58) <= 1, "\(n) giorni") }
        // Un numero assurdo non trascina con sé il passato.
        let a = Polso.unaSerie(["com.garmin.x": Array(repeating: 52, count: 20) + Array(repeating: nil, count: 5), "com.fitbit.x": Array(repeating: nil, count: 20) + Array(repeating: 90, count: 5)], giorni: 25)
        #expect(a[3] == 52)
    }

    @Test("La stessa corsa da due app conta una volta")
    func doppioni() {
        let g = Finti.giorno("2026-12-10")
        let v = Salute.senzaDoppioni([Finti.corsa(g, id: "g"), Finti.corsa(g, ore: 18.02, fc: nil, id: "f", fonte: "Google Health"), Finti.corsa(g, ore: 7, id: "m")])
        #expect(v.map(\.id) == ["m", "g"])
    }

    @Test("Lo sport è solo del Garmin: quello visto dal Fitbit aspetta e non conta")
    func soloGarmin() {
        let adesso = Finti.giorno("2026-12-10", 21), oggi = Finti.giorno("2026-12-10"), ieri = Finti.giorno("2026-12-09")
        var b = Finti.base(60, adesso: adesso)
        b.allenamenti = [Finti.corsa(Finti.giorno("2026-12-05"), id: "g"), Finti.corsa(ieri, id: "f", fonte: "Google Health"), Finti.corsa(oggi, ore: 9, minuti: 40, id: "v", fonte: "Life")]
        #expect(b.sport.map(\.id) == ["g", "v"])
        #expect(b.attesi(adesso).map(\.id) == ["f"])
        #expect(b.attesi(adesso.addingTimeInterval(4 * 86_400)).isEmpty, "dopo tre giorni non si chiede più")
        // Arriva quella del Garmin: vale la sua, e non si aspetta più niente.
        b.allenamenti = Salute.senzaDoppioni(b.allenamenti + [Finti.corsa(ieri, id: "g2")])
        #expect(b.sport.map(\.id) == ["g", "g2", "v"] && b.attesi(adesso).isEmpty)
        // Una passeggiata riconosciuta dal bracciale non è una corsa persa.
        var passi = Finti.corsa(ieri, ore: 12, id: "p", fonte: "Google Health")
        passi.simbolo = "figure.walk"
        b.allenamenti.append(passi)
        #expect(!b.sport.contains { $0.id == "p" } && b.attesi(adesso).isEmpty)
        // Senza Garmin da più di un mese contano quelli del bracciale.
        b.allenamenti = [Finti.corsa(ieri, id: "f", fonte: "Google Health")]
        #expect(b.sport.count == 1 && b.attesi(adesso).isEmpty)
    }

    @Test("Il registro unisce i pezzi della stessa sincronizzazione")
    func registro() {
        let t = adesso
        func v(_ s: Double, _ p: String, _ ok: Bool = true) -> Registro.Voce { .init(quando: t.addingTimeInterval(s), perche: p, daChiusa: true, riuscita: ok) }
        var r = Registro.aggiunte([], v(0, "battito"))
        r = Registro.aggiunte(r, v(20, "sonno"))
        r = Registro.aggiunte(r, v(30, "sonno"))
        #expect(r.count == 1 && r[0].perche == "battito, sonno")
        r = Registro.aggiunte(r, v(40, "sonno", false))
        r = Registro.aggiunte(r, v(400, "passi"))
        #expect(r.count == 3)
        for i in 0..<100 { r = Registro.aggiunte(r, v(1000 + Double(i) * 200, "passi")) }
        #expect(r.count == 40)
    }
}
