#if DEBUG
import Foundation
import HealthKit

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
        for t in scritti.map({ HKQuantityType($0) as HKSampleType }) + [HKCategoryType(.sleepAnalysis), HKObjectType.workoutType()] {
            _ = try? await n.deleteObjects(of: t, predicate: miei)
        }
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
        for i in stride(from: 0, to: tutti.count, by: 2000) { try await n.save(Array(tutti[i..<min(i + 2000, tutti.count)])) }
        if scenario == .unora { Task { await dopo() } }
    }

    /// Mentre l'app è aperta arriva un allenamento: nessuno tocca lo schermo.
    private static func dopo() async {
        try? await Task.sleep(for: .seconds(25))
        try? await allenamento(.tennis, Date().addingTimeInterval(-3000), minuti: 45, km: nil, bpm: 131)
    }

    static func allenamento(_ tipo: HKWorkoutActivityType, _ da: Date, minuti: Double, km: Double?, bpm: Double) async throws {
        let conf = HKWorkoutConfiguration()
        conf.activityType = tipo
        let b = HKWorkoutBuilder(healthStore: Salute.negozio, configuration: conf, device: nil), fine = min(Date(), da.addingTimeInterval(minuti * 60))
        try await b.beginCollection(at: da)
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
        try await b.addSamples(s)
        try await b.endCollection(at: fine)
        _ = try await b.finishWorkout()
    }
}
#endif
