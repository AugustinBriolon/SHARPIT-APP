import Foundation
import Testing
@testable import Sharpit

@MainActor
@Suite("The words and drawings of Santé")
struct SteelHealthReadingTests {
    private func marker(_ key: V1HealthMarker.Key, _ value: Double, delta: Double = 0, stable: Bool = true) -> V1HealthMarker {
        V1HealthMarker(key: key, value: value, trend: V1HealthTrend(recent: value, baseline: value - delta, delta: delta, stable: stable, tone: .neutral))
    }

    @Test func aMeasureIsHeldToItsOwnMonth() {
        #expect(SteelHealthWords.moved(marker(.restingHr, 48)) == "comme d’habitude")
        #expect(SteelHealthWords.moved(marker(.steps, 7_520, delta: -1_968, stable: false))?.hasSuffix("000 de moins") == true)
        #expect(SteelHealthWords.moved(marker(.hrv, 80, delta: 9, stable: false)) == "9 ms de plus")
        #expect(SteelHealthWords.moved(V1HealthMarker(key: .vo2max, value: 54)) == nil)
    }

    @Test func onlyWhatLeavesTheUsualRangeIsApart() {
        #expect(SteelHealthWords.apart(marker(.weight, 84.5), usual: 80.6...82.4) == "plus haut que d’habitude")
        #expect(SteelHealthWords.apart(marker(.hrv, 40), usual: 57...79) == "plus basse que d’habitude")
        #expect(SteelHealthWords.apart(marker(.weight, 81), usual: 80.6...82.4) == nil)
        #expect(SteelHealthWords.apart(marker(.weight, 81), usual: nil) == nil)
    }

    @Test func aMorningIsReadAmongItsWeek() {
        #expect(SteelHealthWords.morning(88, among: [52, 86, 75, 78]) == "ton meilleur en 7 jours")
        #expect(SteelHealthWords.morning(60, among: [52, 86, 75, 78]) == "entre 52 et 86 cette semaine")
        #expect(SteelHealthWords.morning(60, among: [52]) == nil)
    }

    @Test func readingsStandWhereTheyFell() throws {
        let now = Date.now, points = [200.0, 46, 0].map { CorpsPoint(date: now.addingTimeInterval(-$0 * 86_400), value: 82) }
        let run = try #require(SteelGrooved(points: points, over: 92, until: now, usual: nil).runs.first)
        #expect(run.count == 2 && abs(run[0].at - 0.5) < 0.01 && run[1].at == 1)
        // A hole cuts the line.
        #expect(SteelGrooved(days: [1, nil, 2, 3], usual: nil).runs.map(\.count) == [1, 2])
    }

    @Test func aNormIsReadWithOrWithoutItsRule() throws {
        func norm(_ scale: String) throws -> V1HealthNorm { try JSONDecoder().decode(V1HealthNorm.self, from: Data(#"{"band":"athlete","label":"Niveau athlète","tone":"good","reference":"ACE"\#(scale)}"#.utf8)) }
        #expect(try norm("").scale == nil)
        #expect(try norm(#","scale":{"place":0.29,"low":0.133,"high":0.533}"#).scale?.place == 0.29)
    }
}
