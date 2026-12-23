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
    private(set) var last: V1ActivityListItem?
    private(set) var records: [ActivityRecordWin] = []
    /// Pains owed a word after a session of the last week.
    private(set) var pains: [PainReassessment] = []
    private(set) var zones: SensitiveZonesStore?
    /// What the coach would change after the answers given here.
    private(set) var adaptFocus: String?
    private(set) var isAsking = false
    private(set) var notice: String?
    var needsPro = false

    /// Told that the week, the day or the list read something that has changed.
    @ObservationIgnored var onChanged: () -> Void = {}

    private let postSession: any PostSessionCheckInServing
    private let goals: any GoalServing
    private var answers: ActivitySubjectiveStore?

    init(
        id: String, desk: SteelSessionDesk, postSession: any PostSessionCheckInServing = PostSessionCheckInClient(),
        goals: any GoalServing = GoalClient()
    ) {
        self.id = id
        self.desk = desk
        self.postSession = postSession
        self.goals = goals
    }

    var recording: SteelRecording? { desk.recordings.known[id] }
    var failure: String? { desk.recordings.failures[id] }
    var lastRecording: SteelRecording? { last.flatMap { desk.recordings.known[$0.id] } }

    func load() async {
        records = ActivityWinsReadout.records(of: id, in: RecordsClient().storedRecords())
        await desk.recordings.read(id, isFresh: true)
        guard let detail = recording?.detail else { return }
        async let plan: Void = readPlan(of: detail)
        async let before: Void = readLast(of: detail)
        async let body: Void = readBody(of: detail)
        _ = await (plan, before, body)
        await waitForReading()
    }

    /// The plan is read around the day: a session may sit a day apart from the activity.
    private func readPlan(of detail: V1ActivityDetail) async {
        guard let id = detail.plannedSession?.id, let token = try? await desk.tokenProvider() else { return }
        let day = Calendar.current.startOfDay(for: detail.date)
        guard let from = Calendar.current.date(byAdding: .day, value: -7, to: day), let to = Calendar.current.date(byAdding: .day, value: 7, to: day),
              let sessions = try? await desk.sessions.plannedSessions(from: from, to: to, token: token) else { return }
        asked = sessions.first { $0.id == id }
    }

    private func readLast(of detail: V1ActivityDetail) async {
        let name = SteelSessionReading.titled(detail.plannedSession?.title ?? detail.title, sport: detail.type).name
        last = await desk.last(like: name, sport: detail.type, before: detail.date)
        if let last { await desk.recordings.read(last.id) }
    }

    private func readBody(of detail: V1ActivityDetail) async {
        guard Date.now.timeIntervalSince(detail.date) <= PainReassessment.freshness else { return }
        let zones = zones ?? SensitiveZonesStore(tokenProvider: desk.tokenProvider)
        self.zones = zones
        await zones.load()
        pains = PainReassessment.due(after: detail.date, zones: zones.zones?.zones ?? [])
        guard let token = try? await desk.tokenProvider() else { return }
        adaptFocus = (try? await postSession.postSessionStatus(activityId: id, token: token))?.adaptFocus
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
        desk.recordings.show(detail.withSubjective(rpe: Double(effort.rawValue), feeling: detail.feeling))
        let answers = answers ?? ActivitySubjectiveStore(
            activityId: id, rpe: detail.rpe, feeling: detail.feeling, client: desk.activities, tokenProvider: desk.tokenProvider,
            onSaved: { [weak self] _, _ in
                guard let self, let detail = recording?.detail else { return }
                onChanged()
                Task { await self.readBody(of: detail) }
            }
        )
        self.answers = answers
        answers.setRPE(effort.rawValue)
        Task {
            await answers.flush()
            if case .failed = answers.status { SharpitWriteFailures.shared.report(String(localized: "Ta réponse n’est pas passée. Réessaie dans un instant.")) }
        }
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
        desk.recordings.show(detail.withoutPlannedSession())
        asked = nil
        write(failure: String(localized: "L’activité n’a pas pu être déliée. Réessaie dans un instant.")) { [sessions = desk.sessions] token in
            try await sessions.link(sessionId: planned, activityId: nil, token: token)
        }
    }

    func change(sport: V1ActivityType) {
        guard let detail = recording?.detail, let mutator, sport != detail.type else { return }
        var draft = ActivityDraft(detail: detail)
        let original = draft
        draft.sport = sport
        desk.recordings.show(detail.applying(draft))
        let fields = draft.changes(from: original)
        write(failure: String(localized: "La séance n’a pas pu être modifiée. Réessaie dans un instant.")) { [id] token in
            try await mutator.updateActivity(id: id, fields: fields, token: token)
        }
    }

    func link(goal: V1Goal?) {
        guard let detail = recording?.detail, let mutator else { return }
        desk.recordings.show(detail.withGoal(goal.map(V1ActivityGoal.init(goal:))))
        write(failure: String(localized: "La séance n’a pas pu être liée à l’objectif. Réessaie dans un instant.")) { [id] token in
            try await mutator.updateActivity(id: id, fields: ["goalId": goal.map { .string($0.id) } ?? .null], token: token)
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
        onChanged()
    }

    private func write(failure: String, _ operation: @escaping @Sendable (String) async throws -> Void) {
        Task {
            do {
                try await SharpitRetry.run { try await operation(try await desk.tokenProvider()) }
            } catch {
                SharpitWriteFailures.shared.report(failure)
            }
            await readAgain()
        }
    }
}
