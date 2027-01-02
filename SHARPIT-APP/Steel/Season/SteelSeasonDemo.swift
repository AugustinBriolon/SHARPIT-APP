#if DEBUG
import SwiftUI

/// A made-up season: the plan toward two races, one race behind, and the best marks.
enum SteelSeasonDemo {
    static let states: [SteelDemo] = [.season, .phase, .race, .awaited, .goal, .number, .all, .records, .power, .review, .aims]

    nonisolated static func day(_ offset: Int) -> Date {
        let calendar = Calendar.current
        return calendar.date(byAdding: .day, value: offset, to: calendar.startOfDay(for: .now)) ?? .now
    }

    /// The page asked for alone; nil for the season itself, which lives in the shell.
    static func page(_ state: SteelDemo) -> AnyView? {
        guard states.contains(state), state != .season else { return nil }
        return AnyView(SteelSeasonDemoPage(state: state))
    }

    static func store(plans: any TrainingPlanServing = SteelDemoPlans()) -> SteelSeasonStore {
        let activities = SteelDemoActivities(state: .season), plan = SteelDemoPlan(state: .week)
        let token: () async throws -> String = { "demo" }
        let desk = SteelSessionDesk(
            editor: PlanEditor(mutator: plan, tokenProvider: token, plan: PlanStore(client: plan, activityClient: activities, tokenProvider: token)),
            sessions: plan, activities: activities, tokenProvider: token, hasGarmin: { false }
        )
        return SteelSeasonStore(
            goals: GoalStore(client: SteelDemoGoals(), plannedSessionClient: plan, activityClient: activities, tokenProvider: token),
            records: RecordsStore(client: SteelDemoRecords(), tokenProvider: token), plans: plans, desk: desk, modelContext: nil
        )
    }
}

private struct SteelSeasonDemoPage: View {
    let state: SteelDemo
    @State private var store = SteelSeasonDemo.store()
    @State private var isReady = false

    var body: some View {
        ZStack {
            if isReady {
                switch state {
                case .phase: SteelPhasePage(store: store, phase: .base) { _ in }
                case .race: SteelGoalPage(store: store, id: "lacanau", usualDay: 40) { _ in }
                case .awaited: SteelGoalPage(store: store, id: "awaited", usualDay: 40) { _ in }
                case .goal: SteelGoalFormPage(store: store, goal: nil)
                case .number: SteelGoalFormPage(store: store, goal: nil, kind: .metric)
                case .aims: SteelGoalsPage(store: store, me: SteelMeStore(services: SteelMeDemo.services(), tokenProvider: { "demo" }, modelContext: nil), usualDay: 40) { _ in }
                case .all: SteelAllPage(store: store, usualDay: 40) { _ in }
                case .records: SteelRecordsPage(store: store, usualDay: 40) { _ in }
                case .power: SteelRecordsPage(store: store, usualDay: 40, sport: .bike) { _ in }
                case .review:
                    SteelReviewPage(store: WeeklyReviewStore(client: SteelDemoReviews(), tokenProvider: { "demo" }), activities: store.goals.activities) {}
                default: EmptyView()
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .steelPage()
        .task {
            await store.load()
            isReady = true
        }
    }
}

struct SteelDemoGoals: GoalServing {
    func goals(token _: String) async throws -> [V1Goal] {
        let history = zip([42, 35, 28, 21, 14, 7], [6.15, 6.12, 6.1, 6.05, 6.03, 6.01]).map { days, hours in
            V1RaceProjection.HistoryPoint(weekKey: "\(days)", date: SteelSeasonDemo.day(-days), finishSec: hours * 3_600)
        }
        let projection = V1RaceProjection(
            finishSec: 21_507, lowSec: 20_820, highSec: 22_200, targetSec: 18_900, deltaSec: 2_607,
            legs: [.init(kind: .swim, sec: 2_024), .init(kind: .t1, sec: 317), .init(kind: .bike, sec: 11_923), .init(kind: .t2, sec: 232), .init(kind: .run, sec: 7_011)],
            confidence: .medium, missing: [String(localized: "Une sortie vélo de plus de 2 h avec un capteur de puissance")], todaySec: 21_660, regularity: 0.82, history: history
        )
        let levels = await kept.levels
        return [
            V1Goal(id: "lacanau", title: "Lacanau", kind: .race, targetDate: SteelSeasonDemo.day(123), location: "Lacanau", priority: .b, raceFormat: "Triathlon L", targetPerformance: "5h15", discipline: "TRIATHLON", formatKey: "TRI_L", createdAt: SteelSeasonDemo.day(-60), status: .upcoming, projection: projection),
            V1Goal(id: "bayman", title: "Bayman", kind: .race, targetDate: SteelSeasonDemo.day(291), location: "Mont-Saint-Michel", priority: .a, raceFormat: "Triathlon XXL", targetPerformance: "12h00", discipline: "TRIATHLON", formatKey: "TRI_XXL", status: .upcoming),
            V1Goal(id: "ten", title: SteelDemo.said("10 km en 45:00"), kind: .metric, startValue: 47.2, currentValue: 46.35, targetValue: 45, unit: "min", targetDate: SteelSeasonDemo.day(68)),
            V1Goal(id: "awaited", title: SteelDemo.said("Foulées de Noël"), kind: .race, targetDate: SteelSeasonDemo.day(-2), priority: .c, raceFormat: "10 km", status: .awaitingResult),
            V1Goal(id: "versailles", title: "Versailles", kind: .race, targetDate: SteelSeasonDemo.day(-73), location: "Versailles", achieved: true, priority: .a, raceFormat: "Triathlon L", targetPerformance: "6h00", status: .done, result: .init(activityId: "raced", durationSec: 20_400)),
        ].map { goal in
            guard let level = levels[goal.id] else { return goal }
            var goal = goal
            goal.priority = level
            return goal
        }
    }

    func createGoal(_ input: CreateGoalInput, token _: String) async throws -> V1Goal {
        V1Goal(title: input.title, kind: input.kind, startValue: input.startValue, currentValue: input.currentValue, targetValue: input.targetValue, unit: input.unit, targetDate: input.targetDate, location: input.location, priority: input.priority, raceFormat: input.raceFormat, targetPerformance: input.targetPerformance)
    }
    func toggleAchieved(id _: String, achieved _: Bool, token _: String) async throws -> V1Goal { throw SharpitAPIError.server }
    func deleteGoal(id _: String, token _: String) async throws {}
    func updateGoal(id: String, fields: [String: JSONValue], token: String) async throws -> V1Goal {
        if case .string(let letter)? = fields["priority"], let priority = GoalPriority(rawValue: letter) { await kept.keep(priority, of: id) }
        guard let goal = try await goals(token: token).first(where: { $0.id == id }) else { throw SharpitAPIError.server }
        return goal
    }

    private let kept = Kept()
    /// The levels given while the demo runs.
    private actor Kept {
        private(set) var levels: [String: GoalPriority] = [:]
        func keep(_ level: GoalPriority, of id: String) { levels[id] = level }
    }
}

/// Forty-two weeks, lighter one in four, cut down before the race.
struct SteelDemoPlans: TrainingPlanServing {
    func fetchActivePlan(token _: String) async throws -> V1TrainingPlan? { Self.plan }
    func generatePlan(goalId _: String, token _: String) async throws -> V1TrainingPlan { Self.plan }
    func archivePlan(id _: String, token _: String) async throws {}
    func fetchReach(token _: String) async throws -> V1SeasonReach? {
        V1SeasonReach(
            needs: .init(hours: 13, longRideMin: 300, longRunMin: 150), now: .init(hours: 7.8, longRideMin: 120, longRunMin: 85), enough: false,
            lever: .init(openWeekday: 6, sessionsPerWeek: nil, reach: .init(hours: 12.4, longRideMin: 275, longRunMin: 150))
        )
    }

    nonisolated static var plan: V1TrainingPlan {
        let calendar = Calendar.current
        let monday = calendar.dateInterval(of: .weekOfYear, for: .now)?.start ?? .now
        let weeks = (0..<47).map { index in
            let phase: V1PlanPhase = switch index { case ..<19: .base; case ..<37: .build; case ..<43: .peak; case ..<46: .taper; default: .race }
            let isLight = index % 4 == 3 && index < 40
            let load = index < 43 ? (238 + Double(index) * 11.4) * (isLight ? 0.72 : 1) : [417, 334, 250, 179][index - 43]
            return V1PlanWeek(
                id: "w\(index)", weekStart: calendar.date(byAdding: .day, value: 7 * (index - 5), to: monday) ?? monday, weekIndex: index, phase: phase,
                targetLoad: load, targetHours: load / 56, focus: isLight ? nil : String(localized: "Volume aérobie, une séance au seuil"), isDeload: isLight
            )
        }
        return V1TrainingPlan(id: "plan", goalId: "bayman", raceDate: SteelSeasonDemo.day(291), startDate: weeks[0].weekStart, weeks: weeks)
    }
}

struct SteelDemoRecords: RecordsServing {
    func records(token _: String) async throws -> V1Records {
        func entry(_ rank: Int, _ value: Double, _ shown: String, _ days: Int, _ title: String? = nil) -> V1RecordEntry {
            V1RecordEntry(rank: rank, value: value, displayValue: shown, activityId: "ran", date: SteelSeasonDemo.day(-days), title: title)
        }
        let runs: [(Int, String, Double, String, Int)] = [
            (400, "400 m", 71, "1:11", 280), (1_000, "1 km", 216, "3:36", 336), (1_609, "Mile", 384, "6:24", 203), (5_000, "5 km", 1_247, "20:47", 21),
            (10_000, "10 km", 2_781, "46:21", 300), (21_097, "Semi", 5_958, "1:39:18", 300), (42_195, "Marathon", 14_005, "3:53:25", 254),
        ]
        let watts: [(Int, String, Double)] = [(5, "5 s", 517), (30, "30 s", 432), (60, "1 min", 364), (300, "5 min", 274), (1_200, "20 min", 229), (3_600, "1 h", 210)]
        return V1Records(
            prs: V1RecordGroups(run: [
                V1RecordCategory(key: "long", label: "Plus longue sortie", entries: [entry(1, 42.7, "42,7 km", 254)]),
                V1RecordCategory(key: "climb", label: "Plus gros dénivelé", entries: [entry(1, 472, "472 m", 90)]),
            ], bike: [V1RecordCategory(key: "ride", label: "Plus longue sortie", entries: [entry(1, 120, "120 km", 150)])],
            swim: [V1RecordCategory(key: "swim", label: "Meilleure allure moyenne", entries: [entry(1, 108, "1:48/100 m", 40)])]),
            powerCurve: watts.map { V1PowerCurvePoint(seconds: $0.0, label: $0.1, watts: $0.2, activityId: "rode", date: SteelSeasonDemo.day(-188), title: "Zwift") },
            runBests: runs.map { run in
                V1RunBest(meters: run.0, label: run.1, entries: [
                    entry(1, run.2, run.3, run.4, "Paris, sur piste"), entry(2, run.2 * 1.06, RaceTime.clock(run.2 * 1.06), run.4 + 30, "Colombes"), entry(3, run.2 * 1.08, RaceTime.clock(run.2 * 1.08), run.4 + 90),
                ])
            }, streamsAnalyzed: 180, totalActivities: 416
        )
    }
}

struct SteelDemoReviews: WeeklyReviewServing {
    func latestReview(token: String) async throws -> V1WeeklyReview? { try await generateReview(token: token) }

    func generateReview(token _: String) async throws -> V1WeeklyReview {
        let monday = await MainActor.run { Calendar.current.date(byAdding: .day, value: -7, to: Calendar.current.dateInterval(of: .weekOfYear, for: .now)?.start ?? .now) ?? .now }
        return V1WeeklyReview(id: "review", weekStart: APIDate.dayString(monday), content: """
        ## Bilan d'entraînement
        Tu as fait **tes cinq séances**, pour presque le double de la charge d’avant.

        ## Ce qui a bien marché
        - Natation tombée juste, trois blocs entre 1:48 et 1:51
        - Tes nuits t’ont porté, 8 h 48 en moyenne

        ## Écarts à surveiller
        - Dimanche, ta récupération est partie trop vite

        ## Une action
        - Commence par ta mobilité, lundi à 12 h 30
        """, stats: V1WeeklyStats(
            byType: [.init(type: "BIKE", count: 2, durationMin: 160), .init(type: "SWIM", count: 1, durationMin: 45), .init(type: "STRENGTH", count: 1, durationMin: 30), .init(type: "RUN", count: 1, durationMin: 25)],
            sessionsDone: 5, sessionsPlanned: 5, sessionsCompleted: 5, totalLoad: 226, totalDurationMin: 260,
            prevTotalLoad: 198, sleep: .init(avgDurationMin: 528), recovery: .init(avgReadiness: 71)
        ))
    }
}
#endif
