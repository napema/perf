#if DEBUG
import Foundation
import HealthKit
import HealthScoring
import os
import SwiftUI

/// Solo nelle prove automatiche: riempie la Salute del simulatore con giorni inventati. Nell'app installata non c'è.
/// Si accende con l'argomento `-prova` seguito dal nome dello scenario.
enum Prova {
    enum Scenario: String { case pieno, senzanotte, fermo, vuoto, unora, fitbit }

    static let scenario: Scenario? = {
        let a = ProcessInfo.processInfo.arguments
        guard let i = a.firstIndex(of: "-prova"), a.indices.contains(i + 1) else { return nil }
        return Scenario(rawValue: a[i + 1])
    }()
    static var attiva: Bool { scenario != nil }
    static let giorni = 70
    /// Effetti inventati, uno per ogni forma che la pagina deve saper mostrare.
    static let effetti: [Effetto]? = scenario != .pieno ? nil : {
        func s(_ v: Double, _ margine: Double, _ no: Double) -> Effetto.Scarto { .init(valore: v, margine: margine, mediaSi: no + v, mediaNo: no) }
        return [
            Effetto(id: "magnesio", nome: "Magnesio", simbolo: "pills.fill", recupero: s(9, 4, 62), sonno: s(6, 3, 74), hrv: s(7, 5, 64), riposo: s(-2.1, 1, 54), si: 24, no: 31),
            Effetto(id: "alcol", nome: "Alcol", simbolo: "wineglass.fill", recupero: s(-13, 5, 68), sonno: s(-8, 4, 79), hrv: s(-11, 6, 70), riposo: s(4.2, 1.5, 52), si: 8, no: 47),
            Effetto(id: UsoTelefono.chiaveAuto, nome: "Niente telefono prima di dormire", simbolo: "iphone.slash", gruppo: "Automatica", recupero: s(3, 6, 65), sonno: s(5, 3, 75), ore: s(0.6, 0.3, 6.9), profondo: s(4, 9, 61), si: 14, no: 20),
            Effetto(id: "caffe", nome: "Caffè dopo pranzo", simbolo: "cup.and.saucer.fill", recupero: s(-2, 7, 66), sonno: s(-1, 5, 77), si: 19, no: 26),
            Effetto(id: "life.sauna", nome: "Sauna", simbolo: "checkmark.seal.fill", gruppo: "Life", emoji: "🔥", daLife: true, si: 2, no: 9),
        ]
    }()
    /// Con `-salutefinta` i giorni inventati restano in memoria: il foglio dei permessi di Salute nel simulatore non è affidabile,
    /// e senza quello non si vedrebbe nessuna pagina. La Salute vera ha una prova sua.
    static let inMemoria = attiva && ProcessInfo.processInfo.arguments.contains("-salutefinta")

    /// Il simulatore non sempre ascolta chi gli chiede di essere scuro.
    static var aspetto: ColorScheme? {
        let a = ProcessInfo.processInfo.arguments
        return a.contains("-scura") ? .dark : a.contains("-chiara") ? .light : nil
    }

    /// Si accorge se le pagine smettono di rispondere, e per quanto: una prova lenta e un'app bloccata da fuori sembrano uguali.
    static func sorveglia() {
        guard attiva else { return }
        let vista = OSAllocatedUnfairLock(initialState: Date())
        let coda = DispatchSource.makeTimerSource(queue: DispatchQueue(label: "perf.prova"))
        coda.schedule(deadline: .now() + 1, repeating: 1)
        coda.setEventHandler {
            let da = Date().timeIntervalSince(vista.withLock { $0 })
            if da > 3 { Logger(subsystem: "perf.prova", category: "ferma").error("FERMA da \(Int(da), privacy: .public) secondi") }
            DispatchQueue.main.async { vista.withLock { $0 = Date() } }
        }
        coda.resume()
        sentinella = coda
    }
    nonisolated(unsafe) private static var sentinella: (any DispatchSourceTimer)?

    /// Un accesso finto: dall'altra parte c'è il server delle prove, non Life.
    static let sessione = Sessione(access: "prova", refresh: "prova", scade: 4_000_000_000, userId: "00000000-0000-4000-8000-000000000001", email: "prova@esempio.it")

    static let scritti: [HKQuantityTypeIdentifier] = [
        .heartRate, .restingHeartRate, .heartRateVariabilitySDNN, .stepCount, .activeEnergyBurned, .distanceWalkingRunning, .respiratoryRate, .oxygenSaturation, .bodyMass, .bodyFatPercentage,
    ]

    /// Sempre gli stessi numeri: una prova che cambia a ogni giro non prova niente.
    private struct Caso: RandomNumberGenerator {
        var s: UInt64
        mutating func next() -> UInt64 {
            s = s &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return s ^ (s >> 29)
        }
    }

    static func semina() async throws {
        guard let scenario else { return }
        let n = Salute.negozio, miei = HKQuery.predicateForObjects(from: .default())
        if !inMemoria { for t in scritti.map({ HKQuantityType($0) as HKSampleType }) + [HKCategoryType(.sleepAnalysis), HKObjectType.workoutType()] {
            _ = try? await n.deleteObjects(of: t, predicate: miei)
        } }
        guard scenario != .vuoto else { return }
        var g = Caso(s: 7), tutti: [HKSample] = []
        let c = Calendar.current, adesso = Date(), oggi = c.startOfDay(for: adesso)
        func caso(_ a: Double, _ b: Double) -> Double { Double.random(in: a...b, using: &g) }
        func metti(_ m: Metrica, _ v: Double, _ da: Date, _ a: Date? = nil) {
            let fine = min(a ?? da, adesso)
            guard da <= fine else { return }
            let q = HKQuantity(unit: Salute.unita(m), doubleValue: m == .ossigeno || m == .grasso ? v / 100 : v)
            tutti.append(HKQuantitySample(type: Salute.tipo(m), quantity: q, start: da, end: fine))
        }
        for i in (0..<giorni).reversed() {
            guard let giorno = c.date(byAdding: .day, value: -i, to: oggi) else { continue }
            if scenario == .fermo, i < 3 { continue }
            func ore(_ h: Double) -> Date { giorno.addingTimeInterval(h * 3600) }
            // La notte che finisce quella mattina. Se è ancora notte finisce venti minuti fa.
            var fine = ore(7 + caso(-0.4, 0.6))
            if fine > adesso { fine = adesso.addingTimeInterval(-1200) }
            var t = fine.addingTimeInterval(-caso(6.6, 8.4) * 3600)
            let inizio = t
            if !((scenario == .senzanotte || scenario == .fitbit) && i == 0) {
                let giro: [HKCategoryValueSleepAnalysis] = [.asleepCore, .asleepDeep, .asleepCore, .asleepREM, .awake]
                var k = 0
                while t < fine {
                    let v = giro[k % giro.count], durata = v == .awake ? caso(120, 420) : caso(1100, 2300), b = min(fine, t.addingTimeInterval(durata))
                    tutti.append(HKCategorySample(type: HKCategoryType(.sleepAnalysis), value: v.rawValue, start: t, end: b))
                    (t, k) = (b, k + 1)
                }
                metti(.riposo, (caso(49, 56)).rounded(), ore(7.2) > adesso ? adesso.addingTimeInterval(-600) : ore(7.2))
                metti(.respiro, caso(13.6, 15.1), fine.addingTimeInterval(-3600))
                metti(.ossigeno, caso(95, 98), fine.addingTimeInterval(-3000))
                // Con il Fitbit la HRV in Salute non c'è: deve arrivare da Google.
                let v = caso(52, 84)
                if scenario != .fitbit { metti(.hrv, v, fine.addingTimeInterval(-2400)) }
            }
            // Il battito: fitto negli ultimi giorni, rado prima.
            let passo = i < 6 ? 300.0 : 1800
            var x = max(inizio, giorno.addingTimeInterval(-7200))
            while x < min(adesso, ore(24)) {
                let h = x.timeIntervalSince(giorno) / 3600
                metti(.battito, (h < 7 ? caso(46, 56) : caso(58, 92)).rounded(), x)
                x = x.addingTimeInterval(passo)
            }
            for h in 8..<22 where ore(Double(h)) < adesso {
                metti(.passi, caso(120, 1300).rounded(), ore(Double(h)), ore(Double(h) + 0.9))
                metti(.energia, caso(12, 60), ore(Double(h)), ore(Double(h) + 0.9))
                metti(.distanza, caso(0.1, 0.9), ore(Double(h)), ore(Double(h) + 0.9))
            }
            if i % 4 == 0 { metti(.peso, 71 + Double(i) * 0.02 + caso(-0.3, 0.3), ore(7.6)) }
            if i % 9 == 0 { metti(.grasso, 15 + caso(-0.4, 0.4), ore(7.6)) }
            if i % 2 == 1 || i == 0, ore(9) < adesso {
                let corsa = i % 4 != 3, minuti = corsa ? caso(28, 55) : 60
                let da = i == 0 ? ore(8) : ore(17.5)
                try await allenamento(corsa ? .running : .traditionalStrengthTraining, da, minuti: minuti, km: corsa ? minuti / 5.4 : nil, bpm: corsa ? caso(142, 166) : 118)
            }
        }
        // Le ricevute di Salute sono lente a migliaia per volta.
        if inMemoria { await Memoria.s.metti(tutti) } else { for i in stride(from: 0, to: tutti.count, by: 2000) { try await n.save(Array(tutti[i..<min(i + 2000, tutti.count)])) } }
        if scenario == .unora { Task { await dopo() } }
    }

    /// Mentre l'app è aperta arriva un allenamento: nessuno tocca lo schermo.
    private static func dopo() async {
        try? await Task.sleep(for: .seconds(60))
        try? await allenamento(.tennis, Date().addingTimeInterval(-3000), minuti: 45, km: nil, bpm: 131)
    }

    static func allenamento(_ tipo: HKWorkoutActivityType, _ da: Date, minuti: Double, km: Double?, bpm: Double) async throws {
        let fine = min(Date(), da.addingTimeInterval(minuti * 60))
        var s: [HKSample] = [HKQuantitySample(type: Salute.tipo(.energia), quantity: HKQuantity(unit: .kilocalorie(), doubleValue: minuti * 9), start: da, end: fine)]
        var x = da, i = 0.0
        while x < fine {
            s.append(HKQuantitySample(type: Salute.tipo(.battito), quantity: HKQuantity(unit: Salute.unita(.battito), doubleValue: (bpm + 9 * sin(i / 6)).rounded()), start: x, end: x))
            if let km {
                let y = min(fine, x.addingTimeInterval(20))
                s.append(HKQuantitySample(type: Salute.tipo(.distanza), quantity: HKQuantity(unit: .meterUnit(with: .kilo), doubleValue: km * 20 / (minuti * 60)), start: x, end: y))
            }
            (x, i) = (x.addingTimeInterval(20), i + 1)
        }
        if inMemoria { await Memoria.s.metti(s, tipo, da, fine, km: km); return }
        let conf = HKWorkoutConfiguration()
        conf.activityType = tipo
        let b = HKWorkoutBuilder(healthStore: Salute.negozio, configuration: conf, device: nil)
        try await b.beginCollection(at: da)
        try await b.addSamples(s)
        try await b.endCollection(at: fine)
        _ = try await b.finishWorkout()
    }

    /// La Salute delle prove. Risponde come quella vera: un valore al giorno, le letture in ordine, gli allenamenti con i loro tratti.
    actor Memoria {
        static let s = Memoria()
        private var letture: [Metrica: [ScoringTimedValue]] = [:]
        private var sonni: [ScoringSleepSample] = [], sedute: [Allenamento] = [], tratti: [String: [ScoringTimedValue]] = [:]
        private var seminata: Task<Void, Never>?, piena = false
        private var alCambio: (@Sendable (String) async -> Void)?

        /// Alla riapertura i giorni si rifanno uguali: qui dentro non resta niente.
        func pronta() async {
            if seminata == nil { seminata = Task { try? await Prova.semina() } }
            await seminata?.value
            piena = true
        }

        func ascolta(_ f: @escaping @Sendable (String) async -> Void) { alCambio = f }
        private func avvisa(_ nome: String) { if piena, let alCambio { Task { await alCambio(nome) } } }

        func metti(_ campioni: [HKSample]) {
            let di = Dictionary(uniqueKeysWithValues: Metrica.allCases.map { (Salute.tipo($0), $0) })
            for c in campioni {
                if let q = c as? HKQuantitySample, let m = di[q.quantityType] {
                    let v = q.quantity.doubleValue(for: Salute.unita(m)) * (m == .ossigeno || m == .grasso ? 100 : 1)
                    letture[m, default: []].append(ScoringTimedValue(start: q.startDate, end: q.endDate, value: v))
                } else if let q = c as? HKCategorySample, let s = ScoringSleepSample(code: q.value, start: q.startDate, end: q.endDate, source: "it.life.app.perf") {
                    sonni.append(s)
                }
            }
            for m in letture.keys { letture[m]?.sort { $0.start < $1.start } }
        }

        func metti(_ campioni: [HKSample], _ tipo: HKWorkoutActivityType, _ da: Date, _ fine: Date, km: Double?) {
            metti(campioni)
            let id = String(format: "00000000-0000-4000-8000-%012d", Int(da.timeIntervalSince1970))
            let fc = (letture[.battito] ?? []).filter { $0.start >= da && $0.start < fine }.map(\.value)
            let media = fc.isEmpty ? nil : fc.reduce(0, +) / Double(fc.count), minuti = fine.timeIntervalSince(da) / 60
            let (nome, simbolo, cardio) = Salute.descrizione(tipo)
            sedute.append(Allenamento(
                id: id, nome: nome, simbolo: simbolo, inizio: da, fine: fine, minuti: minuti, kcal: minuti * 9, km: km, fc: media, fcMax: fc.max(), fonte: "Garmin Connect",
                cardio: cardio, carico: Carico.trimp(minuti: minuti, fc: media, fcMassima: Preferenze.fcMassima(eta: 30), cardio: cardio)))
            sedute.sort { $0.inizio < $1.inizio }
            if let km {
                let durata: Double = fine.timeIntervalSince(da), metri: Double = km * 1000 * 20 / durata
                tratti[id] = stride(from: 0.0, to: durata, by: 20.0).map { (t: Double) -> ScoringTimedValue in
                    let onda: Double = 1 + 0.12 * sin(t / 200)
                    return ScoringTimedValue(start: da.addingTimeInterval(t), end: min(fine, da.addingTimeInterval(t + 20)), value: metri * onda)
                }
            }
            avvisa("allenamenti")
        }

        func salva(_ m: Metrica, _ v: Double, _ quando: Date) {
            letture[m, default: []].append(ScoringTimedValue(start: quando, end: quando, value: v))
            avvisa(m.nome.lowercased())
        }

        func campioni(_ m: Metrica, _ da: Date, _ a: Date) async -> [ScoringTimedValue] {
            await pronta()
            return (letture[m] ?? []).filter { $0.end >= da && $0.start < a }
        }

        /// Metri e passi della seduta. I watt no: non tutti gli orologi li scrivono.
        func dentro(_ a: Allenamento, _ tipo: HKQuantityType) -> [ScoringTimedValue] {
            let metri = tratti[a.id] ?? []
            if tipo == HKQuantityType(.distanceWalkingRunning) { return metri }
            return tipo == HKQuantityType(.stepCount) ? metri.map { ScoringTimedValue(start: $0.start, end: $0.end, value: 55) } : []
        }

        func leggi(_ giorni: [Date], _ adesso: Date) async -> Lettura {
            await pronta()
            var l = Lettura(giorni: giorni)
            let c = Calendar.current, primo = giorni.first ?? adesso
            for m in Metrica.allCases {
                var somme: [Date: Double] = [:], quante: [Date: Double] = [:]
                for x in letture[m] ?? [] {
                    let g = c.startOfDay(for: x.start)
                    somme[g, default: 0] += x.value
                    quante[g, default: 0] += 1
                }
                l.metriche[m] = giorni.map { g in
                    guard let s = somme[g], let n = quante[g] else { return nil }
                    return m.somma ? s : s / n
                }
            }
            l.eta = 30
            l.maschio = true
            l.altezza = 1.78
            l.allenamenti = sedute.filter { $0.fine >= primo && $0.inizio <= adesso }
            l.sonno = sonni.filter { $0.end >= primo.addingTimeInterval(-Lettura.anticipo) && $0.start <= adesso }
            return l
        }

        func orologio() async -> Fonti.Orologio? {
            await pronta()
            return letture[.battito]?.last.map { Fonti.Orologio(app: "Garmin Connect", ultimo: $0.end) }
        }

        func ultimi() async -> [String: Date] {
            await pronta()
            let nomi: [String: Metrica] = ["Battito": .battito, "Battito a riposo": .riposo, "HRV": .hrv, "Passi": .passi, "Calorie attive": .energia, "Respiro": .respiro, "Ossigeno": .ossigeno, "Peso": .peso]
            var d = nomi.compactMapValues { letture[$0]?.last?.end }
            d["Allenamenti"] = sedute.last?.fine
            d["Sonno"] = sonni.last?.end
            return d
        }
    }

    /// Un giro intorno a un parco, inventato: serve a vedere la mappa.
    static func strada(_ a: Allenamento) -> [(lat: Double, lon: Double, quota: Double, ora: Date)] {
        guard a.corsa, a.km != nil else { return [] }
        let n = Int(a.minuti * 6)
        return (0...n).map { i in
            let t = Double(i) / Double(n)
            let g: Double = t * 4 * .pi
            let ondina: Double = 0.0004 * sin(5 * g)
            let lat: Double = 45.4720 + 0.0035 * sin(g) + ondina
            let lon: Double = 9.1770 + 0.0052 * cos(g)
            let quota: Double = 122 + 9 * sin(g / 2)
            return (lat: lat, lon: lon, quota: quota, ora: a.inizio.addingTimeInterval(a.minuti * 60 * t))
        }
    }
}
#endif
