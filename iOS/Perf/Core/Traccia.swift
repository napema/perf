import Foundation
import HealthKit
import HealthScoring

/// Un allenamento guardato da vicino: battito, chilometri, passo, cadenza e
/// potenza, solo se l'orologio li ha scritti in Salute.
struct Traccia: Sendable {
    struct Chilometro: Identifiable, Sendable {
        var id: Int
        var km: Double
        var secondi: Double
        var fc: Double?
        var passo: Double { secondi / max(0.001, km) }
    }

    struct RecuperoFC: Sendable {
        var da: Double
        var a: Double
        var calo: Double { max(0, da - a) }

        static let gradi = ["Mediocre", "Discreto", "Adeguato", "Ottimo", "Superiore"]
        var grado: Int { calo < 12 ? 0 : calo < 18 ? 1 : calo < 25 ? 2 : calo < 40 ? 3 : 4 }
    }

    var battito: [Punto] = []
    var minimo: Double?
    /// Secondi in ogni zona, dalla 0 alla 5.
    var zone: [Double] = []
    var chilometri: [Chilometro] = []
    /// Chilometri orari: sullo schermo diventano minuti al chilometro.
    var velocita: [Punto] = []
    var cadenza: [Punto] = []
    var cadenzaMedia: Double?
    var potenza: [Punto] = []
    var potenzaMedia: Double?
    var recupero: RecuperoFC?
    var percorso: Percorso?

    private static func recupero(_ a: Allenamento, _ fc: [ScoringTimedValue], dopo: [ScoringTimedValue]) -> RecuperoFC? {
        let ultimi = fc.filter { $0.start >= a.fine.addingTimeInterval(-30) }.map(\.value)
        let poi = dopo.filter { $0.start >= a.fine.addingTimeInterval(45) }.map(\.value)
        guard let da = ultimi.max(), let media = Motore.media(poi) else { return nil }
        return RecuperoFC(da: da, a: media)
    }

    /// Quanto è sceso il battito nel primo minuto dopo le ultime attività cardio, dalla più vecchia.
    static func recuperi(_ v: [Allenamento]) async -> [(quando: Date, valore: RecuperoFC)] {
        var esito: [(quando: Date, valore: RecuperoFC)] = []
        for a in v.filter(\.cardio).prefix(12) {
            let fc = await Salute.campioni(.battito, da: a.fine.addingTimeInterval(-40), a: a.fine.addingTimeInterval(80), di: Polso(a.fonte))
            if let r = recupero(a, fc, dopo: fc) { esito.append((a.inizio, r)) }
        }
        return esito.reversed()
    }

    static func leggi(_ a: Allenamento) async -> Traccia {
        async let cuore = Salute.campioni(.battito, da: a.inizio, a: a.fine, di: Polso(a.fonte))
        async let dopoLetto = Salute.campioni(.battito, da: a.fine, a: a.fine.addingTimeInterval(80), di: Polso(a.fonte))
        async let metri = Salute.dentro(a, HKQuantityType(.distanceWalkingRunning), .meter())
        async let passi = Salute.dentro(a, HKQuantityType(.stepCount), .count())
        async let watt = Salute.dentro(a, HKQuantityType(.runningPower), .watt())

        var t = Traccia()
        let fc = await cuore
        t.battito = Motore.sfoltisci(fc, minuti: a.minuti > 90 ? 1 : 0.25)
        t.minimo = fc.map(\.value).min()
        t.zone = Motore.zone(fc, fcMassima: Preferenze.fcMassima(eta: Preferenze.etaLetta))

        t.recupero = recupero(a, fc, dopo: await dopoLetto)

        t.percorso = await Percorso.leggi(a, battito: fc)

        let tratti = await metri
        if a.corsa || a.simbolo.contains("walk") || a.simbolo.contains("hiking"), let km = a.km {
            let totale = tratti.map(\.value).reduce(0, +)
            // Un solo pezzo lungo tutta la corsa dice la distanza, non il ritmo.
            if tratti.count >= max(6, Int(km * 4)), abs(totale / 1000 - km) < km * 0.12 {
                t.chilometri = chilometri(tratti, fc: fc, fine: a.fine)
                t.velocita = alMinuto(tratti, secondi: 30).map { Punto(ora: $0.ora, valore: $0.valore * 0.06) }.filter { $0.valore > 2 }
            }
        }
        let falcate = await passi
        if falcate.count >= 6 {
            t.cadenza = alMinuto(falcate, secondi: 60).filter { $0.valore > 60 }
            t.cadenzaMedia = a.minuti > 0 ? falcate.map(\.value).reduce(0, +) / a.minuti : nil
        }
        let w = await watt
        if w.count >= 6 {
            t.potenza = Motore.sfoltisci(w, minuti: 0.5)
            t.potenzaMedia = Motore.media(w.map(\.value))
        }
        return t
    }

    /// Quanto si accumula al minuto, a intervalli regolari. Un campione lungo si divide su tutto il suo tempo.
    private static func alMinuto(_ v: [ScoringTimedValue], secondi: Double) -> [Punto] {
        guard let inizio = v.first?.start, let fine = v.map(\.end).max(), fine > inizio else { return [] }
        let n = Int((fine.timeIntervalSince(inizio) / secondi).rounded(.up))
        guard n > 0, n < 5000 else { return [] }
        var somme = Array(repeating: 0.0, count: n)
        for c in v {
            let da = c.start.timeIntervalSince(inizio), a = max(da + 0.5, c.end.timeIntervalSince(inizio))
            for i in Int(da / secondi)...max(Int(da / secondi), min(n - 1, Int(a / secondi))) where i < n {
                let comune = min(a, Double(i + 1) * secondi) - max(da, Double(i) * secondi)
                if comune > 0 { somme[i] += c.value * comune / (a - da) }
            }
        }
        // L'ultimo pezzo è quasi sempre a metà: farebbe crollare la linea.
        return somme.dropLast(n > 2 ? 1 : 0).enumerated().map { i, x in
            Punto(ora: inizio.addingTimeInterval((Double(i) + 0.5) * secondi), valore: x * 60 / secondi)
        }
    }

    private static func chilometri(_ v: [ScoringTimedValue], fc: [ScoringTimedValue], fine: Date) -> [Chilometro] {
        guard var da = v.first?.start else { return [] }
        var esito: [Chilometro] = []
        var fatti = 0.0, traguardo = 1000.0
        func chiudi(_ quando: Date, _ metri: Double) {
            let cuore = fc.filter { $0.start >= da && $0.start < quando }.map(\.value)
            esito.append(Chilometro(id: esito.count + 1, km: metri / 1000, secondi: quando.timeIntervalSince(da), fc: Motore.media(cuore)))
            da = quando
        }
        for c in v {
            while c.value > 0, fatti + c.value >= traguardo {
                let quota = (traguardo - fatti) / c.value
                chiudi(c.start.addingTimeInterval(c.end.timeIntervalSince(c.start) * quota), 1000)
                traguardo += 1000
            }
            fatti += c.value
        }
        let resto = fatti - (traguardo - 1000)
        if resto > 50 { chiudi(v.last?.end ?? fine, resto) }
        return esito
    }

    /// Dove lavora una corsa o una camminata. È una stima uguale per tutti, non una misura.
    static func muscoli(_ a: Allenamento) -> [(String, Double)] {
        if a.corsa { return [("Quadricipiti", 30), ("Glutei", 25), ("Polpacci", 20), ("Femorali", 15), ("Flessori dell'anca", 10)] }
        if a.simbolo.contains("hiking") { return [("Quadricipiti", 32), ("Glutei", 28), ("Polpacci", 22), ("Femorali", 12), ("Addome", 6)] }
        if a.simbolo.contains("walk") { return [("Polpacci", 30), ("Quadricipiti", 25), ("Glutei", 25), ("Femorali", 20)] }
        if a.simbolo.contains("cycle") { return [("Quadricipiti", 40), ("Glutei", 27), ("Femorali", 18), ("Polpacci", 15)] }
        return []
    }
}
