import Foundation
import HealthScoring
@testable import Perf

/// Giorni inventati, sempre uguali.
enum Finti {
    static let c = Calendar.current
    static func giorno(_ iso: String, _ ore: Double = 0) -> Date { (Formati.daISO(iso) ?? .distantPast).addingTimeInterval(ore * 3600) }

    static func giorni(_ n: Int, fino: Date) -> [Date] {
        let oggi = c.startOfDay(for: fino)
        return (0..<n).compactMap { c.date(byAdding: .day, value: $0 - (n - 1), to: oggi) }
    }

    /// La notte che finisce la mattina di quel giorno: dalle 23:15 alle 7:10, con le fasi.
    static func notte(_ g: Date, fonte: String = "com.garmin.connect.mobile", da: Double = -0.75, a: Double = 7.16) -> [ScoringSleepSample] {
        let fasi = ["core", "deep", "core", "rem", "awake"], lunghe = [40.0, 30, 35, 25, 3]
        var t = g.addingTimeInterval(da * 3600), k = 0, v: [ScoringSleepSample] = []
        let fine = g.addingTimeInterval(a * 3600)
        while t < fine {
            let b = min(fine, t.addingTimeInterval(lunghe[k % 5] * 60))
            v.append(ScoringSleepSample(stage: fasi[k % 5], start: t, end: b, source: fonte))
            (t, k) = (b, k + 1)
        }
        return v
    }

    static func corsa(_ g: Date, ore: Double = 18, minuti: Double = 40, km: Double? = 7.4, fc: Double? = 152, id: String? = nil, fonte: String = "Connect") -> Allenamento {
        let da = g.addingTimeInterval(ore * 3600)
        return Allenamento(id: id ?? "c\(Int(da.timeIntervalSince1970))", nome: "Corsa", simbolo: "figure.run", inizio: da, fine: da.addingTimeInterval(minuti * 60), minuti: minuti,
                           kcal: 400, km: km, fc: fc, fcMax: 172, fonte: fonte, cardio: true, carico: Carico.trimp(minuti: minuti, fc: fc, fcMassima: 200, cardio: true))
    }

    static func base(_ n: Int = 100, adesso: Date, senzaUltimaNotte: Bool = false) -> Base {
        let g = giorni(n, fino: adesso)
        func onda(_ medio: Double, _ ampio: Double) -> [Double?] { g.indices.map { medio + ampio * sin(Double($0) * 1.7) } }
        var b = Base(giorni: g, metriche: [:], sonno: [], allenamenti: [], eta: 22, maschio: true, altezza: 1.8)
        b.metriche[.riposo] = onda(52, 2)
        b.metriche[.hrv] = onda(68, 8)
        b.metriche[.battito] = onda(66, 4)
        b.metriche[.passi] = onda(9000, 2500)
        b.metriche[.energia] = onda(520, 160)
        // Passi e calorie di oggi crescono con le ore: a mezzanotte e venti non ce ne sono quasi.
        let fatto = min(1, adesso.timeIntervalSince(g[n - 1]) / 86_400)
        for m in [Metrica.passi, .energia] {
            let v = b.serie(m)[n - 1].map { $0 * fatto }
            b.metriche[m]?[n - 1] = v
        }
        b.metriche[.peso] = g.indices.map { $0 % 5 == 0 ? 71 + Double($0) * 0.01 : nil }
        for (i, d) in g.enumerated() where !(senzaUltimaNotte && i == g.count - 1) { b.sonno += notte(d).filter { $0.end <= adesso } }
        b.allenamenti = g.enumerated().filter { $0.offset % 3 == 1 }.map { corsa($0.element) }.filter { $0.fine <= adesso }
        if senzaUltimaNotte { b.metriche[.hrv]?[g.count - 1] = nil }
        b.ricavaEsercizio()
        return b
    }

    static func lettura(_ b: Base, ultimi: Int) -> Lettura {
        let g = Array(b.giorni.suffix(ultimi)), da = g[0]
        var l = Lettura(giorni: g, metriche: [:], sonno: b.sonno.filter { $0.end > da.addingTimeInterval(-Lettura.anticipo) }, allenamenti: b.allenamenti.filter { $0.fine > da }, eta: b.eta, maschio: b.maschio, altezza: b.altezza)
        for m in Metrica.allCases { l.metriche[m] = Array(b.serie(m).suffix(ultimi)) }
        return l
    }
}
