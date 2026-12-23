import Foundation
import Testing
@testable import Sharpit

/// Saison: the year on one line, the plan's phases, the records and what a goal is worth.
@MainActor
@Suite("Steel: the season")
struct SteelSeasonTests {
    private let calendar = Calendar.current
    /// A Wednesday.
    private let now = Date(timeIntervalSince1970: 1_798_027_200)

    private func day(_ offset: Int) -> Date { calendar.date(byAdding: .day, value: offset, to: calendar.startOfDay(for: now)) ?? now }

    private func plan(_ phases: [V1PlanPhase], from start: Int = -2) -> V1TrainingPlan {
        let weeks = phases.enumerated().map { V1PlanWeek(id: "w\($0.offset)", weekStart: day(start + 7 * $0.offset), weekIndex: $0.offset, phase: $0.element, targetLoad: 100 + Double($0.offset) * 10) }
        return V1TrainingPlan(id: "p", goalId: "a", raceDate: day(start + 7 * phases.count), startDate: day(start), weeks: weeks)
    }

    private func race(_ id: String, in days: Int, achieved: Bool = false) -> V1Goal {
        V1Goal(id: id, title: id, kind: .race, targetDate: day(days), achieved: achieved, targetPerformance: "5h15")
    }

    // MARK: - The year

    @Test("The year opens on today's phase, then holds each phase and each race at its date")
    func theYearHoldsItsStops() throws {
        let year = try #require(SteelYear(plan: plan([.base, .base, .build, .taper, .race]), goals: [race("a", in: 33), race("old", in: -20), race("done", in: 5, achieved: true)], now: now))
        #expect(year.stops.map(\.id) == ["now", "phase-w2", "phase-w3", "a"])
        #expect(year.stops[0].kind == .now(.base))
        #expect(year.stops.map(\.share) == year.stops.map(\.share).sorted())
        #expect(year.stops.last?.share == 1)
        #expect(year.stops.last?.note.hasSuffix("5 h 15") == true)
    }

    @Test("Nothing ahead draws no year; a race without a plan draws a resting line")
    func theYearNeedsSomethingAhead() throws {
        #expect(SteelYear(plan: nil, goals: [race("old", in: -3)], now: now) == nil)
        let year = try #require(SteelYear(plan: nil, goals: [race("a", in: 60)], now: now))
        #expect(year.stops.map(\.kind) == [.now(nil), .goal])
        #expect(year.shape.allSatisfy { $0.effort == SteelYear.rest })
    }

    @Test("Past the plan the line rests until the last race, and is as long as the way there")
    func theLineRestsPastThePlan() throws {
        let year = try #require(SteelYear(plan: plan([.base, .base]), goals: [race("b", in: 100)], now: now))
        #expect(year.shape.last?.effort == SteelYear.rest)
        #expect(abs(year.shape.reduce(0) { $0 + $1.seconds } - day(100).timeIntervalSince(day(0))) < 2 * 3_600)
    }

    @Test("Two close dates never share a line, and the last one stays on the page")
    func namesKeepTheirDistance() {
        let places = SteelYear.places(of: [0, 0.5, 0.51, 0.99, 1], height: 520, gap: 38)
        for (one, next) in zip(places, places.dropFirst()) { #expect(next - one >= 37.99) }
        #expect(places.last == 520)
        #expect(places.first == 0)
        #expect(SteelYear.places(of: [0, 0.5, 1], height: 520, gap: 38) == [0, 260, 520])
    }

    // MARK: - The plan

    @Test("Phases follow each other, and the week under way is known by its place")
    func phasesKnowTheirWeek() {
        let phases = SteelPhase.all(of: plan([.base, .base, .build, .base], from: -9), now: now)
        #expect(phases.map(\.phase) == [.base, .build, .base])
        #expect(phases.map(\.current) == [1, nil, nil])
        #expect(phases[0].weeks.count == 2)
    }

    // MARK: - Between the times

    @Test("Jour to Semaine bends, Semaine to Saison crosses, Jour to Saison goes straight past the week")
    func theWayBetweenTheTimes() {
        #expect(SteelWay(from: 0, to: 1) == .bend)
        #expect(SteelWay(from: 1, to: 2) == .turn)
        #expect(SteelWay(from: 2, to: 0) == .leap)
        for way in [SteelWay.bend, .turn, .leap] {
            for step in 0...40 {
                let shown = SteelFold.Side.allCases.map { way.presence(of: $0, at: Double(step) / 20) }
                #expect(shown.filter { $0 > 0.05 }.count <= 1)
            }
        }
        #expect(SteelWay.turn.presence(of: .season, at: 2) == 1)
        #expect(SteelWay.leap.presence(of: .day, at: 0) == 1)
        #expect(SteelFoldSpring.resisted(2.6, last: 2) < 2.12)
    }

    // MARK: - Records

    @Test("The latest mark is a distance or a power before any other kind")
    func theLatestRecord() {
        func entry(_ shown: String, _ days: Int) -> V1RecordEntry { V1RecordEntry(rank: 1, value: 1, displayValue: shown, date: day(-days)) }
        let records = V1Records(
            prs: V1RecordGroups(run: [V1RecordCategory(key: "long", label: "", entries: [entry("42 km", 1)])]),
            runBests: [V1RunBest(meters: 5_000, label: "5 km", entries: [entry("20:47", 30)]), V1RunBest(meters: 400, label: "400 m", entries: [entry("1:11", 90)])]
        )
        #expect(SteelLastRecord(records)?.text == "5 km, 20:47")
        #expect(SteelLastRecord(nil) == nil)
        let marks = SteelRecordsPage.marks(of: records, for: .run)
        #expect(marks.map(\.label) == ["400 m", "5 km"])
        #expect(SteelRecordsPage.opening(marks) == 1)
        #expect(SteelRecordsPage.marks(of: records, for: .swim).isEmpty)
    }

    // MARK: - Goals and races

    @Test("The rule of a race goes from a very fast finish to a very slow one", arguments: ["TRI_XS", "TRI_L", "TRI_XXL", "RUN_5K", "RUN_MARATHON", "SWIM_1_5K", "BIKE_CUSTOM"])
    func theRuleHoldsAnyFinish(key: String) throws {
        let range = SteelGoalFormPage.minutes(for: try #require(RaceFormatCatalog.entry(key: key)).distances)
        let known = ["TRI_XS": 45, "TRI_L": 315, "TRI_XXL": 720, "RUN_5K": 21, "RUN_MARATHON": 233, "SWIM_1_5K": 30, "BIKE_CUSTOM": 270]
        #expect(range.contains(try #require(known[key])))
    }

    @Test("Times are said to the second only where a second counts")
    func timesAreSaidShort() {
        #expect(SteelSeasonWords.time(2_781) == "46:21")
        #expect(SteelSeasonWords.time(21_507) == "5 h 58")
        #expect(SteelSeasonWords.gap(-81) == "1:21")
        #expect(SteelFigureGoal.words(46.35, unit: "min") == "46:21")
        #expect(SteelFigureGoal.words(250, unit: "W") == "250 W")
    }

    @Test("The likely times and the aim both stand on the rule")
    func theScaleHoldsBoth() {
        let ends = SteelTimeScale.ends(low: 20_820, high: 22_200, aim: 18_900)
        #expect(ends.contains(18_900) && ends.contains(22_200))
        #expect(SteelTimeScale.ends(low: 100, high: 100, aim: nil).upperBound > 100)
    }

    @Test("A week's sessions stand on their days, side by side when a day has two")
    func theReviewSetsTheWeek() throws {
        let monday = try #require(calendar.dateInterval(of: .weekOfYear, for: now)).start
        let start = SteelSessionReading.weekday(monday, calendar) == 0 ? monday : try #require(calendar.date(byAdding: .day, value: 1, to: monday))
        func done(_ id: String, _ hours: Double) -> V1ActivityListItem { V1ActivityListItem(id: id, type: .run, date: start.addingTimeInterval(hours * 3_600)) }
        let balls = SteelReviewPage.balls([done("b", 18), done("a", 8), done("c", 56), done("next", 24 * 7 + 1)], from: start)
        #expect(balls.map(\.id) == ["a", "b", "c"])
        #expect(balls.map(\.day) == [0, 0, 2])
        #expect(balls.map(\.aside) == [-10, 10, 0])
    }
}
