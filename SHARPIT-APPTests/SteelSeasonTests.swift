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

    private func year(_ plan: V1TrainingPlan?, _ goals: [V1Goal]) -> SteelYear? {
        SteelYear(season: SteelSeasonWeeks(plan: plan, goals: goals, activities: [], today: now), goals: goals, now: now)
    }

    @Test("The season begins before today, and holds what was run as well as what comes")
    func theYearHoldsItsStops() throws {
        let year = try #require(year(plan([.base, .base, .base, .build, .taper, .race], from: -16), [race("a", in: 33), race("old", in: -20), race("done", in: -70, achieved: true)]))
        #expect(year.stops.map(\.name) == ["done", V1PlanPhase.base.label, String(localized: "Aujourd’hui"), V1PlanPhase.build.label, V1PlanPhase.taper.label, "a"])
        #expect(year.stops[2].kind == .now(.base) && year.stops[0].kind == .goal(isRun: true))
        #expect(year.stops.map(\.share) == year.stops.map(\.share).sorted())
        #expect((0.4...0.8).contains(year.stops[2].share))
        #expect(year.stops.last?.note == SteelSeasonWords.day(day(33), now: now))
        #expect(year.stops.last?.under.first?.hasSuffix("5 h 15") == true)
    }

    @Test("Nothing ahead draws no season; a race without a plan has its history all the same")
    func theYearNeedsSomethingAhead() throws {
        #expect(year(nil, [race("old", in: -3)]) == nil)
        let year = try #require(year(nil, [race("a", in: 60)]))
        #expect(year.stops.map(\.kind) == [.now(nil), .goal(isRun: false)])
        #expect(year.season.now == SteelSeasonWeeks.before)
    }

    @Test("Two close dates never share a line, and the last one stays on the page")
    func namesKeepTheirDistance() {
        let places = SteelYear.places(of: [0, 0.5, 0.51, 0.99, 1], height: 520, gap: 38)
        for (one, next) in zip(places, places.dropFirst()) { #expect(next - one >= 37.99) }
        #expect(places.last == 520)
        #expect(places.first == 0)
        #expect(SteelYear.places(of: [0, 0.5, 1], height: 520, gap: 38) == [0, 260, 520])
        // What a name carries under it is kept clear of the next one.
        #expect(SteelYear.places(of: [0, 0.02, 0.99, 1], height: 520, gap: 38, rooms: [34, 0, 17, 0]) == [0, 72, 465, 520])
    }

    @Test("What the week cannot hold stands at the race it is short of")
    func theGapStandsAtItsRace() throws {
        let goals = [race("a", in: 33), race("b", in: 60)]
        let year = try #require(SteelYear(season: SteelSeasonWeeks(plan: nil, goals: goals, activities: [], today: now), goals: goals, short: ("b", "2 h sur 5 h"), now: now))
        #expect(year.stops.first { $0.id == "b" }?.under.last == "2 h sur 5 h")
        #expect(year.stops.first { $0.id == "a" }?.under.count == 1)
    }

    @Test("The season sets what was done against what is asked, a week at a time")
    func theSeasonCountsItsWeeks() throws {
        func done(_ id: String, _ offset: Int, load: Double?, rpe: Double? = nil) -> V1ActivityListItem { V1ActivityListItem(id: id, type: .run, date: day(offset).addingTimeInterval(9 * 3_600), duration: 3_600, load: load, rpe: rpe) }
        let acts = [done("a", -14, load: 80), done("b", -7, load: nil, rpe: 6), done("c", 0, load: 40), done("old", -200, load: 500)]
        let season = SteelSeasonWeeks(plan: plan([.base, .base, .base, .build], from: -16), goals: [race("a", in: 60)], activities: acts, today: now)
        let here = try #require(season.now)
        #expect(here == SteelSeasonWeeks.before)
        // The run without a load is read from how hard it felt.
        #expect(season.weeks[here - 2].done == 80 && season.weeks[here - 1].done == 60 && season.weeks[here].done == 40)
        #expect(season.weeks[here + 1].done == nil && season.weeks[here - 3].asked == nil)
        #expect(season.weeks.last.map { $0.start <= day(60) && day(60) < $0.start.addingTimeInterval(7.1 * 86_400) } == true)
        #expect(season.spans.map(\.phase) == [.base, .build] && season.spans[0].weeks.count == 3)
        #expect(season.kept.sessions == 3)
        #expect(abs((season.kept.share ?? 0) - 140 / 210) < 0.001)
    }

    // MARK: - The plan

    @Test("Phases follow each other, and the week under way is known by its place")
    func phasesKnowTheirWeek() {
        let phases = SteelPhase.all(of: plan([.base, .base, .build, .base], from: -9), now: now)
        #expect(phases.map(\.phase) == [.base, .build, .base])
        #expect(phases.map(\.current) == [1, nil, nil])
        #expect(phases[0].weeks.count == 2)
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

    // MARK: - What the pages gave back

    @Test("The history stops asking for older sessions once the period asked for is covered")
    func theHistoryStopsAtItsPeriod() {
        func goesOn(_ oldest: Int?, _ period: ActivityFilter.Period, hasMore: Bool = true) -> Bool {
            SteelHistory.goesOn(hasMore: hasMore, oldest: oldest.map { day(-$0) }, period: period, now: now, calendar: calendar)
        }
        #expect(goesOn(20, .month))
        #expect(!goesOn(40, .month))
        #expect(goesOn(400, .all))
        #expect(goesOn(nil, .week))
        #expect(!goesOn(20, .month, hasMore: false))
    }

    @Test("A session moved past the weeks read is not put back by its stale copy; a near one still is")
    func aFarMoveHolds() {
        func moved(by days: Int) -> SteelSessionEdit {
            let edit = SteelSessionEdit(item: V1PlannedSessionItem(id: "s", date: day(days), type: "RUN", durationMin: 40))
            edit.take(V1PlannedSessionItem(id: "s", date: day(0), type: "RUN", durationMin: 60), now: now, calendar: calendar)
            return edit
        }
        #expect(moved(by: 40).minutes == 40)
        #expect(moved(by: 1).minutes == 60)
    }

    @Test("A session given another sport drops the steps told for the first")
    func anotherSportDropsTheSteps() {
        let run = V1PlannedSessionItem(id: "s", date: day(1), type: "RUN", durationMin: 40, breakdown: V1PlannedSessionBreakdown(steps: [
            V1PlannedSessionStep(key: "0-0", label: "Bloc", detail: "20 min", seconds: 1_200),
        ]))
        let edit = SteelSessionEdit(item: run)
        #expect(!edit.legs.isEmpty)
        edit.draft.changeSport(to: .hike, from: edit.original)
        edit.keep(run.applying(edit.draft))
        #expect(edit.sport == .hike)
        #expect(edit.legs.isEmpty)
    }

    @Test("A leg deleted or moved to another day leaves its brick; one changed stays in its place")
    func aBrickFollowsItsLegs() {
        func leg(_ id: String, _ days: Int, minutes: Int = 30) -> V1PlannedSessionItem { V1PlannedSessionItem(id: id, date: day(days), type: "RUN", durationMin: minutes) }
        let legs = [leg("a", 1), leg("b", 1)]
        #expect(SteelBrickPage.legs(legs, replacing: "a", with: leg("a", 1, minutes: 50), on: day(1)).map(\.durationMin) == [50, 30])
        #expect(SteelBrickPage.legs(legs, replacing: "a", with: leg("a", 3), on: day(1)).map(\.id) == ["b"])
        #expect(SteelBrickPage.legs(legs, replacing: "b", with: nil, on: day(1)).map(\.id) == ["a"])
        #expect(SteelBrickPage.legs([legs[0]], replacing: "a", with: leg("a", 3), on: day(1)).count == 1)
    }

    @Test("A chain done says each leg, its change, and how far and how fast it went")
    func aChainIsToldLegByLeg() {
        let ride = V1PlannedSessionItem(id: "a", date: day(0), type: "BIKE", rationale: "x"), run = V1PlannedSessionItem(id: "b", date: day(0), type: "RUN", rationale: "x")
        let rode = V1ActivityListItem(id: "rode", type: .bike, date: day(0), title: nil, duration: 3_600, distanceM: 28_000)
        let ran = V1ActivityListItem(id: "ran", type: .run, date: day(0).addingTimeInterval(3_724), title: nil, duration: 900, distanceM: 3_000)
        let legs = SteelBrickDonePage.legs(of: PlanDoneBrick(id: "c", legs: [.init(session: ride, activity: rode), .init(session: run, activity: ran)]))
        #expect(legs.map(\.sport) == [.bike, nil, .run] && legs.map(\.seconds) == [3_600, 124, 900])
        #expect(legs.map(\.activityId) == ["rode", nil, "ran"] && legs.last?.note?.hasSuffix("5:00 /km") == true)
        // Without its second recording, no change is made up.
        #expect(SteelBrickDonePage.legs(of: PlanDoneBrick(id: "c", legs: [.init(session: ride, activity: rode), .init(session: run, activity: nil)])).count == 2)
        // The coach's same words for two legs are said once.
        #expect(SteelBrickPage.why([ride, run]) == "x" && SteelBrickPage.why([V1PlannedSessionItem(id: "d", date: day(0))]) == nil)
    }

    @Test("A chain done ends with its last leg, even when one in between was not recorded")
    func aChainEndsWithItsLastLeg() {
        func leg(_ id: String, from start: Double, for duration: Double?) -> PlanDoneBrick.Leg {
            .init(session: V1PlannedSessionItem(id: id, date: day(0), type: "RUN"), activity: duration.map { V1ActivityListItem(id: id, type: .run, date: day(0).addingTimeInterval(start), title: nil, duration: $0) })
        }
        #expect(SteelBrickDonePage.end(of: PlanDoneBrick(id: "c", legs: [leg("a", from: 0, for: 600), leg("b", from: 0, for: nil), leg("c", from: 5_000, for: 900)])) == day(0).addingTimeInterval(5_900))
        #expect(SteelBrickDonePage.end(of: PlanDoneBrick(id: "c", legs: [leg("a", from: 0, for: nil)])) == nil)
    }

    @Test("A session changed after it was sent is no longer up to date on the watch, until it is sent again")
    func theWatchKeepsWhatItWasGiven() async {
        let plan = SteelDemoPlan(state: .day), token: () async throws -> String = { "t" }
        let desk = SteelSessionDesk(
            editor: PlanEditor(mutator: plan, tokenProvider: token, plan: PlanStore(client: plan, activityClient: SteelDemoActivities(state: .day), tokenProvider: token)),
            sessions: plan, activities: SteelDemoActivities(state: .day), tokenProvider: token, watch: TakingWatch(day: APIDate.dayString(day(1)))
        ) { true }
        await desk.readWatch()
        let date = day(1), run = V1PlannedSessionItem(id: "s", date: date, type: "RUN", durationMin: 40, garminWorkoutId: "w", garminWorkoutScheduledDate: APIDate.dayString(date))
        #expect(desk.watchState(of: run) == .sent)
        desk.outdate("s")
        #expect(desk.watchState(of: run) == .moved)
        _ = await desk.send(run)
        #expect(desk.watchState(of: run) == .sent)
    }

    @Test("A forecast speaks of the hour it was read for, and no longer once the session moves")
    func aForecastKeepsToItsHour() {
        let edit = SteelSessionEdit(item: V1PlannedSessionItem(id: "s", date: day(1), startTime: "18:00", type: "RUN", durationMin: 40))
        #expect(edit.keepsItsHour)
        edit.shift(by: 2)
        #expect(!edit.keepsItsHour)
        edit.undo()
        edit.move(to: day(2))
        #expect(!edit.keepsItsHour)
    }

    @Test("A chain asks its muscles for each sport's own load, or its minutes when a load is missing")
    func aChainAddsItsMuscles() {
        func first(_ bike: Double?, _ run: Double?, minutes: (Double, Double) = (60, 15)) -> Muscle? {
            SteelMuscleLoad.of([(sport: .bike, load: bike, minutes: minutes.0), (sport: .run, load: run, minutes: minutes.1)]).first?.muscle
        }
        #expect(first(100, 1) == .quads && first(1, 100) == .calves)
        #expect(first(nil, 1, minutes: (1, 100)) == .calves)
        // One sport alone reads as that sport, whatever its load.
        #expect(SteelMuscleLoad.portions(of: SteelMuscleLoad.of([(sport: .run, load: 50, minutes: 40)])).map(\.percent) == SteelMuscleLoad.portions(of: SteelMuscleLoad.of(.run)).map(\.percent))
    }

    @Test("A session with no forecast nor advice has no card for it")
    func theForecastIsSaidOnlyWhenThereIsOne() {
        let sky = V1SessionWeather(minTemperatureC: 4, maxTemperatureC: 7, maxPrecipitationProbabilityPct: 70, maxWindMps: 5)
        #expect(SteelGroundCard(sport: .run, conditions: .init(advisories: [], weather: sky), hour: 18) != nil)
        #expect(SteelGroundCard(sport: .swim, conditions: .init(advisories: [.coldRisk]), hour: nil) != nil)
        #expect(SteelGroundCard(sport: .run, conditions: .init(advisories: []), hour: 18) == nil)
        // The place is only asked where the answer changes something.
        #expect(SteelGroundChoice(sport: .run) != nil && SteelGroundChoice(sport: .swim) == nil)
    }

    @Test("A session to come says what it costs against a usual day, as an estimate once it is changed")
    func whatIsPlannedHasFigures() {
        let edit = SteelSessionEdit(item: V1PlannedSessionItem(id: "s", date: day(1), type: "RUN", durationMin: 40, load: 48))
        #expect(SteelPlannedFigures.figures(of: edit, usualDay: 40).map(\.value) == ["48"])
        #expect(SteelPlannedFigures.figures(of: edit, usualDay: 40).first?.note != nil && SteelPlannedFigures.figures(of: edit, usualDay: 0).first?.note == nil)
        edit.draft.durationMin = 20
        #expect(SteelPlannedFigures.figures(of: edit, usualDay: nil).map(\.value) == ["≈24"])
        #expect(SteelPlannedFigures.figures(of: SteelSessionEdit(item: V1PlannedSessionItem(id: "t", date: day(1), type: "RUN")), usualDay: 40).isEmpty)
    }

    @Test("Past the week a day is said by its date")
    func aFarDayIsDated() throws {
        let far = try #require(calendar.date(byAdding: .day, value: 12, to: .now))
        #expect(SteelNewSessionPage.dayName(far).hasSuffix(SteelSeasonWords.day(far)))
    }

    @Test("The settings say their widest gap and the change that closes it, or nothing")
    func theSettingsSayTheirGap() throws {
        func reach(_ json: String) throws -> SteelReachWords? { try SteelReachWords(JSONDecoder().decode(V1SeasonReach.self, from: Data(json.utf8)), race: "Bayman") }
        let needs = #""needs":{"hours":13,"longRideMin":300,"longRunMin":150},"now":{"hours":7.8,"longRideMin":120,"longRunMin":85}"#
        let week = #""reach":{"hours":12.4,"longRideMin":275,"longRunMin":150}"#
        let saturday = try #require(try reach("{\(needs),\"enough\":false,\"lever\":{\"openWeekday\":6,\"sessionsPerWeek\":null,\(week)}}"))
        #expect(saturday.lead.contains("2 h") && saturday.lead.contains("5 h") && saturday.lead.contains("Bayman"))
        #expect(saturday.short.contains("2 h") && saturday.short.contains("5 h"))
        let sessions = try #require(try reach("{\(needs),\"enough\":false,\"lever\":{\"openWeekday\":null,\"sessionsPerWeek\":7,\(week)}}"))
        #expect(sessions.word.contains("7") && sessions.word != saturday.word)
        #expect(try reach("{\(needs),\"enough\":true,\"lever\":null}") == nil)
    }
}

private struct TakingWatch: GarminWorkoutPushing {
    let day: String
    func sendToWatch(plannedSessionId _: String, replace _: Bool, token _: String) async throws -> V1GarminWorkoutReceipt {
        V1GarminWorkoutReceipt(workoutId: "w", scheduledDate: day, warnings: [], derived: false)
    }
}
