import Foundation

// I coefficienti di VO2, battito, passi e durata del sonno vengono da `BiologicalAge.swift` di Gaal
// Health (Soma Labs, AGPL-3.0). Le voci, le finestre e il ritmo seguono la guida pubblica di WHOOP Age.
// Una stima di benessere, mai una diagnosi.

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

/// Età e ritmo di invecchiamento, impostati come in WHOOP: nove abitudini misurate, la media di sei mesi
/// per l'età, gli ultimi trenta giorni contro quei sei mesi per il ritmo, un aggiornamento a settimana.
/// HRV e sangue restano fuori: la prima dice poco tra una persona e l'altra, il secondo ha la sua età.
enum EtaBiologica {
    enum Voce: String, CaseIterable, Codable, Sendable {
        case dormite, regolarita, leggere, intense, forza, passi, riposo, vo2, magra

        var nome: String {
            switch self {
            case .dormite: "Ore di sonno"
            case .regolarita: "Regolarità del sonno"
            case .leggere: "Tempo in zona 1, 2 e 3"
            case .intense: "Tempo in zona 4 e 5"
            case .forza: "Allenamento di forza"
            case .passi: "Passi al giorno"
            case .riposo: "Battito a riposo"
            case .vo2: "VO2 max"
            case .magra: "Massa magra"
            }
        }

        var gruppo: String {
            switch self {
            case .dormite, .regolarita: "Sonno"
            case .leggere, .intense, .forza, .passi: "Movimento"
            case .riposo, .vo2, .magra: "Forma"
            }
        }

        var oggetto: Oggetto {
            switch self {
            case .dormite, .regolarita: .sonno
            case .leggere, .intense, .passi: .attivita
            case .forza, .magra, .vo2: .corpo
            case .riposo: .cuore
            }
        }

        /// Dove conviene stare.
        var obiettivo: String {
            switch self {
            case .dormite: "tra 7 e 8 ore"
            case .regolarita: "sotto i 40 minuti di differenza"
            case .leggere: "almeno 150 minuti a settimana"
            case .intense: "20 o 40 minuti a settimana"
            case .forza: "da 40 a 90 minuti a settimana"
            case .passi: "da 8.000 a 12.000"
            case .riposo: "sotto i 60 bpm"
            case .vo2: "più alto possibile per la tua età"
            case .magra: "tienila con proteine e forza"
            }
        }
    }

    struct Pezzo: Identifiable, Hashable {
        var voce: Voce
        /// Anni con il segno: sotto zero è più giovane.
        var anni: Double
        var valore: String
        /// Lo stesso negli ultimi trenta giorni, se ci sono abbastanza misure.
        var recente: Double?
        var id: String { voce.rawValue }
    }

    struct Esito {
        var eta: Double
        var anagrafica: Double
        var scarto: Double
        var pezzi: [Pezzo]
        /// 1 è il tempo che passa: sotto rallenti, sotto zero torni indietro.
        var ritmo: Double?
        /// Le notti degli ultimi 31 giorni.
        var notti: Int
        var aggiornata: Date
        var settimane: [Punto]
        var ritmi: [Punto]

        static let nottiPiene = 21
        var provvisoria: Bool { notti < Self.nottiPiene }
        /// Le tabelle partono dagli adulti: sotto i 18 il numero non vuol dire niente.
        var testo: String { eta < 18 ? "<18" : Formati.numero(eta, decimali: 1) }
        /// Quello che costa di più: è da lì che si guadagna.
        var daMigliorare: Pezzo? { pezzi.filter { $0.anni > 0.15 }.max { $0.anni < $1.anni } }
    }

    private static let gamma = log(2) / 8.0
    /// Le misure si somigliano tra loro: chi corre ha anche battito basso e VO2 alto. Sommarle intere conterebbe due volte.
    private static let sconto = 0.75

    static func calcola(_ s: Storico, zone: [String: [Double]]) -> Esito? {
        guard let anagrafica = s.eta, anagrafica >= 18, let l = s.lungo, let ultimo = l.giorni.indices.last else { return nil }
        let c = Calendar.current
        // Ferma all'ultima domenica, come in WHOOP: di giorno in giorno sarebbe solo rumore.
        let indietro = (c.component(.weekday, from: l.giorni[ultimo]) + 6) % 7
        func lettura(_ fino: Int) -> (scarto: Double, ritmo: Double?, lunghi: [Voce: (Double, String)], recenti: [Voce: (Double, String)])? {
            guard fino >= 30 else { return nil }
            let lunghi = finestra(s, l, zone, fino: fino, giorni: 180), recenti = finestra(s, l, zone, fino: fino, giorni: 30)
            guard lunghi.count >= 3 else { return nil }
            let scarto = max(-10, min(10, lunghi.values.reduce(0) { $0 + $1.0 }))
            // Il ritmo confronta le stesse voci: una misura nuova non deve sembrare un anno perso.
            let comuni = lunghi.keys.filter { recenti[$0] != nil }
            var ritmo: Double?
            if comuni.count >= 3, storia(l, fino: fino) >= 45 {
                var differenza = 0.0
                for v in comuni { differenza += (recenti[v]?.0 ?? 0) - (lunghi[v]?.0 ?? 0) }
                ritmo = max(-1, min(3, 1 + differenza / 0.5))
            }
            return (scarto, ritmo, lunghi, recenti)
        }
        let fine = ultimo - indietro
        guard let ora = lettura(fine) else { return nil }
        var settimane: [Punto] = [], ritmi: [Punto] = []
        for n in (0..<8).reversed() {
            let i = fine - n * 7
            guard i > 0, let x = lettura(i) else { continue }
            settimane.append(Punto(ora: l.giorni[i], valore: anagrafica - Double(ultimo - i) / 365.25 + x.scarto))
            if let r = x.ritmo { ritmi.append(Punto(ora: l.giorni[i], valore: r)) }
        }
        let pezzi = ora.lunghi.map { v, x in Pezzo(voce: v, anni: x.0, valore: x.1, recente: ora.recenti[v]?.0) }
        return Esito(eta: anagrafica + ora.scarto, anagrafica: anagrafica, scarto: ora.scarto,
                     pezzi: pezzi.sorted { abs($0.anni) > abs($1.anni) }, ritmo: ora.ritmo,
                     notti: l.dormite.prefix(ultimo + 1).suffix(31).compactMap { $0 }.count,
                     aggiornata: l.giorni[fine], settimane: settimane, ritmi: ritmi)
    }

    /// Da quanti giorni ci sono misure.
    private static func storia(_ l: Storico.Lungo, fino: Int) -> Int {
        let riposi = l.metriche[Metrica.riposo.rawValue] ?? []
        let primo = l.giorni.indices.first { ($0 < riposi.count && riposi[$0] != nil) || ($0 < l.dormite.count && l.dormite[$0] != nil) }
        return primo.map { max(0, fino - $0 + 1) } ?? 0
    }

    /// Gli anni di ogni voce nella finestra che finisce quel giorno, con il valore che li spiega.
    private static func finestra(_ s: Storico, _ l: Storico.Lungo, _ zone: [String: [Double]], fino: Int, giorni: Int) -> [Voce: (Double, String)] {
        let da = max(0, fino - giorni + 1)
        let breve = giorni <= 31
        let maschio = s.maschio ?? true
        let eta = s.eta ?? 30
        var esito: [Voce: (Double, String)] = [:]
        func pieni(_ serie: [Double?]) -> [Double] { serie.count > fino ? serie[da...fino].compactMap { $0 } : [] }
        func media(_ m: Metrica, _ minimo: Int) -> Double? {
            let v = pieni(l.metriche[m.rawValue] ?? [])
            return v.count >= minimo ? v.reduce(0, +) / Double(v.count) : nil
        }
        func metti(_ v: Voce, _ log: Double, _ testo: String) { esito[v] = (max(-3, min(3, log * sconto / gamma)), testo) }

        if let v = media(.vo2, breve ? 2 : 3) {
            let (m, d): (Double, Double) = switch eta {
            case ..<30: (maschio ? 48 : 42, 6)
            case ..<40: (maschio ? 44 : 38, 6)
            case ..<50: (maschio ? 40 : 34, 5)
            case ..<60: (maschio ? 36 : 30, 5)
            case ..<70: (maschio ? 32 : 26, 5)
            default: (maschio ? 28 : 23, 4)
            }
            metti(.vo2, -0.18 * (v - m) / d, "\(Metrica.vo2.testo(v)) ml/kg/min\(s.vo2Stimato == true ? ", stimato dalle corse" : "")")
        }
        if let v = media(.riposo, breve ? 5 : 14) {
            metti(.riposo, -(maschio ? 0.18 : 0.16) * ((maschio ? 68 : 72) - v) / 10, "\(Metrica.riposo.testo(v)) bpm")
        }
        if let v = media(.passi, breve ? 7 : 14), v > 0 {
            metti(.passi, -0.18 * (exp(-7000 / 4000.0) - exp(-v / 4000)) / 0.12, "\(Metrica.passi.testo(v)) passi")
        }
        let ore = pieni(l.dormite)
        if ore.count >= (breve ? 7 : 14) {
            let m = ore.reduce(0, +) / Double(ore.count)
            metti(.dormite, m < 7 ? 0.058 * (7 - m) : 0.122 * max(0, m - 8), Formati.durata(m))
        }
        let mezzi = pieni(l.meta)
        if mezzi.count >= (breve ? 7 : 14) {
            // Quanto si sposta il centro della notte: mezz'ora è ottimo, due ore è un fuso orario a settimana.
            let m = mezzi.reduce(0, +) / Double(mezzi.count)
            let d = (mezzi.map { ($0 - m) * ($0 - m) }.reduce(0, +) / Double(mezzi.count)).squareRoot()
            metti(.regolarita, max(-0.12, min(0.24, 0.16 * (d - 0.9))), "sposti la notte di \(Formati.durata(d))")
        }
        let misurati = l.giorni[da...fino].compactMap { zone[Formati.iso($0)] }.filter { $0.count == 6 && $0.reduce(0, +) > 0 }
        if misurati.count >= (breve ? 10 : 21) {
            func aSettimana(_ quali: ClosedRange<Int>) -> Double {
                var secondi = 0.0
                for z in misurati { secondi += z[quali].reduce(0, +) }
                return secondi / 60 / Double(misurati.count) * 7
            }
            func curva(_ peso: Double, _ scala: Double, _ x: Double, _ pari: Double) -> Double { -peso * (exp(-pari / scala) - exp(-x / scala)) }
            let piano = aSettimana(1...3), forte = aSettimana(4...5)
            metti(.leggere, curva(0.30, 120, piano, 150), "\(Formati.durata(piano / 60)) a settimana")
            metti(.intense, curva(0.20, 40, forte, 20), "\(Formati.durata(forte / 60)) a settimana")
        }
        // Senza nessun allenamento letto non si può dire che la forza manchi.
        if l.forza.count > fino, s.allenamenti.isEmpty == false {
            // Conta da quando si registrano le sedute: prima non si sa.
            let inizio = max(da, l.forza.firstIndex { $0 > 0 } ?? da)
            if fino - inizio >= 20 {
                let v = l.forza[inizio...fino].reduce(0, +) / Double(fino - inizio + 1) * 7
                metti(.forza, forza(v), v < 1 ? "nessuna registrata" : "\(Formati.durata(v / 60)) a settimana")
            }
        }
        if let kg = media(.peso, 1), let g = media(.grasso, 1), let h = s.altezza, h > 1 {
            let indice = kg * (1 - g / 100) / (h * h), pari = maschio ? 17.5 : 14.5
            metti(.magra, max(-0.05, 0.05 * (pari - indice)), "\(Formati.numero(kg * (1 - g / 100), decimali: 1)) kg")
        }
        return esito
    }

    /// Un po' di forza protegge, tantissima non aggiunge: la curva degli studi scende fino a un'ora e poi risale.
    private static func forza(_ minuti: Double) -> Double {
        let punti: [(Double, Double)] = [(0, 0.08), (20, 0), (45, -0.09), (90, -0.06), (140, 0)]
        guard let dopo = punti.firstIndex(where: { $0.0 >= minuti }) else { return 0 }
        guard dopo > 0 else { return punti[0].1 }
        let a = punti[dopo - 1], b = punti[dopo]
        return a.1 + (b.1 - a.1) * (minuti - a.0) / (b.0 - a.0)
    }

    /// L'età che dicono gli esami, a parte. Con meno di sei valori sarebbe quasi tutta mediana.
    static func daiEsami(_ esami: [Esame: Double], _ s: Storico) -> Double? {
        guard esami.count >= 6, let eta = s.eta, eta >= 18 else { return nil }
        return fenotipica(esami, eta, s.maschio ?? true)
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
