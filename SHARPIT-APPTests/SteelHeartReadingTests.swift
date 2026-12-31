import Foundation
import Testing
@testable import Sharpit

@Suite("What a session's heart says")
struct SteelHeartReadingTests {
    private func samples(every step: Double = 5, until end: Double = 600, _ beats: (Double) -> Double?) -> [V1ActivityStreamSample] {
        stride(from: 0, through: end, by: step).map { .init(t: $0, d: 0, alt: nil, hr: beats($0), watts: nil, cadence: nil, speed: nil) }
    }

    private func zones(_ seconds: [Double]) -> [V1ActivityAnalysis.Zone] {
        seconds.enumerated().map { .init(id: "Z\($0 + 1)", label: "", shortLabel: "", seconds: $1, percent: 0) }
    }

    @Test("The best minute of recovery is the one where the heart fell the most")
    func theBestMinuteIsFound() throws {
        // 160 for five minutes, then 45 beats lost over a minute, and flat.
        let recovery = try #require(SteelHeartRecovery.best(in: samples { $0 < 300 ? 160 : max(115, 160 - ($0 - 300) * 0.75) }))
        #expect(abs(recovery.start - 300) <= 5 && abs(recovery.drop - 45) <= 2)
        #expect(recovery.from <= 160 && recovery.to >= 115 && recovery.beats.count == 13)
    }

    @Test("A steady heart, a missing one or one read too rarely has no recovery")
    func noRecoveryIsInvented() {
        #expect(SteelHeartRecovery.best(in: samples { 140 + 3 * sin($0) }) == nil)
        #expect(SteelHeartRecovery.best(in: samples { _ in nil }) == nil)
        #expect(SteelHeartRecovery.best(in: []) == nil)
        #expect(SteelHeartRecovery.best(in: samples(every: 40, until: 4_000) { $0 < 2_000 ? 160 : 110 }) == nil)
        // The recording stops before a minute is over.
        #expect(SteelHeartRecovery.best(in: samples(until: 55) { 160 - $0 }) == nil)
    }

    @Test("One wrong beat of the watch is no effort")
    func aSpikeIsNotAnEffort() {
        #expect(SteelHeartRecovery.best(in: samples { $0 == 300 ? 165 : 140 }) == nil)
    }

    @Test("The lowest and the highest leave a missing beat out")
    func thePulseIsBounded() throws {
        let pulse = try #require(SteelPulse(samples { $0 == 0 ? 0 : 100 + $0 / 10 }))
        #expect(pulse.low == 100.5 && pulse.high == 160)
        #expect(SteelPulse([]) == nil)
    }

    @Test("An effort is named by the hardest zone that held a fifth of the session")
    func theEffortIsNamed() throws {
        // The athlete's swim of 2026-12-30: 1:43, 9:55, 27:27, 3:10, nothing.
        let swim = try #require(SteelEffortReading(zones([103, 595, 1_647, 190, 0])))
        #expect(swim.level == 2 && swim.zone == 3 && swim.name == "Effort modéré" && swim.why == "72 % du temps en zone 3 ou plus")
        let intervals = try #require(SteelEffortReading(zones([600, 1_200, 600, 0, 1_200])))
        #expect(intervals.name == "Effort maximal")
        let walk = try #require(SteelEffortReading(zones([3_600, 0, 0, 0, 0])))
        #expect(walk.level == 0 && walk.name == "Effort très facile" && walk.why == "Presque tout en zone 1")
        #expect(SteelEffortReading(zones([0, 0, 0, 0, 0])) == nil && SteelEffortReading([]) == nil)
        // Seven zones of power are named on the same five words.
        #expect(SteelEffortReading(zones([0, 0, 0, 0, 0, 0, 60]))?.level == 4)
    }

    @Test("The muscles' portions are read out of a hundred, the hardest first")
    func theMusclesAreShared() {
        for sport in [V1ActivityType.run, .bike, .swim, .hike] {
            let portions = SteelMuscleLoad.portions(of: SteelMuscleLoad.of(sport))
            #expect(abs(portions.reduce(0) { $0 + $1.percent } - 100) <= 2)
            #expect(portions.map(\.percent) == portions.map(\.percent).sorted(by: >))
            // The more is asked, the warmer, and the hardest as warm as a spent muscle.
            #expect(portions.map(\.freshness) == portions.map(\.freshness).sorted() && portions.first?.freshness == 35)
        }
        #expect(SteelMuscleLoad.portions(of: []).isEmpty)
    }
}
