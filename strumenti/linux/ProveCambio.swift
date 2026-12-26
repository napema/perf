import Foundation
import HealthScoring
import Testing
@testable import Perf

/// Il passaggio dal Garmin al Fitbit, giorno per giorno, e il motore con giorni strani.
@Suite("Dal Garmin al Fitbit")
struct ProveCambio {
    let bracciale = "com.fitbit.FitbitMobile"

    func calcola(_ b: Base, _ adesso: Date) async throws -> Giornata {
        try #require(await Motore.calcola(b, giorno: Finti.c.startOfDay(for: adesso), adesso: adesso)).0
    }

    /// Il battito di un giorno qualunque: notte, veglia e un'ora di corsa.
    static func battito(_ d: Date) -> Double {
        let h = d.timeIntervalSince(Finti.c.startOfDay(for: d)) / 3600
        if h < 7.1 || h > 23.3 { return 50 + 2 * sin(h * 3) }
        if h >= 18, h < 18.7 { return 152 + 4 * sin(h * 20) }
        return 74 + 6 * sin(h * 2)
    }

    static func minuti(ogni passo: Double) -> @Sendable (Metrica, Date, Date) -> [ScoringTimedValue] {
        { m, da, a in
            guard m == .battito || m == .energia else { return [] }
            let p = m == .energia ? max(60, passo) : passo
            return stride(from: da.timeIntervalSince1970, to: a.timeIntervalSince1970, by: p).map {
                let t = Date(timeIntervalSince1970: $0), v = battito(t)
                return ScoringTimedValue(start: t, end: m == .energia ? t.addingTimeInterval(p) : t, value: m == .battito ? v : p / 60 * (v > 140 ? 11 : 0.35))
            }
        }
    }

    /// Gli ultimi giorni li ha visti il bracciale: sonno suo, HRV da Google.
    func conFitbit(_ giorni: Int, _ adesso: Date) -> Base {
        var b = Finti.base(adesso: adesso)
        b.metriche[.hrv] = b.giorni.map { _ in nil }
        guard giorni > 0 else { return b }
        let nuovi = b.giorni.suffix(giorni), da = nuovi.first ?? adesso
        b.sonno = b.sonno.filter { $0.end < da } + nuovi.flatMap { Finti.notte($0, fonte: bracciale, da: -0.6, a: 7.0) }
        var d = Google.Dati()
        d.giorni["hrv"] = Dictionary(uniqueKeysWithValues: nuovi.enumerated().map { (Formati.iso($0.element), 55 + 5 * sin(Double($0.offset))) })
        return d.sopra(b)
    }

    @Test("Le prime tre settimane con il bracciale non fanno salti")
    func passaggio() async throws {
        let adesso = Finti.giorno("2026-12-28", 9)
        let prima = try await calcola(conFitbit(0, adesso), adesso)
        for n in 1...21 {
            let g = try await calcola(conFitbit(n, adesso), adesso)
            let r = try #require(g.recupero), p = try #require(prima.recupero), s = try #require(g.sonno), q = try #require(prima.sonno)
            let dr = r - p, ds = s - q
            #expect(abs(dr) <= 20, "giorno \(n): recupero \(r), prima \(p)")
            #expect(abs(ds) <= 10, "giorno \(n): sonno \(s), prima \(q)")
            #expect(g.energia != nil && !g.inTaratura)
        }
    }

    @Test("Battito fitto o rado: stessi punteggi", arguments: [5.0, 30, 60])
    func fitto(passo: Double) async throws {
        let adesso = Finti.giorno("2026-12-28", 21), b = conFitbit(7, adesso)
        let rado = try await Salute.$minuti.withValue(Self.minuti(ogni: 120)) { try await calcola(b, adesso) }
        let denso = try await Salute.$minuti.withValue(Self.minuti(ogni: passo)) { try await calcola(b, adesso) }
        for p in Punteggio.allCases {
            let a = try #require(rado.punteggio(p)), d = try #require(denso.punteggio(p))
            let scarto = a - d
            #expect(abs(scarto) <= 3, "\(p.nome): \(a) e \(d)")
        }
        #expect(abs(rado.zone.reduce(0, +) - denso.zone.reduce(0, +)) < 600)
        #expect(denso.curvaEnergia.count > 10 && denso.battito.count < 200)
        #expect((denso.notte?.battitoMedio ?? 0) > 45 && (denso.notte?.battitoMedio ?? 99) < 56)
    }

    @Test("La notte che arriva a pezzi si completa da sola")
    func aPezzi() async throws {
        let adesso = Finti.giorno("2026-12-28", 9), piena = conFitbit(5, adesso)
        let oggi = piena.giorni[piena.giorni.count - 1]
        var ultima = 0.0
        for fino in [3.0, 5, 6.2, 7.1] {
            var b = piena
            b.sonno = b.sonno.filter { $0.end <= oggi.addingTimeInterval(fino * 3600) }
            let n = try #require(try await calcola(b, adesso).notte)
            #expect(n.dormite > ultima)
            ultima = n.dormite
        }
        #expect(ultima > 6.5)
    }

    @Test("Un pisolino non prende il posto della notte")
    func pisolino() async throws {
        let adesso = Finti.giorno("2026-12-28", 18)
        var b = conFitbit(5, adesso)
        let senza = try await calcola(b, adesso), g = b.giorni[b.giorni.count - 1]
        b.sonno.append(ScoringSleepSample(stage: "core", start: g.addingTimeInterval(14 * 3600), end: g.addingTimeInterval(14.6 * 3600), source: bracciale))
        let con = try await calcola(b, adesso)
        #expect(con.notte?.inizio == senza.notte?.inizio && con.recupero == senza.recupero)
        #expect(abs((con.notte?.dormite ?? 0) - (senza.notte?.dormite ?? 0)) < 0.7)
    }

    @Test("Una notte senza bracciale: niente recupero, e il giorno dopo torna")
    func toltoDiNotte() async throws {
        let oggi = Finti.giorno("2026-12-28", 9)
        var b = conFitbit(10, oggi)
        let g = b.giorni[b.giorni.count - 1], ieri = b.giorni[b.giorni.count - 2]
        b.sonno = b.sonno.filter { $0.end < ieri.addingTimeInterval(-7200) || $0.start > g.addingTimeInterval(-7200) }
        b.metriche[.hrv]?[b.giorni.count - 2] = nil
        #expect(try await calcola(b, oggi).recupero != nil)
        let i = try #require(await Motore.calcola(b, giorno: ieri, adesso: oggi)).0
        #expect(i.recupero == nil && i.energia == nil && i.notte == nil)
    }

    @Test("Da Google arriva tutto, con le pagine e senza i dati di altri")
    @MainActor func daGoogle() async throws {
        let g = Google.s
        await g.aggiorna(subito: true)
        #expect(g.errore == nil && !g.daRifare)
        let hrv = try #require(g.dati.giorni["hrv"])
        #expect(hrv.count == 90 && hrv.values.allSatisfy { $0 < 100 })
        #expect(g.dati.giorni["riposo"]?.count == 90 && g.dati.giorni["respiro"]?.count == 90 && g.dati.giorni["ossigeno"]?.count == 90 && g.dati.giorni["polso"]?.count == 90)
        #expect(Set(g.dati.sonno.map { Finti.c.startOfDay(for: $0.b.addingTimeInterval(6 * 3600)) }).count >= 88)
        let quanti = g.dati.sonno.count
        await g.aggiorna(subito: true)
        let inPiu = g.dati.sonno.count - quanti
        #expect(abs(inPiu) < 30, "rileggere non raddoppia")
        // Senza niente in Salute, Google da solo basta per la notte e il recupero.
        // Ieri alle dieci: subito dopo mezzanotte la notte di oggi non c'è ancora, ed è giusto che manchi il recupero.
        let adesso = Finti.c.startOfDay(for: Date()).addingTimeInterval(-14 * 3600)
        var b = Finti.base(adesso: adesso)
        b.sonno = []
        let piena = g.dati.sopra(b)
        #expect(piena.serie(.hrv).compactMap { $0 }.count >= 88)
        let o = try await calcola(piena, adesso)
        #expect(o.recupero != nil && o.sonno != nil)
        #expect((o.notte?.dormite ?? 0) > 5)
    }
}

/// Numeri a caso, sempre gli stessi a parità di seme.
struct Caso: RandomNumberGenerator {
    var x: UInt64
    mutating func next() -> UInt64 {
        x &+= 0x9E37_79B9_7F4A_7C15
        var z = x
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

@Suite("Giorni qualunque")
struct ProveACaso {
    @Test("Con dati a caso, bucati e assurdi nessun punteggio si rompe", arguments: 0..<150)
    func caso(seme: Int) async throws {
        var r = Caso(x: UInt64(seme) &* 7919)
        let adesso = Finti.giorno(["2026-03-29", "2026-10-25", "2026-12-28", "2028-02-29"].randomElement(using: &r) ?? "", Double.random(in: 0...23.98, using: &r))
        var b = Finti.base(Int.random(in: 1...215, using: &r), adesso: adesso)
        let buchi = Double.random(in: 0...1, using: &r), assurdi = Double.random(in: 0...0.2, using: &r)
        for m in Metrica.allCases {
            b.metriche[m] = b.serie(m).map { v in
                if Double.random(in: 0...1, using: &r) < buchi { return nil }
                if Double.random(in: 0...1, using: &r) < assurdi { return [0, -5, 1e6, 0.0001].randomElement(using: &r) }
                return v
            }
        }
        b.sonno = b.sonno.filter { _ in Double.random(in: 0...1, using: &r) > buchi / 2 }
        // Fasi capovolte, sovrapposte o nel futuro.
        for _ in 0..<Int.random(in: 0...12, using: &r) {
            let t = adesso.addingTimeInterval(Double.random(in: -400_000...90_000, using: &r))
            b.sonno.append(ScoringSleepSample(stage: ["core", "deep", "rem", "awake", "boh"].randomElement(using: &r) ?? "", start: t, end: t.addingTimeInterval(Double.random(in: -3600...40_000, using: &r)), source: ["a", "com.fitbit.x", "com.garmin.y"].randomElement(using: &r) ?? ""))
        }
        let eta: [Double?] = [nil, 22, 0, 130]
        b.eta = eta[Int.random(in: 0..<4, using: &r)]
        b.togliRiposiImpossibili(adesso: adesso)
        b.stimaVO2()
        _ = b.lungo(adesso: adesso)
        let passo: Double = [5.0, 60, 600].randomElement(using: &r) ?? 60, c = b
        let niente: @Sendable (Metrica, Date, Date) -> [ScoringTimedValue] = { _, _, _ in [] }
        try await Salute.$minuti.withValue(seme % 3 == 0 ? niente : ProveCambio.minuti(ogni: passo)) {
            for giorno in c.giorni.suffix(2) {
                let g = try #require(await Motore.calcola(c, giorno: giorno, adesso: adesso)).0
                for p in Punteggio.allCases { if let v = g.punteggio(p) { #expect((0...100).contains(v), "\(p.nome) \(v)") } }
                if let n = g.notte { #expect(n.dormite.isFinite && n.dormite > 0 && n.fine > n.inizio && n.dormite <= 24) }
                if let a = g.obiettivoDa, let z = g.obiettivoA { #expect(a <= z && a >= 0 && z <= 100) }
                #expect((g.curvaEnergia + g.curvaStress + g.battito).allSatisfy { $0.valore.isFinite })
                #expect(!g.motivo.isEmpty && !g.consiglioSforzo.isEmpty)
                _ = try JSONEncoder().encode(g)
            }
        }
    }
}
