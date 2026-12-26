//
//  FitbitDensityTests.swift
//  HealthScoringTests
//
//  A Fitbit writes a reading every few seconds where a Garmin writes one every
//  couple of minutes. The same day must score the same whichever band saw it,
//  and the denser one must not make the engine slow.
//

import Foundation
import Testing
@testable import HealthScoring

@Suite struct FitbitDensityTests {
    /// One day's heart rate as a smooth curve: a night near 50, a day near 75
    /// and an hour of running near 155.
    static func pulse(_ seconds: Double) -> Double {
        let hour = seconds / 3600
        if hour < 7 { return 50 + 2 * sin(hour * 3) }
        if hour >= 9, hour < 10 { return 155 + 5 * sin(hour * 20) }
        return 75 + 6 * sin(hour * 2)
    }

    static func inputs(every step: Double) -> ScoringInputs {
        var inputs = SomaScoringEngineTests.inputs()
        let today = inputs.calendar.startOfDay(for: inputs.now)
        let end = inputs.now.timeIntervalSince(today)
        inputs.intradayHeartRate = stride(from: 0, to: end, by: step).map {
            let at = today.addingTimeInterval($0)
            return ScoringTimedValue(start: at, end: at, value: pulse($0))
        }
        inputs.intradayActiveEnergy = stride(from: 7 * 3600, to: end, by: max(60, step)).map {
            let at = today.addingTimeInterval($0), length = max(60, step)
            return ScoringTimedValue(start: at, end: at.addingTimeInterval(length), value: length / 60 * (pulse($0) > 140 ? 11 : 1))
        }
        return inputs
    }

    static func last(_ series: [Double?]) -> Double { (series.last ?? nil) ?? -1 }

    @Test func densityDoesNotMoveTheScores() {
        let sparse = SomaScoringEngine.compute(Self.inputs(every: 120))
        for step in [5.0, 15, 60] {
            let dense = SomaScoringEngine.compute(Self.inputs(every: step))
            #expect(abs(Self.last(dense.strain) - Self.last(sparse.strain)) <= 2, "strain at \(step) s")
            #expect(abs(Self.last(dense.stress) - Self.last(sparse.stress)) <= 2, "stress at \(step) s")
            #expect(abs((dense.recoveryToday?.score ?? -1) - (sparse.recoveryToday?.score ?? -1)) <= 1, "recovery at \(step) s")
            #expect(abs((dense.energyToday?.current ?? -1) - (sparse.energyToday?.current ?? -1)) <= 2, "energy at \(step) s")
        }
    }

    @Test func aDayOfDenseReadingsIsFast() {
        let inputs = Self.inputs(every: 5)
        let started = ContinuousClock.now
        _ = SomaScoringEngine.compute(inputs)
        #expect(ContinuousClock.now - started < .seconds(5))
    }

    /// The first nights with a new band: no HRV before, a few nights after.
    @Test func aNewBandStartsItsOwnBaseline() {
        for nights in [1, 3, 5, 14] {
            var inputs = SomaScoringEngineTests.inputs()
            let days = inputs.heartRateVariability.count
            inputs.heartRateVariability = (0..<days).map { $0 >= days - nights ? 62 : nil }
            inputs.lastNightVariability = 62
            let result = SomaScoringEngine.compute(inputs)
            let recovery = result.recoveryToday?.score ?? -1
            #expect(recovery >= 0 && recovery <= 100)
            // A steady value is neither good nor bad news: it must not swing the score.
            var without = inputs
            without.heartRateVariability = Array(repeating: nil, count: days)
            without.lastNightVariability = nil
            let plain = SomaScoringEngine.compute(without).recoveryToday?.score ?? -1
            #expect(abs(recovery - plain) <= 15, "\(nights) nights: \(recovery) against \(plain)")
        }
    }
}
