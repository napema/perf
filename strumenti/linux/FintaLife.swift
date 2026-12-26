import Foundation
@testable import LifeModuli

/// Sedute e pasti inventati, come li darebbe Life.
enum FintaLife {
    static func seduta(_ id: String, _ data: String, ora: String? = "18:00", titolo: String = "Soglia 3x8", corsa: Bool = true, palestra: Bool = false, stato: PonteLife.Seduta.Stato = .daFare, corta: Bool = true) -> PonteLife.Seduta {
        PonteLife.Seduta(id: id, data: data, ora: ora, titolo: titolo, perche: nil, categoria: "Qualità", colore: "#FF9500", km: corsa ? 8 : 0, minuti: 50, tapis: false,
                         haCorsa: corsa, haPalestra: palestra, fattaCorsa: false, fattaPalestra: false, stato: stato, esercizi: palestra ? [.init(nome: "Squat", quanto: "3 x 8")] : [], tratti: [],
                         haMinima: corta, minutiMinima: corta ? 20 : nil, mobilita: nil, nota: nil)
    }

    static func pasti(_ data: String, proteine: Double, vuota: String? = nil) -> PonteLife.FotoPasti {
        let fasce = [("pranzo", "Pranzo", "13:00"), ("cena", "Cena", "20:00")].map { f in
            PonteLife.Fascia(id: f.0, nome: f.1, ora: f.2, stato: vuota == f.0 ? .daScegliere : .piano, cosa: "Riso e pollo", macro: .init(kcal: 700, p: 40, c: 80, g: 20), aCasa: true)
        }
        let g = PonteLife.GiornoPasti(data: data, tipo: "duro", colore: "#FF9500", perche: "", fase: "", bersaglio: .init(kcal: 2900, p: 150, c: 380, g: 80), totale: .init(kcal: 2500, p: proteine, c: 330, g: 70), fasce: fasce, extra: [], sedute: [], incerte: vuota == nil ? 0 : 1)
        return PonteLife.FotoPasti(oggi: g, consigli: [], peso: .init(), daPianificare: false)
    }
}
