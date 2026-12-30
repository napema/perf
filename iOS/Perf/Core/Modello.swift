import Foundation
import HealthScoring
import SwiftUI

// I valori che girano nell'app: solo dati, niente schermo. Un dato che manca è nil, mai zero.

/// Una misura letta da Salute, un valore al giorno.
enum Metrica: String, CaseIterable, Codable, Identifiable, Sendable {
    case hrv, riposo, battito, passi, energia, esercizio, distanza
    case respiro, ossigeno, temperatura, polso, vo2
    case peso, grasso, sistolica, diastolica
    case acqua, caffeina

    var id: String { rawValue }

    var nome: String {
        switch self {
        case .hrv: "HRV"
        case .riposo: "Battito a riposo"
        case .battito: "Battito medio"
        case .passi: "Passi"
        case .energia: "Calorie attive"
        case .esercizio: "Minuti di esercizio"
        case .distanza: "Distanza"
        case .respiro: "Respiro"
        case .ossigeno: "Ossigeno"
        case .temperatura: "Temperatura corporea"
        case .polso: "Temperatura al polso"
        case .vo2: "VO2 max"
        case .peso: "Peso"
        case .grasso: "Massa grassa"
        case .sistolica: "Pressione massima"
        case .diastolica: "Pressione minima"
        case .acqua: "Acqua"
        case .caffeina: "Caffeina"
        }
    }

    var unita: String {
        switch self {
        case .hrv: "ms"
        case .riposo, .battito: "bpm"
        case .passi: "passi"
        case .energia: "kcal"
        case .esercizio: "min"
        case .distanza: "km"
        case .respiro: "al min"
        case .ossigeno, .grasso: "%"
        case .temperatura, .polso: "°C"
        case .vo2: "ml/kg/min"
        case .peso: "kg"
        case .sistolica, .diastolica: "mmHg"
        case .acqua: "ml"
        case .caffeina: "mg"
        }
    }

    var decimali: Int {
        switch self {
        case .respiro, .temperatura, .polso, .vo2, .peso, .grasso, .distanza: 1
        default: 0
        }
    }

    /// Le quantità che si sommano nel giorno; le altre si mediano.
    var somma: Bool {
        switch self {
        case .passi, .energia, .esercizio, .distanza, .acqua, .caffeina: true
        default: false
        }
    }

    /// Vero se salire è un bene, falso se è un male, nil se conta solo stare nella fascia.
    var megliosu: Bool? {
        switch self {
        case .hrv, .passi, .esercizio, .vo2, .distanza: true
        case .riposo: false
        default: nil
        }
    }

    /// L'oscillazione minima che ha senso segnalare.
    var margine: Double {
        switch self {
        case .hrv: 4
        case .riposo: 2
        case .respiro: 0.5
        case .temperatura, .polso: 0.2
        case .ossigeno: 1
        default: 1
        }
    }

    var spiegazione: String {
        switch self {
        case .hrv: "Quanto varia il tempo tra un battito e l'altro mentre dormi. Più è alta rispetto alla tua media, più il corpo è pronto."
        case .riposo: "Il battito quando sei fermo. Se sale di qualche punto spesso sei stanco, hai dormito male o ti stai ammalando."
        case .battito: "La media di tutte le letture della giornata."
        case .passi: "I passi della giornata."
        case .energia: "L'energia spesa muovendoti, senza il metabolismo di base."
        case .esercizio: "I minuti a un ritmo almeno moderato."
        case .distanza: "La distanza fatta camminando e correndo."
        case .respiro: "Quante volte respiri in un minuto mentre dormi. Di solito è stabilissimo: se sale, il corpo sta lavorando."
        case .ossigeno: "La saturazione dell'ossigeno nel sangue."
        case .temperatura: "La temperatura del corpo."
        case .polso: "La temperatura della pelle durante la notte."
        case .vo2: "Quanto ossigeno riesci a usare nello sforzo massimo. È uno dei numeri più legati alla longevità."
        case .peso: "Conta la tendenza, non il singolo giorno."
        case .grasso: "La percentuale di massa grassa della bilancia."
        case .sistolica, .diastolica: "La pressione misurata a riposo."
        case .acqua: "L'acqua che hai segnato oggi."
        case .caffeina: "La caffeina che hai segnato oggi."
        }
    }

    var oggetto: Oggetto {
        switch self {
        case .hrv, .polso, .temperatura: .mente
        case .riposo, .battito, .sistolica, .diastolica, .ossigeno: .cuore
        case .passi, .distanza, .esercizio: .attivita
        case .energia, .caffeina: .energia
        case .respiro, .acqua: .ambiente
        case .vo2, .peso, .grasso: .corpo
        }
    }

    func testo(_ valore: Double?) -> String { valore.map { Formati.numero($0, decimali: decimali) } ?? "-" }
}

/// Le icone tridimensionali di Gaal.
enum Oggetto: String, Codable, Sendable {
    case attivita = "object.activity"
    case corpo = "object.body"
    case energia = "object.energy"
    case ambiente = "object.environment"
    case natura = "object.gut"
    case cuore = "object.heart"
    case mente = "object.mind"
    case sonno = "object.sleep"
}

/// I cinque punteggi, tutti su 100.
enum Punteggio: String, CaseIterable, Codable, Identifiable, Sendable, Hashable {
    case sforzo, recupero, sonno, energia, stress

    var id: String { rawValue }

    var nome: String {
        switch self {
        case .sforzo: "Sforzo"
        case .recupero: "Recupero"
        case .sonno: "Sonno"
        case .energia: "Energia"
        case .stress: "Stress"
        }
    }

    var oggetto: Oggetto {
        switch self {
        case .sforzo: .attivita
        case .recupero: .cuore
        case .sonno: .sonno
        case .energia: .energia
        case .stress: .mente
        }
    }
}

struct Punto: Codable, Hashable, Identifiable, Sendable {
    var ora: Date
    var valore: Double
    var id: Date { ora }
}

struct Allenamento: Codable, Hashable, Identifiable, Sendable {
    var id: String
    var nome: String
    var simbolo: String
    var inizio: Date
    var fine: Date
    var minuti: Double
    var kcal: Double?
    var km: Double?
    var fc: Double?
    var fcMax: Double?
    var fonte: String
    /// Corsa, bici, camminata: conta come cardio nel carico anche senza battito.
    var cardio: Bool
    var carico: Double
    /// L'altra app che ha registrato la stessa seduta, scartata per non contarla due volte.
    var anche: String?

    var corsa: Bool { simbolo.hasPrefix("figure.run") }

    /// Da dove viene, come si legge sotto ogni attività. In Salute il Garmin si chiama solo "Connect".
    var daDove: String {
        func nome(_ f: String) -> String { f.lowercased() == "connect" ? "Garmin Connect" : f }
        return anche.map { "\(nome(fonte)), anche in \(nome($0))" } ?? nome(fonte)
    }

    /// Minuti al chilometro, solo dove ha senso.
    var passo: String? {
        guard cardio, let km, km > 0.3, simbolo.contains("run") || simbolo.contains("walk") || simbolo.contains("hiking") else { return nil }
        let secondi = Int((minuti * 60 / km).rounded())
        return String(format: "%d:%02d /km", secondi / 60, secondi % 60)
    }
}

struct Notte: Codable, Hashable, Sendable {
    struct Fase: Codable, Hashable, Identifiable, Sendable {
        enum Stadio: String, Codable, CaseIterable, Sendable {
            case sveglio = "awake", rem, leggero = "core", profondo = "deep"
            var nome: String {
                switch self {
                case .sveglio: "Sveglio"
                case .rem: "REM"
                case .leggero: "Leggero"
                case .profondo: "Profondo"
                }
            }
        }

        var stadio: Stadio
        var inizio: Date
        var fine: Date
        var id: Date { inizio }
        var ore: Double { fine.timeIntervalSince(inizio) / 3600 }
    }

    struct Parte: Codable, Hashable, Identifiable, Sendable {
        var tipo: String
        var punti: Double
        var quota: Double
        var id: String { tipo }

        var nome: String {
            switch tipo {
            case "duration": "Tempo dormito"
            case "efficiency": "Efficienza"
            case "deep": "Sonno profondo"
            case "rem": "Sonno REM"
            case "continuity": "Continuità"
            case "dip": "Calo del battito"
            default: tipo
            }
        }
    }

    var inizio: Date
    var fine: Date
    var fasi: [Fase]
    var parti: [Parte]
    var dormite: Double
    var bisogno: Double
    var debito: Double?
    var battito: [Punto]
    var battitoMedio: Double?
    var battitoMinimo: Double?
    /// Quanto è sceso il battito rispetto al riposo, in percento.
    var calo: Double?

    var aLetto: Double { max(0, fine.timeIntervalSince(inizio) / 3600) }
    var efficienza: Double? { aLetto > 0 ? min(100, dormite / aLetto * 100) : nil }
    func ore(_ stadio: Fase.Stadio) -> Double { fasi.filter { $0.stadio == stadio }.reduce(0) { $0 + $1.ore } }
    var risvegli: Int { fasi.dropFirst().dropLast().filter { $0.stadio == .sveglio && $0.ore * 60 >= 2 }.count }
}

/// Una voce che ha alzato o abbassato il recupero.
struct Termine: Codable, Hashable, Identifiable, Sendable {
    var tipo: String
    var punti: Double
    var valore: Double?
    var base: Double?
    var id: String { tipo }

    var nome: String {
        switch tipo {
        case "hrv": "HRV"
        case "rhr": "Battito a riposo"
        case "sleep": "Sonno"
        default: "Riposo di ieri"
        }
    }

    var dettaglio: String {
        switch tipo {
        case "hrv": "\(Metrica.hrv.testo(valore)) ms, di solito \(Metrica.hrv.testo(base))"
        case "rhr": "\(Metrica.riposo.testo(valore)) bpm, di solito \(Metrica.riposo.testo(base))"
        case "sleep": "Punteggio \(Metrica.passi.testo(valore))"
        default: "Quanto hai caricato il giorno prima"
        }
    }
}

/// Una misura della notte contro la sua fascia abituale.
struct Parametro: Codable, Hashable, Identifiable, Sendable {
    enum Posizione { case sotto, dentro, sopra }

    var metrica: Metrica
    var valore: Double?
    var basso: Double?
    var alto: Double?
    var id: String { metrica.rawValue }

    var posizione: Posizione? {
        guard let valore, let basso, let alto else { return nil }
        if valore < basso { return .sotto }
        return valore > alto ? .sopra : .dentro
    }

    /// Dove cade il valore su una riga che ha la fascia nel terzo centrale.
    var frazione: Double? {
        guard let valore, let basso, let alto else { return nil }
        let ampiezza = max(alto - basso, 0.001)
        return min(1, max(0, (valore - (basso - ampiezza)) / (ampiezza * 3)))
    }

    /// La fascia abituale: media più o meno una volta e mezza lo scarto. Con
    /// meno di cinque giorni non c'è.
    static func fascia(_ prima: [Double?], margine: Double) -> (Double, Double)? {
        let valori = prima.compactMap { $0 }
        guard valori.count >= 5 else { return nil }
        let media = valori.reduce(0, +) / Double(valori.count)
        let varianza = valori.map { ($0 - media) * ($0 - media) }.reduce(0, +) / Double(valori.count - 1)
        let raggio = max(margine, 1.5 * varianza.squareRoot())
        return (media - raggio, media + raggio)
    }
}

/// Quanto il corpo regge oggi, con le soglie di Whoop.
enum Livello: String, Codable, Sendable {
    case impara, recupera, misura, spingi

    init(_ recupero: Int?) {
        switch recupero {
        case nil: self = .impara
        case .some(..<34): self = .recupera
        case .some(..<67): self = .misura
        default: self = .spingi
        }
    }

    var titolo: String {
        switch self {
        case .impara: "Recupero non misurato"
        case .recupera: "Oggi recupera"
        case .misura: "Allenati con misura"
        case .spingi: "Oggi puoi spingere"
        }
    }
}

/// Le ore giuste della giornata, dal ritmo delle ultime notti.
struct Ritmo: Codable, Hashable, Sendable {
    var letto: Double
    var sveglia: Double
    var ultimoCaffe: Double
    var picco: Double?
    var allenamentoDa: Double?
    var allenamentoA: Double?
}

/// Un giorno intero, pronto da mostrare e da dare a Claude.
struct Giornata: Codable, Hashable, Sendable {
    var giorno: Date
    var calcolata: Date
    var sforzo: Int?
    var recupero: Int?
    var sonno: Int?
    var energia: Int?
    var stress: Int?
    var obiettivoDa: Int?
    var obiettivoA: Int?
    /// Notti lette finora: sotto le sette i punteggi si stanno ancora tarando.
    var notti: Int
    var termini: [Termine]
    var notte: Notte?
    var bisognoStanotte: Double
    var curvaEnergia: [Punto]
    var curvaStress: [Punto]
    var battito: [Punto]
    /// Secondi in ogni zona di battito, dalla 0 alla 5.
    var zone: [Double]
    var parametri: [Parametro]
    var valori: [String: Double]
    var allenamenti: [Allenamento]
    var ritmo: Ritmo?
    /// Lo stress medio da sveglio e fermo, e quello nel sonno.
    var stressVeglia: Int?
    var stressSonno: Int?
    /// Senza la notte l'obiettivo di sforzo viene dal carico delle ultime settimane.
    var obiettivoStimato = false

    static let nottiPerTarare = 7

    var livello: Livello { Livello(recupero) }
    /// Il giudizio del momento: chi ha già dato oltre l'obiettivo non deve leggere che può spingere.
    var titolo: String {
        guard livello == .misura || livello == .spingi, let a = obiettivoA, let sforzo, sforzo > a else { return livello.titolo }
        return "Per oggi basta così"
    }
    var inTaratura: Bool { notti < Self.nottiPerTarare }
    var vuota: Bool { sforzo == nil && recupero == nil && sonno == nil && valori.isEmpty }
    func valore(_ m: Metrica) -> Double? { valori[m.rawValue] }

    func punteggio(_ p: Punteggio) -> Int? {
        switch p {
        case .sforzo: sforzo
        case .recupero: recupero
        case .sonno: sonno
        case .energia: energia
        case .stress: stress
        }
    }

    /// Quanto si è caricata la riserva di energia da quando sei andato a letto, e quanto ne hai spesa.
    var carica: FotoWidget.Carica? {
        guard energia != nil, curvaEnergia.count > 1 else { return nil }
        let v = curvaEnergia.map(\.valore)
        var su = 0.0, giu = 0.0, ultima = v[0]
        for (prima, dopo) in zip(v, v.dropFirst()) {
            let d = dopo - prima
            if d > 0 { su += d } else { giu -= d }
            // Anche un pisolino ricarica: conta l'ultima volta che è salita davvero.
            if d > 0.5 { ultima = dopo }
        }
        return FotoWidget.Carica(ultima: Int(ultima.rounded()), ricaricato: Int(su.rounded()), consumato: Int(giu.rounded()))
    }

    /// Quanta energia c'era a quell'ora.
    func energia(alle ora: Date) -> Double? {
        guard let prima = curvaEnergia.first, let ultima = curvaEnergia.last else { return nil }
        if ora <= prima.ora { return prima.valore }
        if ora >= ultima.ora { return ultima.valore }
        guard let i = curvaEnergia.firstIndex(where: { $0.ora >= ora }), i > 0 else { return nil }
        let (a, b) = (curvaEnergia[i - 1], curvaEnergia[i]), tratto = b.ora.timeIntervalSince(a.ora)
        return tratto > 0 ? a.valore + (b.valore - a.valore) * ora.timeIntervalSince(a.ora) / tratto : b.valore
    }

    /// L'ultima volta che la riserva è salita, e a quanto è arrivata.
    var ultimaCarica: Punto? {
        guard let i = curvaEnergia.indices.dropFirst().last(where: { curvaEnergia[$0].valore - curvaEnergia[$0 - 1].valore > 0.5 }) else { return nil }
        return curvaEnergia[i]
    }

    /// L'ora a cui essere a letto: la sveglia abituale meno il sonno che
    /// serve, con un margine perché a letto non si dorme tutto il tempo.
    var aLettoEntro: Double? {
        guard let ritmo else { return nil }
        return Formati.dentro24(ritmo.sveglia + 24 - bisognoStanotte / 0.92)
    }

    /// Che cosa ha mosso il recupero, in una frase.
    var motivo: String {
        guard recupero != nil else {
            if notte == nil { return notti == 0 ? "Dormi con l'orologio: domattina trovi il primo recupero." : "Manca la notte appena passata, quindi oggi il recupero non c'è. Se hai dormito con l'orologio, apri \(Preferenze.appOrologio) per sincronizzarlo." }
            return "Manca il battito a riposo di oggi: arriva quando l'orologio si sincronizza."
        }
        let veri = termini.filter { $0.tipo != "rest" }
        guard let primo = veri.max(by: { abs($0.punti) < abs($1.punti) }), abs(primo.punti) >= 2 else {
            return "I tuoi valori sono vicini al solito."
        }
        switch primo.tipo {
        case "hrv":
            guard let v = primo.valore, let b = primo.base, b > 0 else { break }
            return "HRV del \(Int((abs(v / b - 1) * 100).rounded()))% \(v < b ? "sotto" : "sopra") la tua media."
        case "rhr":
            guard let v = primo.valore, let b = primo.base else { break }
            return "Battito a riposo \(Int(abs(v - b).rounded())) bpm \(v < b ? "sotto" : "sopra") la tua media."
        case "sleep":
            return primo.punti < 0 ? "Il sonno di stanotte ti ha frenato." : "Il sonno di stanotte ti ha aiutato."
        default: break
        }
        return "I tuoi valori sono vicini al solito."
    }

    var consiglioSforzo: String {
        guard let da = obiettivoDa, let a = obiettivoA else { return "L'obiettivo arriva con le prime due settimane di allenamenti." }
        guard let sforzo else { return "Obiettivo di oggi: da \(da) a \(a)." }
        if sforzo < da { return "Ti mancano \(da - sforzo) punti per entrare nell'obiettivo, da \(da) a \(a)." }
        if sforzo <= a { return "Sei nell'obiettivo, da \(da) a \(a): puoi fermarti qui." }
        return "Hai superato l'obiettivo di \(a): il resto della giornata è per recuperare."
    }
}

/// Lo storico: un valore al giorno, il più vecchio prima, l'ultimo è oggi.
struct Storico: Codable, Sendable {
    var giorni: [Date] = []
    var punteggi: [String: [Double?]] = [:]
    var metriche: [String: [Double?]] = [:]
    var dormite: [Double?] = []
    var bisogno: [Double?] = []
    var debito: [Double?] = []
    var rem: [Double?] = []
    var profondo: [Double?] = []
    /// L'ora di andare a letto, sopra 24 dopo mezzanotte.
    var letto: [Double?] = []
    var sveglia: [Double?] = []
    var carico: [Double] = []
    var allenamenti: [Allenamento] = []
    /// Visti solo dal Fitbit: non contano finché non arriva quello del Garmin.
    var attesi: [Allenamento]?
    var eta: Double?
    var maschio: Bool?
    var altezza: Double?
    /// Vero quando il VO2 max viene dalle corse e non dall'orologio.
    var vo2Stimato: Bool?
    var lungo: Lungo?

    /// Sette mesi di misure: l'età ha bisogno di medie lunghe.
    struct Lungo: Codable, Sendable {
        var giorni: [Date]
        var metriche: [String: [Double?]] = [:]
        var dormite: [Double?] = []
        /// Il centro della notte, in ore dalla mezzanotte.
        var meta: [Double?] = []
        /// Minuti di forza di ogni giorno.
        var forza: [Double] = []
    }

    func serie(_ p: Punteggio) -> [Double?] { punteggi[p.rawValue] ?? [] }
    func serie(_ m: Metrica) -> [Double?] { metriche[m.rawValue] ?? [] }
    func indice(_ giorno: Date) -> Int? { giorni.firstIndex { Calendar.current.isDate($0, inSameDayAs: giorno) } }

    /// La fascia abituale di una serie, senza contare l'ultimo giorno.
    static func fascia(_ serie: [Double?], margine: Double) -> (Double, Double)? {
        Parametro.fascia(Array(serie.dropLast().suffix(30)), margine: margine).map { (max(0, $0.0), $0.1) }
    }

    func punti(_ valori: [Double?], ultimi: Int) -> [Punto] {
        guard valori.count == giorni.count else { return [] }
        return zip(giorni, valori).suffix(ultimi).compactMap { giorno, v in v.map { Punto(ora: giorno, valore: $0) } }
    }

    func ultimo(_ m: Metrica) -> (valore: Double, giorno: Date)? {
        punti(serie(m), ultimi: giorni.count).last.map { ($0.valore, $0.ora) }
    }

    static func media(_ valori: [Double?]) -> Double? {
        let pieni = valori.compactMap { $0 }
        return pieni.isEmpty ? nil : pieni.reduce(0, +) / Double(pieni.count)
    }
}

enum Formati {
    /// Quello che scrive Claude, pronto per il grassetto in riga: titoli ed elenchi diventano righe normali.
    static func scritto(_ testo: String) -> String {
        testo.components(separatedBy: "\n").map { riga in
            let r = riga.trimmingCharacters(in: .whitespaces)
            var v = riga
            if let m = r.range(of: "^#{1,6} +", options: .regularExpression) { v = "**\(r[m.upperBound...].replacingOccurrences(of: "**", with: ""))**" }
            else if let m = r.range(of: "^[-*] +", options: .regularExpression) { v = "• \(r[m.upperBound...])" }
            // Mentre scrive il grassetto è aperto a metà: si chiude da solo.
            let segni = v.components(separatedBy: "**").count - 1
            return segni % 2 == 0 ? v : v.hasSuffix("**") ? String(v.dropLast(2)) : v.replacingOccurrences(of: " +$", with: "", options: .regularExpression) + "**"
        }.joined(separator: "\n")
    }

    static let it = Locale(identifier: "it_IT")

    static func numero(_ valore: Double, decimali: Int = 0) -> String {
        guard valore.isFinite else { return "-" }
        return valore.formatted(.number.precision(.fractionLength(decimali)).locale(it))
    }

    /// Il numero com'è stato scritto, senza arrotondarlo: una creatinina di 0,87 non è 0,9.
    static func esatto(_ valore: Double) -> String {
        guard valore.isFinite else { return "-" }
        return valore.formatted(.number.precision(.fractionLength(0...3)).grouping(.never).locale(it))
    }

    static func intero(_ valore: Int?) -> String { valore.map(String.init) ?? "-" }

    static func dentro24(_ ore: Double) -> Double {
        let r = ore.truncatingRemainder(dividingBy: 24)
        return r < 0 ? r + 24 : r
    }

    /// Un'ora dell'orologio, ai cinque minuti: 23,2 diventa 23:10.
    static func ora(_ ore: Double?) -> String {
        guard let ore, ore.isFinite else { return "-" }
        let minuti = (Int((dentro24(ore) * 12).rounded()) * 5) % 1440
        return String(format: "%02d:%02d", minuti / 60, minuti % 60)
    }

    static func ora(_ data: Date) -> String { data.formatted(.dateTime.hour(.twoDigits(amPM: .omitted)).minute(.twoDigits).locale(it)) }

    static func durata(_ ore: Double?) -> String {
        guard let ore, ore.isFinite else { return "-" }
        let minuti = Int((abs(ore) * 60).rounded())
        return minuti < 60 ? "\(minuti) min" : "\(minuti / 60) h \(String(format: "%02d", minuti % 60))"
    }

    static func giorno(_ data: Date) -> String {
        let c = Calendar.current
        if c.isDateInToday(data) { return "Oggi" }
        if c.isDateInYesterday(data) { return "Ieri" }
        return data.formatted(.dateTime.weekday(.wide).day().month(.wide).locale(it)).primaMaiuscola
    }

    static func breve(_ data: Date) -> String { data.formatted(.dateTime.day().month(.abbreviated).locale(it)) }

    /// "AAAA-MM-GG", la forma che usa Life.
    static func iso(_ data: Date) -> String {
        let p = Calendar.current.dateComponents([.year, .month, .day], from: data)
        return String(format: "%04d-%02d-%02d", p.year ?? 0, p.month ?? 0, p.day ?? 0)
    }

    static func daISO(_ testo: String) -> Date? {
        let p = testo.prefix(10).split(separator: "-").compactMap { Int($0) }
        guard p.count == 3 else { return nil }
        return Calendar.current.date(from: DateComponents(year: p[0], month: p[1], day: p[2]))
    }
}

extension String {
    var primaMaiuscola: String { prefix(1).uppercased() + dropFirst() }
}

/// Le scelte della persona, su questo telefono.
enum Preferenze {
    private static var d: UserDefaults { .standard }

    /// La frequenza massima scritta dalla persona. Nil: si stima dall'età.
    static var fcMassima: Double? {
        get {
            let v = d.double(forKey: "perf.fcMassima")
            return (120...230).contains(v) ? v : nil
        }
        set { d.set(newValue ?? 0, forKey: "perf.fcMassima") }
    }

    static var eta: Double? {
        get { let v = d.double(forKey: "perf.eta"); return v > 0 ? v : nil }
        set { d.set(newValue ?? 0, forKey: "perf.eta") }
    }

    /// L'età usata nell'ultimo calcolo, da Salute o scritta qui: serve alle pagine per avere le stesse zone.
    static var etaLetta: Double? {
        get { let v = d.double(forKey: "perf.etaLetta"); return v > 0 ? v : nil }
        set { d.set(newValue ?? 0, forKey: "perf.etaLetta") }
    }

    /// L'app dell'orologio che sta scrivendo in Salute: quella da aprire quando manca qualcosa.
    static var appOrologio: String {
        get { d.string(forKey: "perf.appOrologio") ?? "Garmin Connect" }
        set { d.set(newValue, forKey: "perf.appOrologio") }
    }

    static var saluteChiesta: Bool {
        get { d.bool(forKey: "perf.saluteChiesta") }
        set { d.set(newValue, forKey: "perf.saluteChiesta") }
    }

    /// Quelle scelte in Life, copiate qui per averle anche senza rete.
    static var fcMassimaLife: Double? {
        get { let v = d.double(forKey: "perf.fcMassimaLife"); return v > 0 ? v : nil }
        set { d.set(newValue ?? 0, forKey: "perf.fcMassimaLife") }
    }

    static var limitiLife: [Double]? {
        get { d.array(forKey: "perf.limitiLife") as? [Double] }
        set { d.set(newValue, forKey: "perf.limitiLife") }
    }

    /// Quella scritta qui, poi quella di Life, poi la stima dall'età.
    static func fcMassima(eta: Double?) -> Double { fcMassima ?? fcMassimaLife ?? SomaScoringEngine.maxHeartRate(ageYears: eta) }
}

/// Le cinque zone di battito. Se in Life ci sono le tue, valgono quelle: la zona 2 è una sola.
struct ZoneFC: Equatable, Sendable {
    /// Il battito da cui comincia ogni zona, dalla 1 alla 5.
    var inizio: [Double]

    init(massima: Double, limiti: [Double]? = Preferenze.limitiLife) {
        if let l = limiti, l.count == 4 {
            inizio = [min(massima * 0.5, l[0] - 1), l[0], l[1] + 1, l[2] + 1, l[3] + 1]
        } else {
            inizio = [0.5, 0.6, 0.7, 0.8, 0.9].map { (massima * $0).rounded() }
        }
    }

    static var tue: ZoneFC { ZoneFC(massima: Preferenze.fcMassima(eta: Preferenze.etaLetta)) }

    func zona(_ bpm: Double) -> Int { inizio.lastIndex { bpm >= $0 }.map { $0 + 1 } ?? 0 }

    func testo(_ z: Int) -> String {
        let n = inizio.map { Int($0.rounded()) }
        switch z {
        case 0: return "sotto \(n[0])"
        case 5: return "da \(n[4])"
        default: return "\(n[z - 1])-\(n[z] - 1)"
        }
    }
}

/// Un valore contro i trenta giorni prima.
enum Norma: Equatable, Sendable {
    case sotto, dentro, sopra

    var testo: String {
        switch self {
        case .sotto: "Sotto la norma"
        case .dentro: "Nella norma"
        case .sopra: "Sopra la norma"
        }
    }

    init?(_ valore: Double?, _ fascia: (Double, Double)?) {
        guard let valore, let fascia else { return nil }
        self = valore < fascia.0 ? .sotto : valore > fascia.1 ? .sopra : .dentro
    }

    /// Verde se va bene, arancione se va guardato. `su`: salire è un bene.
    func buono(su: Bool?) -> Bool {
        switch self {
        case .dentro: true
        case .sopra: su == true
        case .sotto: su == false
        }
    }
}
