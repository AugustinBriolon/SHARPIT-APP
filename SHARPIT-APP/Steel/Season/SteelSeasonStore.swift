import Foundation
import Observation
import SwiftData

/// What the season is read from: the goals, the plan drawn toward them, and the best marks.
@Observable
final class SteelSeasonStore {
    let goals: GoalStore
    let records: RecordsStore
    let desk: SteelSessionDesk
    private(set) var plan: V1TrainingPlan?
    /// Until then, no plan is not known to be none.
    private(set) var hasReadPlan = false
    /// What the athlete's own week can hold of the race; nil when nothing is short.
    private(set) var reach: V1SeasonReach?
    /// A plan is being drawn, or put away.
    private(set) var isPlanning = false
    /// Why the plan could not be drawn, in the server's words when it has some.
    private(set) var notice: String?
    /// The page open over the year.
    var leaf: SteelSeasonLeaf?

    /// What the widgets and the search were last given.
    @ObservationIgnored private(set) var shared: [V1ActivityListItem] = []
    private let plans: any TrainingPlanServing
    private let modelContext: ModelContext?

    init(goals: GoalStore, records: RecordsStore, plans: any TrainingPlanServing, desk: SteelSessionDesk, modelContext: ModelContext?) {
        self.goals = goals
        self.records = records
        self.plans = plans
        self.desk = desk
        self.modelContext = modelContext
    }

    func load() async { await SharpitLastAnswer.load(self) { await readAll() } }

    /// The year as the iPhone kept it, before the server is asked.
    func recall() async { await SharpitLastAnswer.recall(self) { await readAll() } }

    private func readAll() async {
        async let records: Void = records.load()
        async let plan: Void = readPlan()
        await goals.load(keptIn: modelContext)
        share(goals.activities)
        _ = await (records, plan)
    }

    /// The sessions done reach the widgets and the iPhone's search. Never from what the iPhone kept: a sync in
    /// the background may have told the widgets more since.
    private func share(_ activities: [V1ActivityListItem]) {
        guard !SharpitLastAnswer.isRecalling, !activities.isEmpty, activities != shared else { return }
        shared = activities
        WidgetSnapshotPublisher.publish(activities)
        SpotlightIndex.indexActivities(activities)
        Task(priority: .utility) { [desk] in
            guard let token = try? await desk.tokenProvider() else { return }
            await WidgetSnapshotPublisher.publishLatestActivity(from: activities, client: desk.activities, token: token)
        }
    }

    private func readPlan() async {
        guard let token = try? await desk.tokenProvider() else { return }
        // A read that failed keeps the plan already shown; one that answers « none » is an answer. `try?` takes both for nil.
        do { plan = try await plans.fetchActivePlan(token: token) } catch { return }
        hasReadPlan = true
        // A line under the season: without it the page says the rest.
        guard plan != nil else { return reach = nil }
        if let short = try? await plans.fetchReach(token: token) { reach = short }
    }

    // MARK: - What the year says

    var year: SteelYear? { SteelYear(season: weeks, goals: goals.goals, short: gap.flatMap { gap in plan.map { ($0.goalId, gap.short) } }) }
    /// What was done and what is asked, a week at a time.
    var weeks: SteelSeasonWeeks { SteelSeasonWeeks(plan: plan, goals: goals.goals, activities: goals.activities) }
    /// What the athlete's week cannot hold of the race the plan leads to.
    var gap: SteelReachWords? {
        guard let reach, let race = plan.flatMap({ goals.goal(id: $0.goalId) }) else { return nil }
        return SteelReachWords(reach, race: race.title)
    }
    var phases: [SteelPhase] { plan.map { SteelPhase.all(of: $0) } ?? [] }

    /// The goals still to come, dated ones first.
    var ahead: [V1Goal] { goals.activeGoalsOrdered.filter { $0.raceStatus != .awaitingResult } }

    /// Races run, the last first.
    var behind: [V1Goal] {
        goals.completedGoals.sorted { ($0.targetDate ?? .distantPast) > ($1.targetDate ?? .distantPast) }
    }

    /// What was done since the first of January.
    var thisYear: (sessions: Int, seconds: Double) {
        let start = Calendar.current.dateInterval(of: .year, for: .now)?.start ?? .now
        let done = goals.activities.filter { $0.date >= start }
        return (done.count, done.reduce(0) { $0 + ($1.duration ?? 0) })
    }

    /// What was really done in a week of the plan, in seconds.
    func done(in week: V1PlanWeek) -> Double {
        let end = Calendar.current.date(byAdding: .day, value: 7, to: week.weekStart) ?? week.weekStart
        return goals.activities.filter { $0.date >= week.weekStart && $0.date < end }.reduce(0) { $0 + ($1.duration ?? 0) }
    }

    // MARK: - A goal

    func toggleReached(_ goal: V1Goal) async {
        await goals.toggleAchieved(goal)
        if goals.goal(id: goal.id)?.achieved == goal.achieved { sayRefusal() }
    }

    func delete(goal id: String) async {
        await goals.delete(id: id)
        // The plan that led to it went with it.
        if goals.goal(id: id) == nil { await readPlan() } else { sayRefusal() }
    }

    /// The goals put the change back by themselves, without a word.
    private func sayRefusal() {
        if let reason = goals.errorMessage { SharpitWriteFailures.shared.report(reason) }
    }

    // MARK: - The plan

    /// Drawn again from today; the sessions already in the calendar stay.
    func draw(for goalId: String) async {
        await planning {
            self.plan = try await self.plans.generatePlan(goalId: goalId, token: try await self.desk.tokenProvider())
        }
    }

    func stop() async -> Bool {
        guard let plan else { return true }
        return await planning {
            try await self.plans.archivePlan(id: plan.id, token: try await self.desk.tokenProvider())
            self.plan = nil
        }
    }

    @discardableResult
    private func planning(_ work: () async throws -> Void) async -> Bool {
        guard !isPlanning else { return false }
        (isPlanning, notice) = (true, nil)
        defer { isPlanning = false }
        do {
            try await work()
            return true
        } catch let error as TrainingPlanError {
            notice = error.localizedDescription
        } catch {
            notice = SharpitErrorGuidance.message(for: error, subject: String(localized: "Ton plan"))
        }
        return false
    }
}

enum SteelSeasonLeaf: Identifiable, Hashable {
    case phase(V1PlanPhase)
    case goal(String)
    case newGoal, all, records, availability

    var id: Self { self }
}
