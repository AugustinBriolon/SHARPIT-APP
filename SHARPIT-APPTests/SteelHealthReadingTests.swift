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

    @Test func aHoleCutsTheMonth() {
        #expect(SteelGrooved(days: [1, nil, 2, 3], usual: nil).runs.map(\.count) == [1, 2])
    }

    @Test func theDayIsReadAgainstItsOwnZone() {
        func day(_ recovery: Double?, _ strain: Double?) -> SteelChapterWords { .day(recovery: recovery, strain: strain, aim: 7...12) }
        #expect(day(88, 4.2) == SteelChapterWords(lead: "Ta journée a de la marge.", note: "Bonne récupération, peu d’effort pour l’instant."))
        #expect(day(60, 9) == SteelChapterWords(lead: "Ta journée est bien remplie.", note: "Récupération moyenne, effort dans ta zone."))
        #expect(day(30, 14) == SteelChapterWords(lead: "Ta journée a été chargée.", note: "Récupération basse, effort au-dessus de ta zone."))
        #expect(day(nil, nil) == SteelChapterWords(lead: "Ta journée commence."))
    }

    @Test func theWeightSaysWhichWayItGoes() {
        let watch = V1HealthWatch(key: "weight", title: "", detail: "2,3 kg de plus en 28 jours.")
        #expect(SteelChapterWords.weight(marker(.weight, 84.5), change: 2.3, watch: watch) == SteelChapterWords(lead: "Ton poids", apart: "monte vite.", note: watch.detail))
        #expect(SteelChapterWords.weight(marker(.weight, 84.5), change: -2.3, watch: watch).apart == "descend vite.")
        let aimed = V1HealthMarker(key: .weight, value: 84.5, trend: V1HealthTrend(recent: 84.5, baseline: 84.4, delta: 0.1, stable: true, tone: .neutral), target: 78)
        #expect(SteelChapterWords.weight(aimed, change: nil) == SteelChapterWords(lead: "Ton poids est stable.", note: "6,5 kg au-dessus de ta cible."))
        let now = Date.now, points = [(28.0, 82.2), (3, 84.5)].map { CorpsPoint(date: now.addingTimeInterval(-$0.0 * 86_400), value: $0.1) }
        #expect(SteelChapterWords.change(points, now: now).map { abs($0 - 2.3) < 0.01 } == true)
        #expect(SteelChapterWords.change([points[1]], now: now) == nil)
    }

    @Test func theHeartIsHeldToItsMonth() {
        #expect(SteelChapterWords.heart(pulse: marker(.restingHr, 48), variability: marker(.hrv, 68)).note == "Comme d’habitude ce mois-ci.")
        #expect(SteelChapterWords.heart(pulse: marker(.restingHr, 52, delta: 4, stable: false), variability: nil) == SteelChapterWords(lead: "Ton cœur bat plus vite.", note: "4 par minute de plus que d’habitude."))
        #expect(SteelChapterWords.heart(pulse: marker(.restingHr, 48), variability: marker(.hrv, 50, delta: -9, stable: false)).note == "Sa variabilité baisse ce mois-ci.")
        #expect(SteelChapterWords.heart(pulse: marker(.restingHr, 48), variability: nil, watch: V1HealthWatch(key: "hrv", title: "", detail: "")).apart == "est basse.")
    }

    @Test func anAgeThatCannotBeReadSaysWhy() {
        #expect(SteelChapterWords.age(nil, needsPro: false).note == BiologicalAgeReadout.requirements)
        #expect(SteelChapterWords.age(nil, needsPro: true).lead == "Quel âge a ton corps ?")
    }

    @Test func aNormIsReadWithOrWithoutItsRule() throws {
        func norm(_ scale: String) throws -> V1HealthNorm { try JSONDecoder().decode(V1HealthNorm.self, from: Data(#"{"band":"athlete","label":"Niveau athlète","tone":"good","reference":"ACE"\#(scale)}"#.utf8)) }
        #expect(try norm("").scale == nil)
        #expect(try norm(#","scale":{"place":0.29,"low":0.133,"high":0.533}"#).scale?.place == 0.29)
    }
}
