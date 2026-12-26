import CoreGraphics
import Foundation
import RealityKit
import SwiftData
import SwiftUI
import simd
import Testing
@testable import Sharpit

struct SteelBodyTests {
    private func day(_ offset: Int, from now: Date = Date(timeIntervalSince1970: 1_798_000_000)) -> Date {
        Calendar.current.date(byAdding: .day, value: offset, to: Calendar.current.startOfDay(for: now)) ?? now
    }

    private func recovery(_ score: Double?, _ parts: [(String, Double?)]) -> V1RecoveryResponse {
        V1RecoveryResponse(
            apiVersion: 1, trainingDayId: "2026-12-23", empty: nil, readinessScore: score, signal: .init(label: "", tone: .good), isCalibrating: false, limiter: nil,
            estimatedRecoveryDays: nil, intensity: "", rationale: [], dimensions: parts.map { .init(key: $0.0, score: $0.1, status: "") }, pillars: [], dissonanceDetected: false,
            today: .init(hrv: nil, restingHr: nil, bodyBattery: nil, hrvBaselineLow: nil, hrvBaselineHigh: nil), history: [], alerts: [], keyEvidence: [], confidencePct: nil, completenessLabel: ""
        )
    }

    // MARK: - Usual

    @Test func theUsualRangeNeedsFiveValuesAndIsNeverThinnerThanItsFloor() throws {
        #expect(SteelUsual.range([50, 51, 52, 53], floor: 1) == nil)
        let flat = try #require(SteelUsual.range([50, 50, 50, 50, 50], floor: 3))
        #expect(flat == 47...53)
    }

    @Test func theFirstDaysBorrowTheNearestUsualRange() {
        let lane = SteelUsual.lane([50, 50, 50, 50, 50, 50, 50, 50], span: 21, floor: 1)
        #expect(lane.allSatisfy { $0 == 49...51 })
    }

    // MARK: - Through time

    @Test func aDayWithoutAMeasureStaysAHole() throws {
        let points = [0, 1, 3, 4].map { CorpsPoint(date: day(-$0), value: 60) }
        let factor = try #require(SteelFactor(days: points, last: 42, floor: 3, now: day(0)))
        #expect(factor.values.map { $0 != nil } == [true, true, false, true, true])
        #expect(SteelBend.runs(factor.values).map(\.count) == [2, 2])
        #expect(factor.axis.last?.name == "auj.")
    }

    @Test func aCurveIsNotDrawnFromTwoDays() {
        #expect(SteelFactor(days: [CorpsPoint(date: day(0), value: 1), CorpsPoint(date: day(-1), value: 2)], last: 42, floor: 1) == nil)
        #expect(SteelFactor(named: [("a", 1), ("b", 2)], floor: 1) == nil)
    }

    @Test func aWeekIsTheMeanOfItsDays() throws {
        let start = try #require(Calendar.current.dateInterval(of: .weekOfYear, for: day(0))?.start)
        let points = (0..<21).compactMap { index in Calendar.current.date(byAdding: .day, value: index, to: start).map { CorpsPoint(date: $0, value: index < 7 ? Double(index) : 10) } }
        let factor = try #require(SteelFactor(weeks: points, last: 26, floor: 1))
        #expect(factor.values == [3, 10, 10])
    }

    // MARK: - Words

    @Test func whatWeighsMostIsNamed() {
        #expect(SteelBodySentence(recovery(55, [("sleep", 50), ("autonomic", 56)])).lead == "Ta nuit a pesé sur")
        #expect(SteelBodySentence(recovery(55, [("sleep", 80), ("loadContext", 30)])).lead == "Ta charge pèse sur")
        #expect(SteelBodySentence(recovery(82, [("sleep", 50)])).word == "récupéré.")
        #expect(SteelBodySentence(recovery(58, [])).word == "récupère encore.")
        #expect(SteelBodySentence(nil).lead == "Je n’ai pas encore lu")
    }

    @Test func fitnessIsReadOverFourWeeks() {
        #expect(SteelFitness.word([40, 40]) == nil)
        #expect(SteelFitness.word(Array(repeating: 40, count: 30)) == "tient.")
        #expect(SteelFitness.word((0..<29).map { 40 - Double($0) * 0.2 }) == "baisse doucement.")
        #expect(SteelFitness.word((0..<29).map { 30 + Double($0) * 0.5 }) == "monte.")
    }

    @Test func aPlaceIsSaidInsideASentence() {
        #expect(SteelBodyWords.place("Genou", side: "LEFT") == "au genou gauche")
        #expect(SteelBodyWords.place("Épaule", side: "RIGHT") == "à l’épaule droite")
        #expect(SteelBodyWords.place("Cheville", side: "LEFT") == "à la cheville gauche")
        #expect(SteelBodyWords.place("Épaule", side: "BILATERAL") == "aux deux épaules")
        #expect(SteelBodyWords.place("Lombaires", side: "NA") == "aux lombaires")
        #expect(SteelBodyWords.place("Dos", side: "NA") == "au dos")
    }

    // MARK: - The night

    @Test func theNightRunsFromBedToWakeAndSaysWhenItIsAnEstimate() throws {
        let start = day(0)
        func sample(_ from: Double, _ to: Double, _ stage: HealthSleepSample.Stage) -> HealthSleepSample {
            HealthSleepSample(start: start.addingTimeInterval(from * 60), end: start.addingTimeInterval(to * 60), stage: stage)
        }
        let course = try #require(SteelNightCourse([sample(0, 100, .inBed), sample(50, 100, .deep), sample(0, 25, .core), sample(25, 50, .core)], isEstimate: true))
        #expect(course.stretches == [.init(depth: .light, from: 0, to: 0.5), .init(depth: .deep, from: 0.5, to: 1)])
        #expect(course.isEstimate)
        #expect(SteelNightCourse([sample(0, 100, .inBed)], isEstimate: false) == nil)
    }

    // MARK: - The figure

    private let offered = [
        "Pied", "Cheville", "Tendon d'Achille", "Mollet", "Tibia", "Genou", "Quadriceps", "Ischio", "Adducteurs", "Hanche", "Fessier", "Psoas", "Bassin",
        "Lombaires", "Dos", "Abdominaux", "Pectoraux", "Trapèzes", "Épaule", "Bras", "Coude", "Poignet", "Cou",
    ]

    @Test(arguments: SteelHumanShape.allCases) func everyPlaceTheServerOffersCanBeTouched(_ shape: SteelHumanShape) throws {
        let mesh = try #require(SteelHumanMesh.of(shape)), spots = SteelBodySpot.all(offered: offered)
        #expect(Set(spots.map(\.part)) == Set(offered))
        for spot in spots {
            #expect(SteelBodySpot.nearest(to: spot.place(on: mesh), among: spots, on: mesh) == spot, "\(spot)")
        }
        #expect(SteelBodySpot.nearest(to: [0, 0.82, 0.05], among: spots, on: mesh) == nil, "The head is no place of the list")
    }

    /// The knee under a finger, seen from the front: the athlete's left is on the right of the picture.
    @Test func leftIsTheAthletesOwn() throws {
        let mesh = try #require(SteelHumanMesh.of(.man)), size = CGSize(width: 354, height: 380), spots = SteelBodySpot.all(offered: offered)
        let left = SteelBodySpot(part: "Genou", side: "LEFT").place(on: mesh), right = SteelBodySpot(part: "Genou", side: "RIGHT").place(on: mesh)
        #expect(left.x > 0 && right.x < 0)
        let uniforms = SteelHumanMesh.uniforms(turned: 0, zoom: SteelHumanZoom(), size: size), depth = 1 - left.z / SteelHumanMesh.eye
        let finger = CGPoint(
            x: size.width * CGFloat(1 + left.x * uniforms.scale.x / depth) / 2, y: size.height * CGFloat(1 - left.y * uniforms.scale.y / depth) / 2
        )
        let point = try #require(mesh.point(at: finger, in: size, turned: 0))
        #expect(SteelBodySpot.nearest(to: mesh.place(point), among: spots, on: mesh) == SteelBodySpot(part: "Genou", side: "LEFT"))
    }

    @Test func aSoreBackIsSeenFromBehind() throws {
        let mesh = try #require(SteelHumanMesh.of(.man))
        #expect(SteelBodySpot(part: "Lombaires", side: "NA").isBehind(on: mesh) && SteelBodySpot(part: "Ischio", side: "LEFT").isBehind(on: mesh))
        #expect(!SteelBodySpot(part: "Genou", side: "LEFT").isBehind(on: mesh))
        let turntable = SteelTurntable()
        turntable.face(.pi)
        for _ in 0..<120 { _ = turntable.advance(by: 1 / 60) }
        #expect(abs(turntable.angle - .pi) < 0.01)
    }

    @Test func aZoneOnBothSidesIsMarkedTwiceAndAnUnknownPlaceNever() {
        #expect(SteelBodySpot.marks(part: "Épaule", side: "BILATERAL", level: 0.5).count == 2)
        #expect(SteelBodySpot.marks(part: "Bassin", side: "NA", level: 0.5).count == 1)
        #expect(SteelBodySpot.marks(part: "Mâchoire", side: "LEFT", level: 0.5).isEmpty)
    }

    @Test func aMuscleGoesFromGreenToRedAsItTires() {
        #expect(SteelFreshness.heat(100) == 0.52)
        #expect(SteelFreshness.heat(72) > SteelFreshness.heat(88))
        #expect(SteelFreshness.heat(20) == 0.94 && SteelFreshness.heat(0) == 0.94)
    }

    @Test(arguments: SteelHumanShape.allCases) func bothBodiesAreWholeAndAnswerTheFinger(_ shape: SteelHumanShape) throws {
        let mesh = try #require(SteelHumanMesh.of(shape)), size = CGSize(width: 390, height: 480)
        // Seen from the front, then from behind: what is at mid-thigh, on the calves and on the seat.
        func touched(_ x: Double, _ y: Double, _ angle: Float) -> String? { mesh.muscle(at: CGPoint(x: size.width * x, y: size.height * y), in: size, turned: angle, zoom: SteelHumanZoom()) }
        #expect(touched(0.43, 0.6, 0) == "quads" && touched(0.57, 0.6, 0) == "quads")
        #expect(touched(0.43, 0.6, .pi) == "hamstrings" && touched(0.44, 0.78, .pi) == "calves" && touched(0.45, 0.5, .pi) == "glutes")
        #expect(touched(0.5, 0.06, 0) == nil && touched(0.02, 0.5, 0) == nil)
    }

    @Test func theBodyShownIsTheAthletesOwn() {
        #expect(SteelHumanShape(.female, chosen: .man) == .woman && SteelHumanShape(.male, chosen: .woman) == .man)
        #expect(SteelHumanShape(.other, chosen: .woman) == .woman && SteelHumanShape(nil, chosen: .man) == .man)
    }

    @Test func makingTheStoresWritesNoSetting() throws {
        // A write redraws the root view, which makes the stores again: the app span until iOS killed it.
        let key = SteelHumanShape.key, before = UserDefaults.standard.string(forKey: key)
        defer { UserDefaults.standard.set(before, forKey: key) }
        UserDefaults.standard.removeObject(forKey: key)
        let container = try ModelContainer(for: CachedResponse.self, configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        ResponseCache.write(data: Data(#"{"sex":"female"}"#.utf8), key: ResponseCacheKey.athleteProfile, context: container.mainContext)
        let store = SteelBodyDemo.store(context: container.mainContext)
        #expect(store.sex == .female)
        #expect(UserDefaults.standard.string(forKey: key) == nil)
    }

    @Test func pinchingKeepsThePointUnderTheFingers() {
        let near = SteelHumanZoom().pinched(by: 2, at: UnitPoint(x: 0.75, y: 0.25))
        #expect(near.scale == 2 && near.shift == SIMD2(-0.5, -0.5))
        #expect(near.pinched(by: 0.1, at: .center) == SteelHumanZoom())
    }

    // MARK: - Blood, rule

    @Test func aResultStandsAgainstTheLabsOwnBounds() throws {
        func result(_ value: Double, _ low: Double?, _ high: Double?) -> V1BloodTest.Result { .init(markerKey: "crp", value: value, unit: "", refLow: low, refHigh: high) }
        #expect(try #require(SteelBloodPage.seat(result(28, 30, 300))).place < SteelGauge.band.lowerBound)
        #expect(try #require(SteelBloodPage.seat(result(0.6, nil, 5))).usual == 0...0.68)
        #expect(SteelBloodPage.seat(result(1, nil, nil)) == nil)
    }

    @Test func everyBloodMarkerIsExplainedInBothLanguages() throws {
        #expect(Set(BloodMarkerGuide.all.keys) == Set(BloodMarkerCatalog.all.map(\.key)))
        for marker in BloodMarkerCatalog.all {
            let guide = try #require(BloodMarkerGuide.all[marker.key])
            for words in [guide.fr, guide.en] { #expect(![words.what, words.low, words.high].contains(""), "\(marker.key)") }
            for norm in [guide.female, guide.male].compactMap(\.self) {
                for bound in [norm.low, norm.high].compactMap(\.self) where bound > 0 { #expect(marker.plausible.contains(bound), "\(marker.key) \(bound)") }
                if let low = norm.low, let high = norm.high { #expect(low < high, "\(marker.key)") }
            }
        }
        // Said for one sex only, a range is not given to an athlete whose sex is not known.
        let ferritin = try #require(BloodMarkerGuide.all["ferritin"])
        #expect(ferritin.norm(for: .male)?.high == 336 && ferritin.norm(for: .female)?.high == 307 && ferritin.norm(for: nil) == nil)
        #expect(BloodMarkerGuide.all["sodium"]?.norm(for: nil)?.low == 136)
    }

    @Test @MainActor func aRecoveryPartIsSaidByItsOwnMeasure() async throws {
        let store = SteelBodyDemo.store()
        await store.day.load()
        let read = try #require(store.day.reads[store.day.today.dayId]), recovery = try #require(read.recovery)
        func said(_ key: String, _ sleep: V1SleepResponse?) throws -> (name: String, value: String, note: String) {
            let said = SteelRecoveryPage.said(try #require(recovery.dimensions.first { $0.key == key }), recovery, sleep)
            return (said.name, said.value, said.note)
        }
        #expect(try said("sleep", read.sleep) == ("Ta nuit", "6 h 36", "1 h 24 de moins que visé"))
        // A night not read yet leaves its mark, said to be one.
        #expect(try said("sleep", nil) == ("Ta nuit", "50", "sur 100"))
        #expect(try said("autonomic", nil).value == "56 ms")
        #expect(try said("loadContext", nil) == ("Ton entraînement", "84", "sur 100"))
    }

    @Test func aPanelOpensWhereThereIsRoom() {
        func word(_ y: CGFloat) -> CGRect { CGRect(x: 0, y: y, width: 100, height: 36) }
        #expect(SteelRoom.edge(of: word(160), in: 874) == .top)
        #expect(SteelRoom.edge(of: word(735), in: 874) == .bottom)
        // Too short on both sides: the larger one.
        #expect(SteelRoom.edge(of: word(200), in: 600) == .top)
        #expect(SteelRoom.edge(of: word(420), in: 600) == .bottom)
    }

    @Test func aWeightIsReadToTheTenth() {
        let scale = SteelRuleScale(range: 300...2_000, unit: .tenth)
        #expect(scale.words(822) == "82,2")
        #expect(scale.words(820) == "82")
    }

    // MARK: - Store

    @Test @MainActor func aTargetShowsAtOnce() async throws {
        let store = SteelBodyDemo.store()
        await store.load()
        store.aim(kilograms: 77.5)
        #expect(store.profile?.targetWeightKg == 77.5)
        store.aim(bedtime: 1_395)
        #expect(store.profile?.sleepBedtimeTargetMin == 1_395)
        store.aim(bedtime: nil)
        #expect(store.profile?.sleepBedtimeTargetMin == nil)
        #expect(store.sore.first?.id == "shoulders")
        #expect(store.tired.map(\.muscle).first == "calves")
        #expect(store.factor(.recovery, isLong: true) != nil && store.factor(.fuel, isLong: true) == nil)
    }

    @Test func aHistoryIsCut() throws {
        let calendar = Calendar.current, now = try #require(TrainingDayId.date("2026-12-24"))
        func day(_ back: Int) -> Date { calendar.date(byAdding: .day, value: -back, to: now) ?? now }
        let points = [CorpsPoint(date: day(0), value: 60), CorpsPoint(date: day(2), value: 40), CorpsPoint(date: day(200), value: 10)]
        let week = SteelTimelineCut(points, span: .week, now: now)
        #expect(week.slots.count == 7 && week.slots.last?.value == 60 && week.slots[5].value == nil)
        #expect(week.mean == 50)
        let year = SteelTimelineCut(points, span: .year, now: now)
        #expect(year.slots.count == 52 && year.slots.last?.value == 50)
        // A span is offered once the one before it no longer holds everything.
        #expect(SteelSpan.offered(since: day(10), now: now) == [.week, .month])
        #expect(SteelSpan.offered(since: day(200), now: now) == SteelSpan.allCases)
    }

    /// Once a day, for one athlete.
    @Test func theAgeIsLogged() throws {
        let name = "steel-age-\(UUID().uuidString)", defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        defaults.set("a", forKey: LocalAccountData.ownerKey)
        _ = SteelAgeLog.keep(24, on: "2026-12-23", in: defaults)
        _ = SteelAgeLog.keep(25, on: "2026-12-24", in: defaults)
        #expect(SteelAgeLog.keep(23, on: "2026-12-24", in: defaults).map(\.value) == [24, 23])
        defaults.set("b", forKey: LocalAccountData.ownerKey)
        #expect(SteelAgeLog.keep(30, on: "2026-12-24", in: defaults).count == 1)
    }
}
