import Foundation
import Testing
@testable import Sharpit

@Suite("The words of recovery and effort")
struct SteelBodyWordsTests {
    private func measure(_ key: String, last: Double, low: Double, high: Double, middle: Double? = nil) throws -> V1SleepMeasure {
        let middle = middle.map { ",\"middle\":\($0)" } ?? ""
        return try JSONDecoder().decode(V1SleepMeasure.self, from: Data("{\"key\":\"\(key)\",\"values\":[\(last)],\"usual\":{\"low\":\(low),\"high\":\(high)\(middle)}}".utf8))
    }

    /// A level every ten minutes: `from` until `start`, then up or down to `to` at `end`.
    private func battery(_ from: Int, _ to: Int, _ range: Range<Int>, until last: Int = 144) -> SteelBattery {
        SteelBattery(slots: (0..<144).map { slot in
            guard slot < last else { return nil }
            return slot < range.lowerBound ? from : slot >= range.upperBound ? to : from + (to - from) * (slot - range.lowerBound) / range.count
        })
    }

    @Test func onlyTheWrongSideHoldsBack() throws {
        #expect(SteelRecoveryWords.holdsBack(try measure("hrv", last: 50, low: 57, high: 79)))
        #expect(!SteelRecoveryWords.holdsBack(try measure("hrv", last: 90, low: 57, high: 79)))
        #expect(SteelRecoveryWords.holdsBack(try measure("restingHr", last: 60, low: 46, high: 52)))
        #expect(!SteelRecoveryWords.holdsBack(try measure("restingHr", last: 40, low: 46, high: 52)))
        #expect(!SteelRecoveryWords.holdsBack(try measure("steps", last: 1, low: 5_000, high: 9_000)))
    }

    @Test func aNightGivesBackFromBedToItsPeak() throws {
        let night = try #require(SteelRecoveryWords.recharge(battery(18, 65, 6..<50), bed: 23 * 60, wake: 8 * 60 + 20))
        #expect(night.from == 18 && night.to == 65 && night.peak == 50)
        // Nothing given back, or no night read: nothing is said.
        #expect(SteelRecoveryWords.recharge(battery(65, 18, 6..<50), bed: 0, wake: 500) == nil)
        #expect(SteelRecoveryWords.recharge(battery(18, 65, 6..<50), bed: 0, wake: nil) == nil)
        #expect(SteelRecoveryWords.recharge(SteelBattery(), bed: 0, wake: 500) == nil)
    }

    @Test func theEnergyIsSaidByItsEnds() {
        #expect(SteelEffortWords.drained(battery(65, 18, 50..<130)) == "65 au réveil, 18 le soir : tu as bien vidé la batterie.")
        #expect(SteelEffortWords.drained(battery(65, 40, 50..<80, until: 90))?.hasPrefix("65 au réveil, 40 à ") == true)
        #expect(SteelEffortWords.drained(SteelBattery()) == nil)
    }

    @Test func aDayIsHeldAgainstAnOrdinaryOne() throws {
        #expect(SteelEffortWords.beside(try measure("steps", last: 13_347, low: 4_000, high: 11_000, middle: 7_000)) == "presque deux fois plus que d’habitude")
        #expect(SteelEffortWords.beside(try measure("steps", last: 21_000, low: 4_000, high: 11_000, middle: 7_000)) == "3 fois plus que d’habitude")
    }

    @Test func theRampAndTheFreshnessSitInTheirGroove() {
        #expect([0.1, 0.4, 1.8, 3].map(SteelEffortWords.rampPlace) == [0, 0, 1, 1])
        #expect(SteelEffortWords.ramp(1) == "au bon rythme" && SteelEffortWords.ramp(1.5) == "tu montes vite" && SteelEffortWords.ramp(0.5) == "tu peux charger")
        #expect(SteelEffortWords.fresh(1) == "ni frais, ni fatigué" && SteelEffortWords.fresh(-20) == "tu es fatigué")
    }

    @Test func theDaysInTheZoneAreCounted() throws {
        let band = try JSONDecoder().decode(V1TodayTargetBand.self, from: Data(#"{"low":6,"high":11,"algorithmVersion":"1"}"#.utf8))
        #expect(SteelEffortWords.within([(7, band), (3, band), (11, band)])?.hasPrefix("Dans ta zone 2 jours sur 3.") == true)
        #expect(SteelEffortWords.within([(7, band), (3, band)]) == nil)
    }
}
