import Foundation
import Observation
import SwiftData

@MainActor
@Observable
final class GoalStore {
    /// Every change reaches the « Prochain objectif » widget: a race added, done or deleted.
    private(set) var goals: [V1Goal] = [] {
        didSet {
            guard goals != oldValue else { return }
            WidgetSnapshotPublisher.publish(goals)
            SpotlightIndex.indexGoals(goals)
            // Kept on every change, a write's included, so a goal deleted never comes back
            // from the cache at the next launch.
            ResponseCache.write(goals, key: ResponseCacheKey.goals, context: keptContext)
        }
    }
    /// The goals were read at least once, from the server or from the iPhone: an empty list
    /// is then the athlete's, not a page still loading.
    private(set) var hasAnswer = false
    /// Objectifs draws its skeleton only while nothing is known yet.
    var showsSkeleton: Bool { isLoading && !hasAnswer }
    private(set) var sessions: [V1PlannedSessionItem] = []
    private(set) var activities: [V1ActivityListItem] = []
    /// Each time a goal was reached, newest first — « Réalisations récentes », at the foot of Objectifs.
    private(set) var achievements: [V1GoalAchievement] = []
    private(set) var isLoading = false
    private(set) var errorMessage: String?
    /// Set when a goal was just marked reached and the server took it: a win the page can follow.
    private(set) var lastReachedAt: Date?

    private let client: any GoalServing
    private let plannedSessionClient: (any PlannedSessionServing)?
    private let profileClient: (any AthleteProfileServing)?
    private let activityClient: (any ActivityServing)?
    let tokenProvider: () async throws -> String
    /// Where the goals are kept between launches, once a page handed it over.
    @ObservationIgnored private var keptContext: ModelContext?

    /// What an achievement's session opens with, pushed in the Objectifs stack.
    var sessionReader: (any ActivityServing)? { activityClient }

    /// What « Compléter mes seuils » opens with, pushed in the Objectifs stack.
    var thresholdsClient: (any AthleteProfileServing)? { profileClient }

    /// How many achievements the page lists, as the web's history does.
    static let achievementsLimit = 15

    init(
        client: any GoalServing,
        plannedSessionClient: (any PlannedSessionServing)? = PlannedSessionClient(),
        profileClient: (any AthleteProfileServing)? = AthleteProfileClient(),
        activityClient: (any ActivityServing)? = ActivityClient(),
        tokenProvider: @escaping () async throws -> String
    ) {
        self.client = client
        self.plannedSessionClient = plannedSessionClient
        self.profileClient = profileClient
        self.activityClient = activityClient
        self.tokenProvider = tokenProvider
    }

    var activeGoals: [V1Goal] {
        goals.filter { !$0.isReached }
    }

    var completedGoals: [V1Goal] {
        goals.filter(\.isReached)
    }

    /// « Réalisations récentes » without a reached goal's single result, which its « Atteints »
    /// card already reads: the list keeps the periods of goals reached again and again.
    var recentAchievements: [V1GoalAchievement] {
        GoalOrdering.recentAchievements(achievements, reachedGoalIds: Set(completedGoals.map(\.id)))
    }

    /// Races past their day with no result yet: « Ta course est passée ».
    var racesAwaitingResult: [V1Goal] {
        goals.filter { $0.raceStatus == .awaitingResult }
    }

    /// The sessions of a race's day, the longest first — what « Lier ma séance » offers.
    func raceDayActivities(for goal: V1Goal) -> [V1ActivityListItem] {
        GoalOrdering.raceDayActivities(for: goal, in: activities)
    }

    /// Links a session to a race as its result: the race reads done on the tap, the server
    /// marks it reached, and the goals are read back; a refusal puts the race back.
    func linkResult(_ activity: V1ActivityListItem, to goal: V1Goal) async {
        guard let mutator = activityClient as? any ActivityMutating,
              let index = goals.firstIndex(where: { $0.id == goal.id }) else { return }
        let previous = goals[index]
        goals[index].status = .done
        goals[index].result = V1GoalRaceResult(activityId: activity.id, durationSec: activity.duration)
        do {
            try await SharpitRetry.run {
                try await mutator.updateActivity(id: activity.id, fields: ["goalId": .string(goal.id)], token: try await tokenProvider())
            }
            await activityClient?.invalidateActivities()
            await load()
        } catch {
            if let idx = goals.firstIndex(where: { $0.id == goal.id }) { goals[idx] = previous }
            SharpitWriteFailures.shared.report(String(localized: "La séance n’a pas pu être liée à la course. Réessaie dans un instant."))
        }
    }

    /// The race the season is built toward: the nearest upcoming principal race, else the nearest
    /// upcoming race of any role. Nil when no race lies ahead.
    var nextRace: V1Goal? {
        GoalOrdering.nextRace(in: goals)
    }

    /// The principal ahead and the races leading to it; nil without a principal.
    var seasonTimeline: GoalSeason.Timeline? {
        GoalSeason.timeline(in: goals)
    }

    var seasonConflicts: [GoalSeason.Conflict] {
        GoalSeason.conflicts(in: goals)
    }

    /// « Passer X en course étape », from the season notice or the form's confirmation.
    func setPriority(_ priority: GoalPriority, of goal: V1Goal) {
        let original = GoalDraft(goal: goal)
        var draft = original
        draft.priority = priority
        update(goal, with: draft, from: original)
    }

    /// Active goals in the order an athlete reads them: dated ones soonest first, then the
    /// undated, each group by title.
    var activeGoalsOrdered: [V1Goal] {
        GoalOrdering.active(activeGoals)
    }

    func goal(id: String) -> V1Goal? {
        goals.first { $0.id == id }
    }

    /// The sessions raced for a goal; none when the server cannot say (offline, or a server
    /// that predates the link) — the section is then simply absent.
    func linkedActivities(goalId: String) async -> [V1GoalLinkedActivity] {
        guard let token = try? await tokenProvider() else { return [] }
        return (try? await client.linkedActivities(goalId: goalId, token: token)) ?? []
    }

    /// Reads the goals. With `keptIn`, the goals last read are shown first when none are held,
    /// so Objectifs never opens on a skeleton for goals the iPhone already knows.
    func load(keptIn modelContext: ModelContext? = nil) async {
        guard !isLoading else { return }
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        if let modelContext { keptContext = modelContext }
        if !hasAnswer,
           let kept = ResponseCache.read([V1Goal].self, key: ResponseCacheKey.goals, context: keptContext) {
            goals = kept
            hasAnswer = true
        }
        do {
            let token = try await tokenProvider()
            // Sessions and activities feed the volume stats and « Lier ma séance »; asked for beside the
            // goals, they no longer wait for them.
            async let fetchedGoals = client.goals(token: token)
            async let fetchedSessions = fetchSessions(token: token)
            async let fetchedActivities = fetchActivities(token: token)
            async let fetchedAchievements = fetchAchievements(token: token)

            let (s, a) = await (fetchedSessions, fetchedActivities)
            // A read that failed leaves what was shown.
            if let s { self.sessions = s }
            if let a { self.activities = a }
            let read = try await fetchedGoals
            // The goals have their own copy, which a change made here reaches at once.
            if !SharpitLastAnswer.isRecalling || !hasAnswer { goals = read }
            hasAnswer = true
            // A history that failed to read keeps what was shown: it is never the page's error.
            if let reached = await fetchedAchievements { self.achievements = reached }
        } catch is CancellationError {
        } catch SharpitAPIError.unauthorized {
            errorMessage = String(localized: "Session expirée")
        } catch {
            errorMessage = String(localized: "Impossible de charger les objectifs")
            // Goals already on screen stay; the failed refresh is said once, in the toast.
            if hasAnswer { SharpitWriteFailures.shared.reportStaleRead(String(localized: "Objectifs non actualisés.")) }
        }
    }

    private func fetchSessions(token: String) async -> [V1PlannedSessionItem]? {
        guard let client = plannedSessionClient else { return [] }
        let now = Date()
        let from = Calendar.current.date(byAdding: .year, value: -1, to: now) ?? now
        let to = Calendar.current.date(byAdding: .year, value: 1, to: now) ?? now
        return try? await client.plannedSessions(from: from, to: to, token: token)
    }

    func refreshAchievements() async {
        guard let token = try? await tokenProvider() else { return }
        if let reached = await fetchAchievements(token: token) { achievements = reached }
    }

    private func fetchAchievements(token: String) async -> [V1GoalAchievement]? {
        try? await client.achievements(limit: Self.achievementsLimit, token: token)
    }

    private func fetchActivities(token: String) async -> [V1ActivityListItem]? {
        guard let client = activityClient else { return [] }
        // The same year back as the planned sessions beside them: what a goal's volume reads.
        return try? await client.lastYear(token: token)
    }

    func volumeStats(for goal: V1Goal) -> GoalVolumeStats {
        GoalAnalyticsEngine.computeVolumeStats(goal: goal, sessions: sessions, activities: activities)
    }

    /// The server's projection, read as the page shows it; nil for a goal that is not a race.
    func raceProjection(for goal: V1Goal) -> RaceProjectionReadout? {
        guard goal.kind == .race else { return nil }
        return goal.projection.map { RaceProjectionReadout($0) }
    }

    @discardableResult
    func create(_ input: CreateGoalInput) async -> Bool {
        do {
            let newGoal = try await SharpitRetry.run {
                try await client.createGoal(input, token: try await tokenProvider())
            }
            goals.append(newGoal)
            await refreshGoals()
            return true
        } catch {
            errorMessage = String(localized: "Impossible de créer l'objectif")
            return false
        }
    }

    /// Shown on the tap and sent behind; a refusal puts the goal back and says why.
    func update(_ goal: V1Goal, with draft: GoalDraft, from original: GoalDraft) {
        let fields = draft.changes(from: original)
        guard !fields.isEmpty, let index = goals.firstIndex(where: { $0.id == goal.id }) else { return }
        let previous = goals[index]
        goals[index] = previous.applying(draft)
        Task {
            do {
                let updated = try await SharpitRetry.run {
                    try await client.updateGoal(id: goal.id, fields: fields, token: try await tokenProvider())
                }
                if let idx = goals.firstIndex(where: { $0.id == updated.id }) { goals[idx] = updated }
                await refreshGoals()
            } catch {
                if let idx = goals.firstIndex(where: { $0.id == goal.id }) { goals[idx] = previous }
                if case SharpitAPIError.message(let reason) = error {
                    SharpitWriteFailures.shared.report(String(localized: "Objectif non modifié : \(reason)"))
                } else {
                    SharpitWriteFailures.shared.report(String(localized: "Objectif non modifié."))
                }
            }
        }
    }

    /// A role or a day changed on one race moves the season of the others (`seasonConflict`):
    /// read the goals again, quietly; a failed read keeps what is shown.
    private func refreshGoals() async {
        guard let token = try? await tokenProvider(),
              let fresh = try? await client.goals(token: token) else { return }
        goals = fresh
    }

    func toggleAchieved(_ goal: V1Goal) async {
        let newAchieved = !goal.achieved
        guard let index = goals.firstIndex(where: { $0.id == goal.id }) else { return }
        goals[index].achieved = newAchieved
        do {
            let updated = try await SharpitRetry.run {
                try await client.toggleAchieved(id: goal.id, achieved: newAchieved, token: try await tokenProvider())
            }
            if let idx = goals.firstIndex(where: { $0.id == updated.id }) {
                goals[idx] = updated
            }
            if newAchieved { lastReachedAt = .now }
            // Marking a goal reached writes an achievement server-side.
            await refreshAchievements()
        } catch {
            // Revert on error
            if let idx = goals.firstIndex(where: { $0.id == goal.id }) {
                goals[idx].achieved = !newAchieved
            }
            errorMessage = String(localized: "Mise à jour impossible")
        }
    }

    func delete(id: String) async {
        let backup = goals
        goals.removeAll { $0.id == id }
        do {
            try await SharpitRetry.run {
                try await client.deleteGoal(id: id, token: try await tokenProvider())
            }
        } catch {
            goals = backup
            errorMessage = String(localized: "Suppression impossible")
        }
    }
}

nonisolated enum GoalOrdering {
    static func recentAchievements(
        _ achievements: [V1GoalAchievement],
        reachedGoalIds: Set<String>
    ) -> [V1GoalAchievement] {
        achievements.filter { !($0.periodKey == "_performance" && reachedGoalIds.contains($0.goal.id)) }
    }

    static func nextRace(in goals: [V1Goal], now: Date = Date(), calendar: Calendar = .current) -> V1Goal? {
        let today = calendar.startOfDay(for: now)
        let upcoming = goals
            .filter { !$0.isReached && $0.kind == .race }
            .compactMap { goal -> (V1Goal, Date)? in
                guard let date = goal.targetDate, calendar.startOfDay(for: date) >= today else { return nil }
                return (goal, date)
            }
            .sorted { $0.1 < $1.1 }
        return (upcoming.first { $0.0.role == .primary } ?? upcoming.first)?.0
    }

    static func raceDayActivities(
        for goal: V1Goal,
        in activities: [V1ActivityListItem],
        calendar: Calendar = .current
    ) -> [V1ActivityListItem] {
        guard let day = goal.targetDate else { return [] }
        return activities
            .filter { calendar.isDate($0.date, inSameDayAs: day) }
            .sorted { ($0.duration ?? 0) > ($1.duration ?? 0) }
    }

    static func active(_ goals: [V1Goal]) -> [V1Goal] {
        goals.sorted { lhs, rhs in
            switch (lhs.targetDate, rhs.targetDate) {
            case let (l?, r?): l < r
            case (.some, nil): true
            case (nil, .some): false
            case (nil, nil): lhs.title.localizedCompare(rhs.title) == .orderedAscending
            }
        }
    }
}
