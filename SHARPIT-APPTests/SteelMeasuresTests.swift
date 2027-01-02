import CoreGraphics
import Foundation
import SwiftUI
import Testing
@testable import Sharpit

@Suite("The pulse, the weight and the age, each in its own object")
struct SteelMeasuresTests {
    private let today = Calendar.current.startOfDay(for: .now)
    private func points(_ values: [Double]) -> [CorpsPoint] {
        values.enumerated().map { CorpsPoint(date: today.addingTimeInterval(Double($0 - values.count + 1) * 86_400 + 43_200), value: $1) }
    }

    @Test func aReadingThatCannotBeTheirsLeavesTheDrawing() {
        #expect(SteelStrays.pulse(points([48, 47, 143, 49, 46, 69, 48])).map(\.value) == [48, 47, 49, 46, 48])
        // Someone else on the scale; the athlete's own years stay, from 93 to 76.
        #expect(SteelStrays.weight(points([84.9, 84.5, 83.4, 59.5, 83.2, 82.8, 84, 85])).map(\.value).contains(59.5) == false)
        let years = (0..<40).map { 93.0 - Double($0) * 0.43 }
        #expect(SteelStrays.weight(points(years)).count == 40)
        #expect(SteelStrays.pulse(points([48, 143])).count == 2)
    }

    @Test func tenSecondsHoldWholeBeats() {
        #expect([48.0, 44, 71].map(SteelResting.count) == [8, 7, 12])
        let trace = SteelResting.trace(bpm: 48, until: 9.5, in: CGSize(width: 300, height: 100)).boundingRect
        #expect(trace.minY > 0 && trace.maxY < 100 && trace.minX >= 0 && trace.maxX <= 300.5)
    }

    @Test func aBeatComesInAsTheFigureSwells() {
        for bpm in [44.0, 48, 71] {
            let period = 60 / bpm
            // The figure swells at each whole beat: one then stands at the right edge of the page, ten seconds in.
            for beat in 9...40 {
                let edge = (10 + SteelResting.gone(Double(beat) * period, bpm: bpm)) / period
                #expect(abs(edge - edge.rounded()) < 0.000_1)
            }
            #expect((0..<period).contains(SteelResting.gone(10 - period / 2, bpm: bpm)), "Standing still, it is before a beat zero")
        }
    }

    @Test func aNightCostsOnlyWhatHolds() {
        // One night in three is short, and the morning after beats four higher.
        let sleep = points((0..<90).map { $0 % 3 == 0 ? 360 : 440 }), pulse = points((0..<90).map { $0 % 3 == 0 ? 52 : 48 })
        let nights = SteelResting.nights(pulse: pulse, sleep: sleep, bedtimes: [])
        #expect(nights.map(\.kind) == [.short] && nights[0].mornings == 30)
        #expect(nights[0].beats > 1_000 && nights[0].beats.isMultiple(of: 100))
        // Nothing to say of a heart that does not mind.
        #expect(SteelResting.nights(pulse: points((0..<90).map { 48 + Double($0 % 2) }), sleep: sleep, bedtimes: []).isEmpty)
        #expect(SteelResting.nights(pulse: [], sleep: sleep, bedtimes: []).isEmpty)
    }

    @Test func theSlowestMonthIsSaidWhenItWasSlower() {
        let year = points((0..<200).map { $0 < 60 ? 44 : 48 })
        #expect(SteelResting.slowest(year, than: 48)?.bpm.rounded() == 44)
        #expect(SteelResting.slowest(year, than: 45) == nil)
    }

    @Test func aDialHasRoomAroundWhatItShows() {
        #expect(SteelWeight.dial([84.5, 78, 80.7, 82.3]) == 70...90)
        let light = SteelWeight.dial([52])
        #expect(light.contains(52) && light.upperBound - light.lowerBound == 20)
        #expect(SteelWeight.reading(points([80, 81, 82]), on: today.addingTimeInterval(-86_400)) == 81)
    }

    @Test func theYearsStandUnderARelief() throws {
        func day(_ text: String) throws -> Date { try #require(APIDate.day(text)) }
        #expect(SteelWeight.ticks(from: try day("2021-05-20"), to: try day("2026-12-29")).map(\.name) == ["2021", "2022", "2023", "2024", "2025", "2026"])
        #expect(SteelWeight.ticks(from: try day("2026-06-01"), to: try day("2026-12-29")).count == 4)
    }

    /// At any age the rings stay apart and the swell never makes two of them meet.
    @Test(arguments: [(16, 18), (23, 25), (34, 34), (35, 35), (38, 45), (62, 70), (76, 70), (90, 90), (30, 70)])
    func aTrunkStaysLegibleAtAnyAge(years: Int, civil: Int) {
        let rings = SteelRing.radii(years: years, civil: civil, from: 44, to: 157)
        #expect(rings.last?.ring == max(years, civil) && abs((rings.last?.radius ?? 0) - 157) < 0.01)
        #expect(rings.contains { $0.ring == years })
        for (near, far) in zip(rings, rings.dropFirst()) {
            #expect(far.radius - near.radius >= 2.2)
            for place in 0..<24 {
                let turn = Double(place) * .pi / 12
                #expect(far.radius + SteelRing.swell(radius: far.radius, turn: turn, moment: Double(place)) - near.radius - SteelRing.swell(radius: near.radius, turn: turn, moment: Double(place)) > 1)
            }
        }
    }

    @Test func anOldTrunkGathersItsFirstDecades() {
        #expect([(23, 25), (35, 35), (62, 70), (90, 90)].map { SteelRing.heart(years: $0.0, civil: $0.1) } == [0, 10, 40, 60])
        #expect(SteelRing.said(years: 62, civil: 70) == "Comme un arbre, un anneau par an. Au cœur, tes 40 premières années se resserrent, un anneau tous les dix ans. C’est une estimation, à plusieurs années près.")
    }

    @Test func ringsAreCountedInWords() throws {
        #expect([0.3, 0.5, 1.1, 2].map(SteelRing.count) == ["un tiers", "la moitié", "1,1 anneau", "2 anneaux"])
        #expect(SteelRing.said(years: 23, civil: 25) == "Comme un arbre, un anneau par an. C’est une estimation, à plusieurs années près.")
        let part = try JSONDecoder().decode(V1BiologicalAge.Contribution.self, from: Data(#"{"key":"restingHr","years":-2,"value":48,"reference":71}"#.utf8))
        #expect(SteelRing.note(part, isWoman: false) == "48 par minute, 71 chez un homme de ton âge. C’est le plus que je lui accorde.")
        // An older server says neither.
        #expect(SteelRing.note(.init(key: "vo2max", years: -0.3), isWoman: false) == nil)
    }

    @Test func aReadingCountsItsLastDays() {
        #expect(SteelRing.daysLeft(until: today.addingTimeInterval(7 * 86_400 + 36_000), now: today.addingTimeInterval(60_000)) == 7)
        #expect(SteelRing.daysLeft(until: today, now: today.addingTimeInterval(60)) == nil)
    }

    /// The ring follows what was logged, whatever it is.
    @Test func bloodIsReadAsItWasLogged() {
        func result(_ key: String, _ value: Double, _ low: Double? = 10, _ high: Double? = 20) -> V1BloodTest.Result { .init(markerKey: key, value: value, unit: "", refLow: low, refHigh: high) }
        let six = SteelBloodReading([result("ferritin", 5), result("a", 15), result("b", 12), result("c", 18), result("d", 11), result("e", 3, nil, nil)])
        #expect(six.held == 5 && six.outside.map(\.markerKey) == ["ferritin"] && six.marks == [true, false, false, false, false])
        #expect(six.caution == "Hors plage ne veut pas dire malade. Parles-en à ton médecin.")
        #expect(SteelBloodReading([result("a", 15)]).caution == nil)
        let many = SteelBloodReading((0..<28).map { result("\($0)", $0 < 2 ? 30 : 15) })
        #expect(many.caution?.contains("un ou deux résultats sur 28") == true)
        #expect(SteelBloodReading([]).held == 0)
    }

    @Test func theAgeOfTheBloodIsSaidOnlyWhenItsMarkersGiveIt() {
        func age(_ parts: [V1BiologicalAge.Contribution]) -> V1BiologicalAge { .init(years: 23, chronologicalYears: 25, method: nil, confidence: nil, computedAt: nil, contributions: parts) }
        #expect(SteelRing.blood(age([.init(key: "phenoAge", years: -3.2)])) == 22)
        #expect(SteelRing.blood(age([.init(key: "vo2max", years: -0.3)])) == nil)
    }

    @Test func readingsStandWhereTheyFell() throws {
        let points = [20.0, 10, 5].map { CorpsPoint(date: today.addingTimeInterval(-$0 * 86_400), value: 9) }
        let run = try #require(SteelGrooved(points: points, until: today, usual: nil, ink: .gold).runs.first)
        #expect(run.map(\.at) == [0, 0.5, 0.75])
        #expect(SteelGrooved(points: [points[0]], until: today, usual: nil, ink: .gold).runs.isEmpty)
    }
}
