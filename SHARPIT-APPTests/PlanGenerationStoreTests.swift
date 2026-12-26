import Foundation
import Testing
@testable import Sharpit

@MainActor
private final class StreamingPlanClient: CoachPlanServing, PlanJobServing {
    private(set) var inserted: [(sessions: [V1GeneratedSession], goalId: String?)] = []
    var fails = false
    var insertFails = false
    /// The server's `pro_required` (SHARPIT ADR-097), on the job or on « Ajouter ».
    var proOnly = false
    var insertProOnly = false
    var gate: V1PlanGate?

    static let week = [
        V1GeneratedSession(date: "2026-09-29", type: .run, intensity: "ENDURANCE", title: "Footing", description: "", durationMin: 45, load: 40),
        V1GeneratedSession(date: "2026-10-01", type: .bike, intensity: "TEMPO", title: "Tempo vélo", description: "", durationMin: 60, load: 55),
    ]

    func generateWeek(
        days _: Int,
        goalId _: String?,
        focus _: String?,
        startDate _: Date?,
        token _: String,
        onDraft: @escaping @Sendable ([V1GeneratedSession]) -> Void
    ) async throws -> V1GeneratedPlan {
        onDraft(Array(Self.week.prefix(1)))
        if fails { throw SharpitAPIError.server }
        return V1GeneratedPlan(summary: "Semaine", sessions: Self.week, gate: gate)
    }


    private(set) var started = 0
    var latest: V1PlanJob?

    nonisolated func startWeekJob(days _: Int, goalId _: String?, focus _: String?, startDate _: Date?, token _: String) async throws -> V1PlanJob {
        if await MainActor.run(body: { proOnly }) { throw SharpitAPIError.proRequired }
        await MainActor.run { started += 1 }
        return V1PlanJob(id: "job-\(await MainActor.run { started })", status: "running")
    }

    nonisolated func planJob(id: String, token _: String) async throws -> V1PlanJob? {
        await MainActor.run {
            if fails { return V1PlanJob(id: id, status: "failed", error: "Le coach a renvoyé une proposition incomplète.") }
            return V1PlanJob(id: id, status: "ready", plan: V1GeneratedPlan(summary: "Semaine", sessions: Self.week, gate: gate))
        }
    }

    nonisolated func latestPlanJob(token _: String) async throws -> V1PlanJob? {
        await MainActor.run { latest }
    }

    func insertWeek(_ sessions: [V1GeneratedSession], goalId: String?, token _: String) async throws {
        if insertProOnly { throw SharpitAPIError.proRequired }
        if insertFails { throw SharpitAPIError.server }
        inserted.append((sessions, goalId))
    }
}

private struct NoGoals: GoalServing {
    func goals(token _: String) async throws -> [V1Goal] { [] }
    func createGoal(_ input: CreateGoalInput, token _: String) async throws -> V1Goal { V1Goal(title: input.title, kind: input.kind) }
    func toggleAchieved(id _: String, achieved _: Bool, token _: String) async throws -> V1Goal { throw SharpitAPIError.server }
    func deleteGoal(id _: String, token _: String) async throws {}
}

private func freshDefaults() -> UserDefaults {
    UserDefaults(suiteName: "PlanGeneration-\(UUID().uuidString)")!
}

@MainActor
private func settled(_ store: PlanGenerationStore) async {
    for _ in 0..<500 where store.isGenerating {
        try? await Task.sleep(for: .milliseconds(2))
    }
}

@MainActor
@Test func aGeneratedWeekComesBackReadyWithEverySessionKept() async {
    let client = StreamingPlanClient()
    let store = PlanGenerationStore(plan: client, goalClient: NoGoals(), defaults: freshDefaults(), pollInterval: .milliseconds(1), tokenProvider: { "t" })

    store.start()
    #expect(store.isGenerating)
    await settled(store)

    guard case .ready(let plan, let selected) = store.phase else {
        Issue.record("The week should be ready")
        return
    }
    #expect(plan.sessions.count == 2)
    #expect(selected == [0, 1])
}

@MainActor
@Test func onlyTheKeptSessionsAreAddedToThePlan() async {
    let client = StreamingPlanClient()
    let store = PlanGenerationStore(plan: client, goalClient: NoGoals(), defaults: freshDefaults(), pollInterval: .milliseconds(1), tokenProvider: { "t" })
    store.goalId = "goal-1"
    store.start()
    await settled(store)

    store.toggle(0)
    let added = await store.insert()

    #expect(added == 1)
    #expect(client.inserted.first?.sessions.map(\.title) == ["Tempo vélo"])
    #expect(client.inserted.first?.goalId == "goal-1")
    #expect(!store.isReady)
}

@MainActor
@Test func aFailedInsertKeepsTheWeekOnScreen() async {
    let client = StreamingPlanClient()
    client.insertFails = true
    let store = PlanGenerationStore(plan: client, goalClient: NoGoals(), defaults: freshDefaults(), pollInterval: .milliseconds(1), tokenProvider: { "t" })
    store.start()
    await settled(store)

    #expect(await store.insert() == nil)
    #expect(store.isReady)
    #expect(store.insertError != nil)
}

@MainActor
@Test func aFailedGenerationSaysWhyAndCanStartAgain() async {
    let client = StreamingPlanClient()
    client.fails = true
    let store = PlanGenerationStore(plan: client, goalClient: NoGoals(), defaults: freshDefaults(), pollInterval: .milliseconds(1), tokenProvider: { "t" })
    store.start()
    await settled(store)

    guard case .failed = store.phase else {
        Issue.record("The generation should have failed")
        return
    }
    client.fails = false
    store.start()
    await settled(store)
    #expect(store.isReady)
}

/// A session the server's safety check rejected would be refused (422) and fail the whole
/// week: it is never kept, and cannot be ticked back.
@MainActor
@Test func aSessionTheGateRejectedIsNeverKept() async {
    let client = StreamingPlanClient()
    client.gate = V1PlanGate(sessions: [
        V1GateVerdict(status: "ACCEPTED"),
        V1GateVerdict(status: "REJECTED", findings: [.init(severity: "REJECTED", rationale: "Zone sensible : genou.")]),
    ])
    let store = PlanGenerationStore(plan: client, goalClient: NoGoals(), defaults: freshDefaults(), pollInterval: .milliseconds(1), tokenProvider: { "t" })
    store.start()
    await settled(store)

    store.toggle(1)
    guard case .ready(let plan, let selected) = store.phase else {
        Issue.record("The week should be ready")
        return
    }
    #expect(selected == [0])
    #expect(plan.verdict(at: 1)?.reason == "Zone sensible : genou.")

    _ = await store.insert()
    #expect(client.inserted.first?.sessions.map(\.title) == ["Footing"])
}

@Test func theGateVerdictDecodesFromThePlan() throws {
    let json = Data(#"""
    { "summary": "S", "sessions": [], "gate": { "sessions": [
        { "status": "WARNING", "findings": [ { "ruleCode": "load", "severity": "WARNING", "rationale": "Charge élevée.", "evidenceRefs": [] } ],
          "requiredAssumptions": [], "saferAlternative": null, "proposal": {} } ], "planLevelFindings": [] } }
    """#.utf8)

    let plan = try JSONDecoder().decode(V1GeneratedPlan.self, from: json)

    #expect(plan.gate?.sessions.first?.status == "WARNING")
    #expect(plan.gate?.sessions.first?.reason == "Charge élevée.")
}

/// A week finished while the app was closed is shown on the return, once.
@MainActor
@Test func aWeekFinishedWhileAwayIsPickedUpOnce() async {
    let client = StreamingPlanClient()
    client.latest = V1PlanJob(id: "job-away", status: "ready", plan: V1GeneratedPlan(summary: "S", sessions: StreamingPlanClient.week))
    let defaults = freshDefaults()
    let store = PlanGenerationStore(plan: client, goalClient: NoGoals(), defaults: defaults, pollInterval: .milliseconds(1), tokenProvider: { "t" })

    await store.resume()
    #expect(store.isReady)

    _ = await store.insert()
    let again = PlanGenerationStore(plan: client, goalClient: NoGoals(), defaults: defaults, pollInterval: .milliseconds(1), tokenProvider: { "t" })
    await again.resume()
    #expect(!again.isReady)
}

/// A proposal opens on the steps the server resolved, and says why the coach wrote it.
@Test func aProposedSessionOpensOnItsBreakdownAndItsReason() throws {
    let json = Data(#"""
    { "dayOffset": 1, "date": "2026-09-29", "type": "RUN", "intensity": "THRESHOLD", "title": "Seuil",
      "description": "3 × 8 min au seuil", "durationMin": 55, "load": 62, "rationale": "Progression vers le M.",
      "breakdown": { "steps": [ { "key": "0-0", "label": "Échauffement", "detail": "15 min", "target": null, "repeat": 1, "notes": null } ],
                     "derived": false, "warnings": [] } }
    """#.utf8)

    let session = try JSONDecoder().decode(V1GeneratedSession.self, from: json)
    let preview = PlannedSessionPreview(generated: session)

    #expect(session.breakdown?.steps.map(\.label) == ["Échauffement"])
    #expect(preview.sessionId == nil)
    #expect(preview.steps.count == 1)
    #expect(preview.rationale == "Progression vers le M.")
    // The steps are the instruction: no prose « Consigne » beside them.
    #expect(preview.notes == nil)
    #expect(preview.metrics.map(\.value) == ["55 min", "Seuil", "62"])
}

@Test func aProposalWithoutBreakdownStillDecodes() throws {
    let json = Data(#"{ "date": "2026-09-29", "type": "SWIM", "title": "Nage facile", "breakdown": "oops" }"#.utf8)
    let session = try JSONDecoder().decode(V1GeneratedSession.self, from: json)
    #expect(session.breakdown == nil)
    #expect(PlannedSessionPreview(generated: session).steps.isEmpty)
}

/// The wait shows where the server is and what it read, never a script on a timer.
@Test func aRunningJobSaysItsStageAndWhatWasRead() throws {
    let json = Data(#"""
    { "id": "j", "status": "running", "stage": "writing", "startDate": "2026-12-21", "days": 7,
      "updatedAt": "2026-12-16T16:00:00.000Z",
      "facts": [ { "kind": "recovery", "value": 71 }, { "kind": "from_the_future", "value": 1 }, { "kind": "zone", "label": "Genou gauche" } ],
      "drafts": [ { "dayOffset": 1, "date": "2026-12-22", "type": "RUN", "title": "Seuil 3 × 8 min" }, { "dayOffset": 3, "date": "2026-12-24", "type": "BIKE" } ] }
    """#.utf8)
    let job = try JSONDecoder().decode(V1PlanJob.self, from: json)

    #expect(job.stage == .writing)
    #expect(job.facts.map(GeneratedWeekReadout.fact) == ["Récupération du jour : 71", "À ménager : Genou gauche"])
    // The session still being written has no title yet: it waits for it.
    #expect(job.drafts.map(\.title) == ["Seuil 3 × 8 min"])
    #expect(job.updatedAt != nil)
}

@Test func theWeekFillsDayByDay() {
    let days = ["2026-12-21", "2026-12-22", "2026-12-23", "2026-12-24"]
    let run = V1GeneratedSession(date: "2026-12-22", type: .run, intensity: "TEMPO", title: "Tempo", description: "", durationMin: 45, load: 50)

    let writing = GeneratedWeekReadout.rows(days: days, sessions: [run], isWriting: true)
    // Monday is free, Tuesday written, Wednesday the one under way, Thursday still to come.
    #expect(writing.map(\.sessionIndex) == [nil, 0, nil, nil])
    #expect(writing.map(\.isAwaited) == [false, false, true, true])
    #expect(writing.map(\.isNext) == [false, false, true, false])

    let done = GeneratedWeekReadout.rows(days: days, sessions: [run], isWriting: false)
    #expect(done.allSatisfy { !$0.isAwaited && !$0.isNext })
}

@Test func twoSessionsOnADayShareIt() {
    let session = { (title: String) in
        V1GeneratedSession(date: "2026-12-21", type: .swim, intensity: "ENDURANCE", title: title, description: "", durationMin: 30, load: 20)
    }
    let rows = GeneratedWeekReadout.rows(days: ["2026-12-21"], sessions: [session("A"), session("B")], isWriting: false)
    #expect(rows.map(\.rank) == [0, 1])
}

/// The server's function died: the app says so instead of waiting for ever.
@MainActor
@Test func aJobGoneSilentIsAFailureNotAnEndlessWait() async {
    let client = StreamingPlanClient()
    client.latest = V1PlanJob(id: "dead", status: "running", updatedAt: .now.addingTimeInterval(-600))
    let store = PlanGenerationStore(plan: client, goalClient: NoGoals(), defaults: freshDefaults(), pollInterval: .milliseconds(1), tokenProvider: { "t" })
    await store.resume()
    guard case .failed = store.phase else {
        Issue.record("A silent job should read as failed")
        return
    }
}

@Test func anAskIsAddedToTheAthletesWordsAndTakenBack() {
    let added = PlanGeneratorReadout.toggling("Plus léger", in: "Deux sorties vélo")
    #expect(added == "Deux sorties vélo, Plus léger")
    #expect(PlanGeneratorReadout.holds("plus léger", in: added))
    #expect(PlanGeneratorReadout.toggling("Plus léger", in: added) == "Deux sorties vélo")
}

@MainActor
@Test func aFreeAthleteAskingForAWeekIsOfferedPro() async {
    let client = StreamingPlanClient()
    client.proOnly = true
    let store = PlanGenerationStore(plan: client, goalClient: NoGoals(), defaults: freshDefaults(), pollInterval: .milliseconds(1), tokenProvider: { "t" })

    store.start()
    await settled(store)

    #expect(store.needsPro)
    #expect(store.isGenerating == false)
    #expect(client.started == 0)
}

@MainActor
@Test func aWeekRefusedForProIsOfferedProAndStaysOnScreen() async {
    let client = StreamingPlanClient()
    client.insertProOnly = true
    let store = PlanGenerationStore(plan: client, goalClient: NoGoals(), defaults: freshDefaults(), pollInterval: .milliseconds(1), tokenProvider: { "t" })
    store.start()
    await settled(store)

    #expect(await store.insert() == nil)
    #expect(store.needsPro)
    #expect(store.insertError == nil)
    #expect(store.isReady)
}

@MainActor
@Test func aWeekBeingWrittenIsReadQuicklyAtFirstThenAtTheUsualPace() {
    let steady = Duration.milliseconds(800)
    #expect(PlanGenerationStore.pause(afterRead: 1, steady: steady) == .milliseconds(250))
    #expect(PlanGenerationStore.pause(afterRead: PlanGenerationStore.quickReads, steady: steady) == .milliseconds(250))
    #expect(PlanGenerationStore.pause(afterRead: PlanGenerationStore.quickReads + 1, steady: steady) == steady)
    #expect(PlanGenerationStore.pause(afterRead: 1, steady: .milliseconds(1)) == .milliseconds(1))
}

private struct TwoRaces: GoalServing {
    func goals(token _: String) async throws -> [V1Goal] {
        [
            V1Goal(id: "step", title: "10 km", kind: .race, targetDate: .now.addingTimeInterval(20 * 86_400), priority: .b),
            V1Goal(id: "main", title: "Bayman", kind: .race, targetDate: .now.addingTimeInterval(200 * 86_400), priority: .a),
        ]
    }
    func createGoal(_ input: CreateGoalInput, token _: String) async throws -> V1Goal { V1Goal(title: input.title, kind: input.kind) }
    func toggleAchieved(id _: String, achieved _: Bool, token _: String) async throws -> V1Goal { throw SharpitAPIError.server }
    func deleteGoal(id _: String, token _: String) async throws {}
}

/// The season's own race is chosen without a touch; « Forme générale », once picked, is not taken back.
@MainActor
@Test func theMainGoalIsAlreadyChosenAndAPickStands() async {
    let store = PlanGenerationStore(plan: StreamingPlanClient(), goalClient: TwoRaces(), defaults: freshDefaults(), tokenProvider: { "t" })
    await store.loadGoals()
    #expect(store.goalId == "main")
    store.goalId = nil
    await store.loadGoals()
    #expect(store.goalId == nil)
    store.goalId = "a goal deleted since"
    await store.loadGoals()
    #expect(store.goalId == "main")
}
