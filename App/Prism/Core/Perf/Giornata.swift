//
//  Giornata.swift
//  Prism
//

import Foundation
import HealthScoring

/// La giornata di Perf: che cosa dicono i punteggi, in parole e in numeri
/// pronti da mostrare. Solo conti, niente schermo: così si prova da sola e la
/// stessa risposta arriva alla pagina e a Claude.
///
/// Un dato che manca resta nil, mai zero.
nonisolated struct Giornata: Equatable, Sendable {
    /// Quanto il corpo regge oggi, con le soglie di Whoop.
    enum Livello: Equatable, Sendable {
        case impara
        case recupera
        case misura
        case spingi

        init(recupero: Int?) {
            switch recupero {
            case nil: self = .impara
            case .some(..<34): self = .recupera
            case .some(..<67): self = .misura
            default: self = .spingi
            }
        }

        var titolo: String {
            switch self {
            case .impara: "Sto imparando i tuoi valori"
            case .recupera: "Oggi recupera"
            case .misura: "Allenati con misura"
            case .spingi: "Oggi puoi spingere"
            }
        }
    }

    /// Un parametro della notte contro la sua fascia abituale.
    struct Parametro: Equatable, Sendable, Identifiable {
        enum Tipo: String, Sendable, CaseIterable {
            case hrv, riposo, respiro, temperatura, ossigeno

            var nome: String {
                switch self {
                case .hrv: "HRV"
                case .riposo: "Battito a riposo"
                case .respiro: "Respiro"
                case .temperatura: "Temperatura"
                case .ossigeno: "Ossigeno"
                }
            }

            var unita: String {
                switch self {
                case .hrv: "ms"
                case .riposo: "bpm"
                case .respiro: "al min"
                case .temperatura: "°C"
                case .ossigeno: "%"
                }
            }

            var decimali: Int {
                switch self {
                case .hrv, .riposo, .ossigeno: 0
                case .respiro, .temperatura: 1
                }
            }
        }

        enum Posizione: Equatable, Sendable { case sotto, dentro, sopra }

        var id: Tipo { tipo }
        var tipo: Tipo
        var valore: Double?
        var fascia: ClosedRange<Double>?

        var posizione: Posizione? {
            guard let valore, let fascia else { return nil }
            if valore < fascia.lowerBound { return .sotto }
            return valore > fascia.upperBound ? .sopra : .dentro
        }

        /// Dove cade il valore su una riga che ha la fascia nel terzo centrale.
        var frazione: Double? {
            guard let valore, let fascia else { return nil }
            let ampiezza = max(fascia.upperBound - fascia.lowerBound, 0.001)
            return min(1, max(0, (valore - (fascia.lowerBound - ampiezza)) / (ampiezza * 3)))
        }

        var testo: String? { valore.map { Giornata.numero($0, decimali: tipo.decimali) } }
    }

    struct Stasera: Equatable, Sendable {
        /// L'ora a cui essere a letto, sulle 24 ore.
        var letto: String
        var sveglia: String
        var bisogno: String
    }

    var recupero: Int?
    var sonno: Int?
    var sforzo: Int?
    var stress: Int?
    var energia: Int?
    var obiettivo: ClosedRange<Int>?
    var livello: Livello
    var motivo: String
    var consiglioSforzo: String
    var parametri: [Parametro]
    var stasera: Stasera?
    var debito: Double?
    /// Ultimi sette giorni, il più vecchio prima.
    var settimanaRecupero: [Double?]
    var settimanaSforzo: [Double?]

    init(scores: SomaScores?, inputs: ScoreDetailInputs?) {
        recupero = scores?.recovery
        sonno = scores?.sleep
        sforzo = scores?.strain
        stress = scores?.stress
        energia = scores?.energy
        obiettivo = scores?.recovery == nil ? nil : scores?.strainTarget
        livello = Livello(recupero: scores?.recovery)
        motivo = Self.motivo(scores)
        consiglioSforzo = Self.consiglio(sforzo: scores?.strain, obiettivo: obiettivo)
        parametri = Self.parametri(inputs)
        stasera = Self.stasera(scores)
        debito = scores?.sleepDebtHours
        settimanaRecupero = Array((scores?.recoverySeries ?? []).suffix(7))
        settimanaSforzo = Array((scores?.strainSeries ?? []).suffix(7))
    }

    /// Quanti parametri hanno una fascia, e quanti ci stanno dentro.
    var parametriInFascia: (dentro: Int, letti: Int) {
        let letti = parametri.compactMap(\.posizione)
        return (letti.filter { $0 == .dentro }.count, letti.count)
    }

    // MARK: - Le parole

    static func motivo(_ scores: SomaScores?) -> String {
        guard let scores else { return "Leggo i dati di Salute." }
        guard scores.recovery != nil else {
            let notti = scores.nightsRecorded
            let minimo = SomaScores.minimumNights
            if notti >= minimo { return "Manca la notte appena passata: indossa il bracciale anche mentre dormi." }
            return notti == 0
                ? "Servono \(minimo) notti con il bracciale per il primo recupero. Per ora non ne vedo nessuna."
                : "Servono \(minimo) notti con il bracciale per il primo recupero. Ne ho \(notti)."
        }
        let termini = scores.recoveryTerms.filter { $0.kind != .rest }
        guard let primo = termini.max(by: { abs($0.points) < abs($1.points) }), abs(primo.points) >= 2,
              let frase = frase(primo) else { return "I tuoi valori sono vicini al solito." }
        return frase
    }

    private static func frase(_ termine: SomaScores.RecoveryTerm) -> String? {
        guard let valore = termine.value else { return nil }
        switch termine.kind {
        case .hrv:
            guard let base = termine.baseline, base > 0 else { return nil }
            let percento = Int((abs(valore / base - 1) * 100).rounded())
            return "HRV del \(percento)% \(valore < base ? "sotto" : "sopra") la tua media."
        case .rhr:
            guard let base = termine.baseline else { return nil }
            let differenza = Int(abs(valore - base).rounded())
            guard differenza > 0 else { return nil }
            return "Battito a riposo \(differenza) bpm \(valore < base ? "sotto" : "sopra") la tua media."
        case .sleep:
            return termine.points < 0 ? "Il sonno di stanotte ti ha frenato." : "Il sonno di stanotte ti ha aiutato."
        case .rest:
            return nil
        }
    }

    static func consiglio(sforzo: Int?, obiettivo: ClosedRange<Int>?) -> String {
        guard let obiettivo else { return "L'obiettivo arriva con il primo recupero." }
        guard let sforzo else { return "Nessun movimento letto per ora." }
        if sforzo < obiettivo.lowerBound { return "Ti mancano \(obiettivo.lowerBound - sforzo) punti per entrare nell'obiettivo." }
        if sforzo <= obiettivo.upperBound { return "Sei nell'obiettivo: puoi fermarti qui." }
        return "Hai superato l'obiettivo: il resto della giornata è per recuperare."
    }

    // MARK: - I conti

    static func parametri(_ inputs: ScoreDetailInputs?) -> [Parametro] {
        let ossigeno = inputs?.lastNightVitals.oxygen.map(\.value) ?? []
        return [
            Parametro(tipo: .hrv, valore: inputs?.hrv.last ?? nil, fascia: fascia(inputs?.hrv ?? [], minimo: 4)),
            Parametro(tipo: .riposo, valore: inputs?.resting.last ?? nil, fascia: fascia(inputs?.resting ?? [], minimo: 2)),
            Parametro(tipo: .respiro, valore: inputs?.respiratory.last ?? nil, fascia: fascia(inputs?.respiratory ?? [], minimo: 0.5)),
            Parametro(tipo: .temperatura, valore: inputs?.wristTemperature.last ?? nil,
                      fascia: fascia(inputs?.wristTemperature ?? [], minimo: 0.2)),
            Parametro(tipo: .ossigeno, valore: ossigeno.isEmpty ? nil : ossigeno.reduce(0, +) / Double(ossigeno.count), fascia: nil),
        ]
    }

    /// La fascia abituale: media più o meno una volta e mezza lo scarto dei
    /// giorni prima di oggi. Con meno di cinque giorni non c'è.
    static func fascia(_ serie: [Double?], minimo: Double) -> ClosedRange<Double>? {
        let prima = serie.dropLast().compactMap { $0 }
        guard prima.count >= 5 else { return nil }
        let media = prima.reduce(0, +) / Double(prima.count)
        let varianza = prima.map { ($0 - media) * ($0 - media) }.reduce(0, +) / Double(prima.count - 1)
        let raggio = max(minimo, 1.5 * varianza.squareRoot())
        return (media - raggio)...(media + raggio)
    }

    /// Quando andare a letto: la sveglia abituale meno il sonno che serve, con
    /// un margine perché a letto non si dorme tutto il tempo.
    static func stasera(_ scores: SomaScores?) -> Stasera? {
        guard let scores else { return nil }
        let sveglie = scores.detail.wakeHour.suffix(14).compactMap { $0 }.sorted()
        guard sveglie.count >= 3 else { return nil }
        let sveglia = sveglie[sveglie.count / 2]
        let letto = sveglia + 24 - scores.sleepNeedHours / 0.92
        return Stasera(letto: ora(letto), sveglia: ora(sveglia), bisogno: durata(scores.sleepNeedHours))
    }

    // MARK: - I formati

    /// Un'ora dell'orologio, ai cinque minuti: 23.2 diventa 23:10.
    static func ora(_ ore: Double) -> String {
        let minuti = ((Int((ore * 60 / 5).rounded()) * 5) % 1440 + 1440) % 1440
        return String(format: "%02d:%02d", minuti / 60, minuti % 60)
    }

    static func durata(_ ore: Double) -> String {
        let minuti = Int((ore * 60).rounded())
        return "\(minuti / 60) h \(String(format: "%02d", minuti % 60))"
    }

    static func numero(_ valore: Double, decimali: Int) -> String {
        String(format: "%.\(decimali)f", valore).replacingOccurrences(of: ".", with: ",")
    }
}

/// La frequenza cardiaca massima scelta dalla persona. Vale al posto della
/// stima dall'età, ovunque ci siano zone o carico. Resta su questo telefono.
nonisolated enum FrequenzaMassima {
    static let chiave = "perf.fcMassima"
    static let ammesse = 120.0...230.0

    /// Nil finché la persona non l'ha scritta.
    static func scelta(_ defaults: UserDefaults = .standard) -> Double? {
        let valore = defaults.double(forKey: chiave)
        return ammesse.contains(valore) ? valore : nil
    }

    static func per(eta: Double?) -> Double {
        scelta() ?? SomaScoringEngine.maxHeartRate(ageYears: eta)
    }
}
