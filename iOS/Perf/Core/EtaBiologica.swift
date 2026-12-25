import Foundation

// Da `BiologicalAge.swift` di Gaal Health (Soma Labs, AGPL-3.0): stessi
// coefficienti e stessi limiti, con i nomi in italiano. Una stima di
// benessere, mai una diagnosi.

/// I nove valori del sangue di PhenoAge (Levine), nell'unità della formula.
enum Esame: String, CaseIterable, Codable, Identifiable {
    case albumina, creatinina, glicemia, pcr, linfociti, mcv, rdw, alp, bianchi

    var id: String { rawValue }

    var nome: String {
        switch self {
        case .albumina: "Albumina"
        case .creatinina: "Creatinina"
        case .glicemia: "Glicemia a digiuno"
        case .pcr: "PCR ad alta sensibilità"
        case .linfociti: "Linfociti"
        case .mcv: "Volume dei globuli rossi (MCV)"
        case .rdw: "RDW"
        case .alp: "Fosfatasi alcalina"
        case .bianchi: "Globuli bianchi"
        }
    }

    /// L'unità dei referti italiani, quella in cui si scrive.
    var unita: String {
        switch self {
        case .albumina: "g/dL"
        case .creatinina, .glicemia: "mg/dL"
        case .pcr: "mg/L"
        case .linfociti, .rdw: "%"
        case .mcv: "fL"
        case .alp: "U/L"
        case .bianchi: "migliaia/µL"
        }
    }

    /// Da come si scrive a come lo vuole la formula.
    func perFormula(_ v: Double) -> Double {
        switch self {
        case .albumina: v * 10
        case .creatinina: v * 88.42
        case .glicemia: v / 18.016
        case .pcr: v / 10
        default: v
        }
    }

    /// Valori impossibili: di solito è l'unità sbagliata.
    var ammessi: ClosedRange<Double> {
        switch self {
        case .albumina: 1...7
        case .creatinina: 0.2...15
        case .glicemia: 30...600
        case .pcr: 0...300
        case .linfociti: 1...90
        case .mcv: 50...140
        case .rdw: 8...35
        case .alp: 10...1500
        case .bianchi: 0.5...60
        }
    }

    func mediana(maschio: Bool) -> Double {
        switch self {
        case .albumina: 45
        case .creatinina: maschio ? 88 : 70
        case .glicemia: 5.0
        case .pcr: 0.1
        case .linfociti: 32
        case .mcv: 90
        case .rdw: 13
        case .alp: 70
        case .bianchi: 6
        }
    }
}

enum EtaBiologica {
    struct Pezzo: Identifiable, Hashable {
        var id: String { nome }
        var nome: String
        var categoria: String
        var oggetto: Oggetto
        /// Anni con il segno: sotto zero è più giovane.
        var anni: Double
        var valore: String
    }

    struct Esito {
        var eta: Double
        var anagrafica: Double
        var scarto: Double
        var pezzi: [Pezzo]
        var giorni: Int
        var margine: Double
    }

    private static let gamma = log(2) / 8.0

    static func calcola(_ s: Storico, esami: [Esame: Double]) -> Esito? {
        guard let anagrafica = s.eta, anagrafica >= 18 else { return nil }
        let maschio = s.maschio ?? true
        var pezzi: [Pezzo] = []
        var logaritmo = 0.0
        var giorni = 0

        func media(_ m: Metrica, minimo: Int) -> Double? {
            let v = s.serie(m).compactMap { $0 }
            guard v.count >= minimo else { return nil }
            var num = 0.0, den = 0.0
            for (i, x) in v.enumerated() {
                let peso = pow(0.5, Double(v.count - 1 - i) / 90)
                num += peso * x
                den += peso
            }
            giorni = max(giorni, v.count)
            return num / den
        }
        func aggiungi(_ nome: String, _ categoria: String, _ o: Oggetto, _ log: Double, _ valore: String) {
            let anni = max(-3, min(3, log / gamma))
            pezzi.append(Pezzo(nome: nome, categoria: categoria, oggetto: o, anni: anni, valore: valore))
            logaritmo += anni * gamma
        }

        if let v = media(.vo2, minimo: 3) {
            let (m, d): (Double, Double) = switch anagrafica {
            case ..<30: (maschio ? 48 : 42, 6)
            case ..<40: (maschio ? 44 : 38, 6)
            case ..<50: (maschio ? 40 : 34, 5)
            case ..<60: (maschio ? 36 : 30, 5)
            case ..<70: (maschio ? 32 : 26, 5)
            default: (maschio ? 28 : 23, 4)
            }
            aggiungi("VO2 max", "Forma", .corpo, -0.18 * (v - m) / d, "\(Metrica.vo2.testo(v)) ml/kg/min")
        }
        if let v = media(.hrv, minimo: 20) {
            let m = max(18, 40 + (48 - min(max(anagrafica, 18), 50)))
            aggiungi("HRV", "Forma", .mente, -0.16 * (v - m) / max(10, m * 0.25), "\(Metrica.hrv.testo(v)) ms")
        }
        if let v = media(.riposo, minimo: 20) {
            aggiungi("Battito a riposo", "Forma", .cuore, -(maschio ? 0.18 : 0.16) * ((maschio ? 68 : 72) - v) / 10, "\(Metrica.riposo.testo(v)) bpm")
        }
        if let v = media(.passi, minimo: 14), v > 0 {
            let z = (exp(-7000 / 4000.0) - exp(-v / 4000)) / 0.12
            aggiungi("Passi al giorno", "Movimento", .attivita, -0.18 * z, Metrica.passi.testo(v))
        }
        let notti = s.dormite.compactMap { $0 }.filter { $0 > 0 }
        if notti.count >= 14 {
            let m = notti.reduce(0, +) / Double(notti.count)
            let d = (notti.map { ($0 - m) * ($0 - m) }.reduce(0, +) / Double(notti.count)).squareRoot()
            aggiungi("Regolarità del sonno", "Sonno", .sonno, -0.14 * (0.08 - d / m) / 0.085, "variazione di \(Formati.durata(d))")
            aggiungi("Durata del sonno", "Sonno", .sonno, m < 7 ? 0.058 * (7 - m) : 0.122 * (m - 7), Formati.durata(m))
            giorni = max(giorni, notti.count)
        }
        if let h = s.altezza, h > 1, let kg = s.ultimo(.peso)?.valore {
            let bmi = kg / (h * h)
            aggiungi("Peso e altezza", "Corpo", .corpo, 0.10 * abs(bmi - 22.5) / 3, "BMI \(Formati.numero(bmi, decimali: 1))")
        }
        if let v = media(.grasso, minimo: 3) {
            let m: Double = anagrafica < 40 ? (maschio ? 19 : 28) : anagrafica < 60 ? (maschio ? 22 : 31) : (maschio ? 24 : 33)
            aggiungi("Massa grassa", "Corpo", .corpo, -0.10 * min((m - v) / 6, 1.5), "\(Metrica.grasso.testo(v))%")
        }
        if let v = media(.sistolica, minimo: 3) {
            aggiungi("Pressione", "Corpo", .cuore, -0.17 * min((120 - v) / 15, 0.7), "\(Metrica.sistolica.testo(v)) mmHg")
        }
        if esami.count >= 3 {
            let quota = Double(esami.count) / Double(Esame.allCases.count)
            let anni = max(-5, min(5, (fenotipica(esami, anagrafica, maschio) - anagrafica) * quota))
            pezzi.append(Pezzo(nome: "Esami del sangue", categoria: "Sangue", oggetto: .natura, anni: anni, valore: "\(esami.count) valori su 9"))
            logaritmo += anni * gamma
        }
        guard pezzi.count >= 2, giorni >= 14 || esami.count >= 3 else { return nil }
        let scarto = max(-6, min(6, logaritmo / gamma))
        let margine: Double = giorni >= 80 && pezzi.count >= 4 ? 2 : giorni >= 30 && pezzi.count >= 3 ? 3 : 4
        return Esito(eta: max(15, anagrafica + scarto), anagrafica: anagrafica, scarto: scarto,
                     pezzi: pezzi.sorted { abs($0.anni) > abs($1.anni) }, giorni: giorni, margine: margine)
    }

    /// L'età fenotipica di Levine; i valori mancanti usano la mediana.
    static func fenotipica(_ esami: [Esame: Double], _ eta: Double, _ maschio: Bool) -> Double {
        func v(_ e: Esame) -> Double { esami[e].map { e.perFormula($0) } ?? e.mediana(maschio: maschio) }
        var xb = -19.907 - 0.0336 * v(.albumina) + 0.0095 * v(.creatinina)
        xb += 0.1953 * v(.glicemia) + 0.0954 * log(max(v(.pcr), 0.01))
        xb += -0.0120 * v(.linfociti) + 0.0268 * v(.mcv) + 0.3306 * v(.rdw)
        xb += 0.00188 * v(.alp) + 0.0554 * v(.bianchi) + 0.0804 * eta
        let g = 0.0076927
        let rischio = 1 - exp(-exp(xb) * (exp(120 * g) - 1) / g)
        let limitato = min(max(rischio, 1e-8), 1 - 1e-8)
        return 141.50225 + log(-0.00553 * log(1 - limitato)) / 0.090165
    }
}

/// Gli esami scritti a mano. Restano sul telefono.
enum ArchivioEsami {
    struct Dati: Codable {
        var data = Date()
        var valori: [String: Double] = [:]
    }

    static func leggi() -> Dati { Archivio.leggi(Dati.self, "esami") ?? Dati() }
    static func scrivi(_ d: Dati) { Archivio.scrivi(d, "esami") }
    static var valori: [Esame: Double] {
        Dictionary(uniqueKeysWithValues: leggi().valori.compactMap { k, v in Esame(rawValue: k).map { ($0, v) } })
    }
}
