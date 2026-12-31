import Foundation
import Observation

/// A session done and what is around it: what was asked, the last one like it, the athlete's own
/// answers, and the rare corrections.
@Observable
final class SteelDoneStore {
    let id: String
    let desk: SteelSessionDesk
    /// The prescription it was done from.
    private(set) var asked: V1PlannedSessionItem?
    /// What went around it, and what was said of each part.
    private(set) var routines: V1SessionRoutines?
    private(set) var last: V1ActivityListItem?
    /// What it was for, as the season knows it.
    private(set) var goal: V1Goal?
    private(set) var records: [ActivityRecordWin] = []
    /// Pains owed a word after a session of the last week.
    private(set) var pains: [PainReassessment] = []
    private(set) var zones: SensitiveZonesStore?
    /// What the coach would change after the answers given here.
    private(set) var adaptFocus: String?
    /// The declared condition this session is asked about, and what was said of it.
    private(set) var health: V1HealthCheckIn?
    private(set) var isAsking = false
    private(set) var notice: String?
    var needsPro = false

    /// Told that the week, the day or the list read something that has changed.
    @ObservationIgnored var onChanged: () -> Void = {}

    private let postSession: any PostSessionCheckInServing
    private let goals: any GoalServing
    private var answers: ActivitySubjectiveStore?
    /// The answers the server has: what a failed one goes back to.
    @ObservationIgnored private var kept: (rpe: Double?, feeling: String?) = (nil, nil)

    init(
        id: String, desk: SteelSessionDesk, postSession: any PostSessionCheckInServing = PostSessionCheckInClient(),
        goals: any GoalServing = GoalClient()
    ) {
        self.id = id
        self.desk = desk
        self.postSession = postSession
        self.goals = goals
        // Read ahead, the page stands whole from its first frame.
        recallPlan()
    }

    var recording: SteelRecording? { desk.recordings[id] }
    var failure: String? { desk.recordings.failures[id] }
    var lastRecording: SteelRecording? { last.flatMap { desk.recordings[$0.id] } }

    func load() async {
        records = ActivityWinsReadout.records(of: id, in: RecordsClient().storedRecords())
        await desk.recordings.readKept(id)
        recallPlan()
        await desk.recordings.read(id, isFresh: true)
        guard let detail = recording?.detail else { return }
        async let plan: Void = readPlan(of: detail)
        async let before: Void = readLast(of: detail)
        async let body: Void = readBody(of: detail)
        async let aim: Void = readGoal(of: detail)
        _ = await (plan, before, body, aim)
        await waitForReading()
    }

    /// The prescription as the iPhone last kept it.
    private func recallPlan() {
        guard asked == nil, let planned = recording?.detail.plannedSession?.id, let kept = desk.sessions.storedPlannedSession(id: planned) else { return }
        (asked, routines) = (kept, kept.breakdown?.routines)
    }

    /// The plan is read around the day: a session may sit a day apart from the activity.
    private func readPlan(of detail: V1ActivityDetail) async {
        guard let id = detail.plannedSession?.id, let token = try? await desk.tokenProvider() else { return }
        let day = Calendar.current.startOfDay(for: detail.date)
        guard let from = Calendar.current.date(byAdding: .day, value: -7, to: day), let to = Calendar.current.date(byAdding: .day, value: 7, to: day),
              let sessions = try? await desk.sessions.plannedSessions(from: from, to: to, token: token) else { return }
        asked = sessions.first { $0.id == id }
        routines = asked?.breakdown?.routines
    }

    /// Only a session without a plan stands beside the one before it.
    private func readLast(of detail: V1ActivityDetail) async {
        guard detail.plannedSession?.id == nil else { return }
        let name = detail.said.name
        last = await desk.last(like: name, sport: detail.type, before: detail.date)
        if let last { await desk.recordings.read(last.id) }
    }

    /// The session names its goal; the days left and the forecast are the season's.
    private func readGoal(of detail: V1ActivityDetail) async {
        if goal?.id != detail.aim?.id { goal = nil }
        await desk.readGoal(detail.aim?.id) { goal = $0 }
    }

    private func readBody(of detail: V1ActivityDetail) async {
        guard Date.now.timeIntervalSince(detail.date) <= PainReassessment.freshness else { return }
        let zones = zones ?? SensitiveZonesStore(tokenProvider: desk.tokenProvider)
        self.zones = zones
        await zones.load()
        pains = PainReassessment.due(after: detail.date, zones: zones.zones?.zones ?? [])
        guard let token = try? await desk.tokenProvider() else { return }
        guard let status = try? await postSession.postSessionStatus(activityId: id, token: token) else { return }
        (adaptFocus, health) = (status.adaptFocus, status.health)
    }

    /// Shown on the tap, and taken back when it could not be sent.
    func answerHealth(_ answer: V1HealthCheckIn.Answer) {
        guard let before = health, before.answered != answer.id else { return }
        health?.answered = answer.id
        health?.advice = nil
        Task {
            do {
                let status = try await SharpitRetry.run {
                    try await postSession.answerHealth(before.key, answer: answer.id, activityId: id, token: try await desk.tokenProvider())
                }
                // A quicker second answer keeps its own.
                guard health?.answered == answer.id else { return }
                (adaptFocus, health) = (status.adaptFocus, status.health)
            } catch {
                guard health?.answered == answer.id else { return }
                health = before
                SharpitWriteFailures.shared.report(String(localized: "Ta réponse n’est pas passée. Réessaie dans un instant."))
            }
        }
    }

    /// The reading against the plan lands a few seconds after the session: it is looked for a while.
    private func waitForReading() async {
        for _ in 0..<6 {
            guard let detail = recording?.detail,
                  detail.plannedSession?.awaitsAnalysis(sessionDate: detail.date, duration: detail.duration) == true else { return }
            try? await Task.sleep(for: .seconds(10))
            if Task.isCancelled { return }
            await SharpitReadShare.shared.forget()
            await desk.recordings.read(id, isFresh: true)
        }
    }

    // MARK: - Answering

    func answer(_ effort: SteelEffortWord) {
        guard let detail = recording?.detail else { return }
        write(detail.withSubjective(rpe: Double(effort.rawValue), feeling: detail.feeling), over: detail) { $0.setRPE(effort.rawValue) }
    }

    func answer(_ feeling: SessionFeeling) {
        guard let detail = recording?.detail else { return }
        write(detail.withSubjective(rpe: detail.rpe, feeling: feeling.storedValue), over: detail) { $0.setFeeling(feeling) }
    }

    /// Both answers go through one store: each write sends the two.
    private func write(_ answered: V1ActivityDetail, over detail: V1ActivityDetail, _ set: (ActivitySubjectiveStore) -> Void) {
        desk.recordings.show(answered)
        if answers == nil { kept = (detail.rpe, detail.feeling) }
        let answers = answers ?? ActivitySubjectiveStore(
            activityId: id, rpe: detail.rpe, feeling: detail.feeling, client: desk.activities, tokenProvider: desk.tokenProvider,
            onSaved: { [weak self] rpe, feeling in
                guard let self, let detail = recording?.detail else { return }
                kept = (rpe, feeling)
                onChanged()
                Task { await self.readBody(of: detail) }
            }
        )
        self.answers = answers
        set(answers)
        Task {
            await answers.flush()
            guard case .failed = answers.status else { return }
            // Forgotten, or the next answer would send this one along.
            self.answers = nil
            if let shown = recording?.detail { desk.recordings.show(shown.withSubjective(rpe: kept.rpe, feeling: kept.feeling)) }
            SharpitWriteFailures.shared.report(String(localized: "Ta réponse n’est pas passée. Réessaie dans un instant."))
        }
    }

    func mark(_ part: V1RoutinePart, as status: V1RoutineStatus?) {
        guard let asked, let routines else { return }
        var (warmup, cooldown) = (routines.warmup, routines.cooldown)
        switch part {
        case .warmup: warmup.status = status?.rawValue
        case .cooldown: cooldown.status = status?.rawValue
        }
        self.routines = V1SessionRoutines(warmup: warmup, cooldown: cooldown)
        desk.editor.markRoutine(part, of: asked, as: status)
    }

    func checkin(_ pain: PainReassessment, _ draft: ZoneCheckinDraft) async -> Bool {
        guard let zones, await zones.checkin(pain.zone, draft) else { return false }
        if let detail = recording?.detail { await readBody(of: detail) }
        return true
    }

    var zoneSession: V1ZoneSession? {
        recording.map { V1ZoneSession(id: $0.detail.id, kind: .activity, title: $0.detail.title ?? $0.detail.type.label, type: $0.detail.type.rawValue, date: $0.detail.date) }
    }

    /// Asks the coach to read the session: against its plan when it has one, else on its own.
    func askCoach() async {
        guard !isAsking, let detail = recording?.detail else { return }
        isAsking = true
        notice = nil
        defer { isAsking = false }
        do {
            if let planned = detail.plannedSession?.id {
                let before = detail.plannedSession?.analysis
                try await SharpitRetry.run { try await desk.sessions.reanalyze(sessionId: planned, token: try await desk.tokenProvider()) }
                for _ in 0..<4 {
                    try? await Task.sleep(for: .seconds(8))
                    await desk.activities.forgetActivity(id: id)
                    await SharpitReadShare.shared.forget()
                    await desk.recordings.read(id, isFresh: true)
                    if recording?.detail.plannedSession?.analysis != before { return }
                }
                notice = String(localized: "Le coach relit encore ta séance. Repasse dans quelques minutes.")
            } else {
                desk.recordings.show(try await desk.activities.generateNarrative(id: id, token: try await desk.tokenProvider()))
            }
        } catch is CancellationError {
        } catch SharpitAPIError.proRequired {
            needsPro = true
        } catch SharpitAPIError.rateLimited {
            notice = String(localized: "Une analyse vient d’être lancée. Réessaie dans quelques minutes.")
        } catch let SharpitAPIError.message(reason) {
            notice = reason
        } catch {
            notice = String(localized: "L’analyse n’a pas pu être relancée. Réessaie dans un instant.")
        }
    }

    // MARK: - Correcting

    var mutator: (any ActivityMutating)? { desk.activities as? any ActivityMutating }

    /// Shown on the tap, sent behind, read again either way.
    func detach() {
        guard let detail = recording?.detail, let planned = detail.plannedSession?.id else { return }
        asked = nil
        routines = nil
        write(showing: detail.withoutPlannedSession(), failure: String(localized: "L’activité n’a pas pu être déliée. Réessaie dans un instant.")) { [sessions = desk.sessions] token in
            try await sessions.link(sessionId: planned, activityId: nil, token: token)
        }
    }

    /// Only what the draft changes is sent.
    func correct(_ draft: ActivityDraft) {
        guard let detail = recording?.detail, let mutator else { return }
        let original = ActivityDraft(detail: detail)
        guard draft != original else { return }
        let fields = draft.changes(from: original)
        write(showing: detail.applying(draft), failure: String(localized: "La séance n’a pas pu être modifiée. Réessaie dans un instant.")) { [id] token in
            try await mutator.updateActivity(id: id, fields: fields, token: token)
        }
    }

    func link(goal: V1Goal?) {
        guard let detail = recording?.detail, let mutator else { return }
        self.goal = goal
        write(showing: detail.withGoal(goal.map(V1ActivityGoal.init(goal:))), failure: String(localized: "La séance n’a pas pu être liée à l’objectif. Réessaie dans un instant.")) { [id] token in
            try await mutator.updateActivity(id: id, fields: ["goalId": goal.map { .string($0.id) } ?? .null], token: token)
        }
    }

    /// The race this session was run for, still open.
    var openGoal: V1ActivityGoal? { recording?.detail.goal.flatMap { $0.achieved == false ? $0 : nil } }

    func reachGoal() {
        guard let detail = recording?.detail, var goal = openGoal else { return }
        goal.achieved = true
        write(showing: detail.withGoal(goal), failure: String(localized: "L’objectif n’a pas pu être validé. Réessaie dans un instant.")) { [goals, id = goal.id] token in
            _ = try await goals.toggleAchieved(id: id, achieved: true, token: token)
        }
    }

    func readGoals() async throws -> [V1Goal] { try await goals.goals(token: try await desk.tokenProvider()) }

    /// The page leaves only once the server has let the session go.
    func delete() async -> Bool {
        guard let mutator else { return false }
        do {
            try await SharpitRetry.run { try await mutator.deleteActivity(id: id, token: try await desk.tokenProvider()) }
            await desk.activities.forgetActivity(id: id)
            await desk.activities.invalidateActivities()
            onChanged()
            return true
        } catch {
            SharpitWriteFailures.shared.report(String(localized: "La séance n’a pas pu être supprimée. Réessaie dans un instant."))
            return false
        }
    }

    func readAgain() async {
        await desk.activities.forgetActivity(id: id)
        await desk.activities.invalidateActivities()
        await desk.recordings.read(id, isFresh: true)
        if let detail = recording?.detail { await readGoal(of: detail) }
        onChanged()
    }

    /// Shown at once, sent behind, put back if the server refuses.
    private func write(showing changed: V1ActivityDetail, failure: String, _ operation: @escaping @Sendable (String) async throws -> Void) {
        let before = recording?.detail
        desk.recordings.show(changed)
        Task {
            do {
                try await SharpitRetry.run { try await operation(try await desk.tokenProvider()) }
            } catch {
                if let before { desk.recordings.show(before) }
                SharpitWriteFailures.shared.report(failure)
            }
            await readAgain()
        }
    }
}

extension V1ActivityDetail {
    /// What a session was for: the race it was, else the goal its plan was written for.
    var aim: (id: String, title: String)? { goal.map { ($0.id, $0.title) } ?? plannedSession?.goal.map { ($0.id, $0.title) } }
}
