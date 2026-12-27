import Foundation
import Testing
@testable import Sharpit

// MARK: - Draft

private let calendar = Calendar.current

private func day(_ id: String) -> Date { TrainingDayId.date(id)! }

private func coachRun() -> V1PlannedSessionItem {
    V1PlannedSessionItem(
        id: "s1",
        date: day("2026-10-07"),
        startTime: "18:00",
        title: "Seuil",
        type: "RUN",
        durationMin: 50,
        intensity: "THRESHOLD",
        endurancePrescription: .object(["version": .number(1)]),
        isKey: true
    )
}

@Test func anUnchangedDraftWritesNothing() {
    let draft = PlannedSessionDraft(session: coachRun())
    #expect(draft.changes(from: draft).isEmpty)
}

@Test func anEditWritesOnlyWhatChanged() {
    let original = PlannedSessionDraft(session: coachRun())
    var draft = original
    draft.durationMin = 40
    draft.startTime = nil

    let fields = draft.changes(from: original)
    #expect(fields["durationMin"] == .number(40))
    #expect(fields["startTime"] == .null)
    #expect(fields["title"] == nil)
    #expect(fields["type"] == nil)
    #expect(fields["date"] == nil)
}

@Test func aCoachSessionWithoutProseCanStillBeEdited() {
    let original = PlannedSessionDraft(session: coachRun())
    var draft = original
    draft.durationMin = 30
    #expect(draft.missingRequirement(editing: original) == nil)
}

@Test func aSportChangeCarriesTheDetailsAndDropsTheSteps() {
    let original = PlannedSessionDraft(session: coachRun())
    var draft = original
    draft.sport = .bike
    #expect(draft.missingRequirement(editing: original) == "Ajoute une étape ou décris la séance.")

    draft.description = "1 h en zone 2"
    #expect(draft.missingRequirement(editing: original) == nil)
    let fields = draft.changes(from: original)
    #expect(fields["type"] == .string("BIKE"))
    #expect(fields["description"] == .string("1 h en zone 2"))
    #expect(fields["endurancePrescription"] == .null)
}

@Test func aNewSessionNeedsItsDerouleOrItsExercises() {
    var draft = PlannedSessionDraft.new(on: day("2026-10-08"))
    #expect(draft.missingRequirement() == "Ajoute une étape ou décris la séance.")

    draft.sport = .strength
    draft.exercises = [StrengthExerciseDraft()]
    #expect(draft.missingRequirement() == "Ajoute au moins un exercice.")

    draft.exercises[0].name = "Squat"
    #expect(draft.missingRequirement() == nil)
}

@Test func aCreationSendsEveryFieldOnItsLocalDay() throws {
    var draft = PlannedSessionDraft.new(on: day("2026-10-08"))
    draft.description = "40 min faciles"
    draft.title = "  "

    let fields = draft.creation()
    #expect(fields["type"] == .string("RUN"))
    #expect(fields["title"] == .null)
    #expect(fields["intensity"] == .string("ENDURANCE"))
    #expect(fields["durationMin"] == .number(Double(PlannedSessionDraft.defaultDurationMin)))
    let sent = try Date.fromPlannedAPI(try #require(fields["date"]?.string))
    #expect(TrainingDayId.today(now: sent) == "2026-10-08")
}

@Test func aNewSessionWithStepsWritesThemAndTheirWordsAsItsDeroule() throws {
    var draft = PlannedSessionDraft.new(on: day("2026-10-08"))
    draft.steps?.append(EnduranceStepDraft(kind: .warmup, length: .time(seconds: 900)))
    draft.steps?.append(EnduranceStepDraft(kind: .interval, length: .distance(meters: 400)))
    #expect(draft.missingRequirement() == nil)

    let fields = draft.creation()
    #expect(fields["description"] == .string("15 min échauffement, 400 m effort"))
    #expect(fields["endurancePrescription"]?["blocks"]?.array?.count == 2)
    #expect(fields["endurancePrescription"]?["sport"] == .string("RUN"))
}

@Test func editedStepsAreWrittenWholeAndOnlyWhenTheyChanged() throws {
    let prescription: JSONValue = .object([
        "version": .number(1),
        "sport": .string("RUN"),
        "blocks": .array([
            .object(["kind": .string("repeat"), "iterations": .number(5), "steps": .array([
                .object([
                    "kind": .string("interval"),
                    "duration": .object(["type": .string("time"), "seconds": .number(180)]),
                    "target": .object(["metric": .string("pace"), "pctMin": .number(98)]),
                ]),
            ])]),
        ]),
    ])
    let session = V1PlannedSessionItem(
        id: "s2", date: day("2026-10-07"), startTime: nil, title: "Seuil", type: "RUN",
        durationMin: 50, intensity: "THRESHOLD", endurancePrescription: prescription
    )
    let original = PlannedSessionDraft(session: session)
    #expect(original.changes(from: original)["endurancePrescription"] == nil)

    var draft = original
    let block = try #require(draft.steps?.blocks.first)
    draft.steps?.setIterations(6, ofBlock: block.id)
    let written = draft.changes(from: original)["endurancePrescription"]
    #expect(written?["blocks"]?.array?.first?["iterations"]?.number == 6)
    #expect(written?["blocks"]?.array?.first?["steps"]?.array?.first?["target"]?["pctMin"]?.number == 98)

    let shown = session.applying(draft)
    #expect(PlannedStepSet.sets(from: shown.breakdown?.steps ?? []).first?.repeatCount == 6)
}

@Test func theKeyMarkIsWrittenWhenTheAthleteChangesIt() {
    let original = PlannedSessionDraft(session: coachRun())
    #expect(original.isKey)
    var draft = original
    draft.isKey = false
    #expect(draft.changes(from: original)["isKey"] == .bool(false))
}

@Test func aNewSportTakesItsOwnEmptySteps() {
    var draft = PlannedSessionDraft.new(on: day("2026-10-08"))
    draft.steps?.append(EnduranceStepDraft(kind: .interval, length: .time(seconds: 300)))
    draft.changeSport(to: .bike, from: nil)
    #expect(draft.steps?.sport == "BIKE")
    #expect(draft.steps?.isEmpty == true)
    draft.changeSport(to: .strength, from: nil)
    #expect(draft.steps == nil)
}

@Test func aMoveWritesTheDayAlone() {
    let original = PlannedSessionDraft(session: coachRun())
    var draft = original
    draft.day = day("2026-10-09")
    let fields = draft.changes(from: original)
    #expect(fields.values.keys.sorted() == ["date"])
}

@Test func theClockReadsAndWritesTheServersHour() {
    let date = PlannedSessionClock.date(from: "07:05", on: day("2026-10-08"))
    #expect(date.map(PlannedSessionClock.string) == "07:05")
    #expect(PlannedSessionClock.date(from: "25:00", on: day("2026-10-08")) == nil)
}

// MARK: - Strength exercises

@Test func strengthExercisesKeepWhatTheFormDoesNotShow() {
    let stored: JSONValue = .object([
        "version": .number(1),
        "sets": .array([
            .object(["exercise": .string("Fente"), "sets": .number(3), "reps": .number(10), "order": .number(1)]),
            .object([
                "exercise": .string("Squat"), "sets": .number(4), "reps": .number(8), "weightKg": .number(60),
                "order": .number(0), "restSec": .number(90), "garmin": .object(["category": .string("SQUAT")]),
            ]),
        ]),
    ])

    let exercises = StrengthExerciseDraft.exercises(in: stored)
    #expect(exercises.map(\.name) == ["Squat", "Fente"])
    #expect(exercises[0].weightKg == 60)

    let written = StrengthExerciseDraft.prescription(exercises)
    let squat = written["sets"]?.array?.first
    #expect(squat?["restSec"] == .number(90))
    #expect(squat?["garmin"] != nil)
    #expect(squat?["order"] == .number(0))
}

@Test func renamingAnExerciseDropsTheWatchsName() {
    let stored: JSONValue = .object([
        "sets": .array([
            .object([
                "exercise": .string("Squat"), "sets": .number(4), "reps": .number(8),
                "garmin": .object(["category": .string("SQUAT")]), "exerciseCatalogId": .string("cat-1"),
                "restSec": .number(90),
            ]),
        ]),
    ])
    var exercises = StrengthExerciseDraft.exercises(in: stored)
    exercises[0].name = "Squat bulgare"

    let set = StrengthExerciseDraft.prescription(exercises)["sets"]?.array?.first
    #expect(set?["garmin"] == nil)
    #expect(set?["exerciseCatalogId"] == nil)
    #expect(set?["restSec"] == .number(90))
}

@Test func unnamedExercisesAreLeftOut() {
    let written = StrengthExerciseDraft.prescription([StrengthExerciseDraft(), StrengthExerciseDraft(name: "Gainage")])
    #expect(written["sets"]?.array?.count == 1)
    #expect(written["version"] == .number(1))
}

// MARK: - Server refusals

@Test func aRefusalNamesTheFieldsOwnMessage() {
    let body = #"{"error":"Données invalides","details":{"formErrors":[],"fieldErrors":{"description":["Le déroulé de la séance est requis"]}}}"#
    #expect(PlannedSessionClient.refusal(in: Data(body.utf8)) == "Le déroulé de la séance est requis")
    #expect(PlannedSessionClient.refusal(in: Data(#"{"error":"Séance introuvable"}"#.utf8)) == "Séance introuvable")
    #expect(PlannedSessionClient.refusal(in: Data("oops".utf8)) == nil)
}

// MARK: - Moving

@Test func aSessionMovesToTheComingWeekButNotToItsOwnDay() {
    let now = day("2026-10-05")
    let session = V1PlannedSessionItem(id: "s1", date: day("2026-10-07"))
    let days = PlanMoveDays.days(for: session, now: now)
    #expect(days.count == 6)
    #expect(!days.contains { calendar.isDate($0, inSameDayAs: session.date) })
    #expect(PlanMoveDays.label(now, now: now) == "Aujourd’hui")
}

// MARK: - Editor

/// Keeps what it was sent, or refuses as told.
private final class RecordingMutator: PlannedSessionMutating, @unchecked Sendable {
    private let lock = NSLock()
    private var sent: [(method: String, id: String?, fields: PlannedSessionFields?)] = []
    let refusal: SharpitAPIError?

    init(refusal: SharpitAPIError? = nil) { self.refusal = refusal }

    var calls: [(method: String, id: String?, fields: PlannedSessionFields?)] {
        lock.withLock { sent }
    }

    func createSession(_ fields: PlannedSessionFields, token _: String) async throws -> V1PlannedSessionItem {
        if let refusal { throw refusal }
        lock.withLock { sent.append(("POST", nil, fields)) }
        return V1PlannedSessionItem(id: "new", date: day("2026-10-08"), type: "RUN")
    }

    func updateSession(id: String, fields: PlannedSessionFields, token _: String) async throws -> V1PlannedSessionItem {
        if let refusal { throw refusal }
        lock.withLock { sent.append(("PATCH", id, fields)) }
        return V1PlannedSessionItem(id: id, date: .now)
    }

    func deleteSession(id: String, token _: String) async throws {
        if let refusal { throw refusal }
        lock.withLock { sent.append(("DELETE", id, nil)) }
    }
}

private struct FixedPlan: PlannedSessionServing {
    let sessions: [V1PlannedSessionItem]
    func plannedSessions(from _: Date, to _: Date, token _: String) async throws -> [V1PlannedSessionItem] { sessions }
}

private struct NoActivities: ActivityServing {
    func activities(token _: String) async throws -> [V1ActivityListItem] { [] }
    func activity(id _: String, token _: String) async throws -> V1ActivityDetail { throw SharpitAPIError.server }
    func activityStream(id _: String, token _: String) async throws -> V1ActivityStreamPayload { throw SharpitAPIError.server }
    func generateNarrative(id _: String, token _: String) async throws -> V1ActivityDetail { throw SharpitAPIError.server }
    func updateSubjective(id _: String, rpe _: Double?, feeling _: String?, token _: String) async throws {}
}

@MainActor
private func loadedPlan(with sessions: [V1PlannedSessionItem]) async -> PlanStore {
    let plan = PlanStore(client: FixedPlan(sessions: sessions), activityClient: NoActivities(), tokenProvider: { "" })
    await plan.load()
    return plan
}

@MainActor
private func sessionIds(in plan: PlanStore) -> [String] {
    guard case .loaded(let entries) = plan.phase else { return [] }
    return entries.compactMap { entry in
        switch entry {
        case .planned(let session), .missed(let session): session.id
        default: nil
        }
    }
}

@MainActor
@Test func aDeletionLeavesThePlanOnTheTapAndGoesOutBehind() async throws {
    let today = calendar.startOfDay(for: .now)
    let plan = await loadedPlan(with: [V1PlannedSessionItem(id: "s1", date: today, type: "RUN")])
    let mutator = RecordingMutator()
    let editor = PlanEditor(mutator: mutator, tokenProvider: { "tok" }, plan: plan)
    var changed = false
    editor.onChanged = { changed = true }

    editor.delete(V1PlannedSessionItem(id: "s1", date: today, type: "RUN"))
    #expect(sessionIds(in: plan).isEmpty)

    for _ in 0..<50 where !changed { try await Task.sleep(for: .milliseconds(10)) }
    #expect(changed)
    #expect(mutator.calls.map(\.method) == ["DELETE"])
}

/// Read again after each deletion, a week emptied by hand asked for two hundred pages (2026-12-27).
@MainActor
@Test func sixDeletionsReadThePlanAgainOnce() async throws {
    let today = calendar.startOfDay(for: .now)
    let sessions = (1...6).map { V1PlannedSessionItem(id: "s\($0)", date: today, type: "RUN") }
    let plan = await loadedPlan(with: sessions)
    let mutator = RecordingMutator()
    let editor = PlanEditor(mutator: mutator, tokenProvider: { "tok" }, plan: plan, quiet: .milliseconds(300))
    var reads = 0
    editor.onChanged = { reads += 1 }

    for session in sessions {
        editor.delete(session)
        try await Task.sleep(for: .milliseconds(30))
    }
    #expect(sessionIds(in: plan).isEmpty)
    #expect(reads == 0)

    for _ in 0..<100 where reads == 0 { try await Task.sleep(for: .milliseconds(10)) }
    try await Task.sleep(for: .milliseconds(400))
    #expect(mutator.calls.count == 6)
    #expect(reads == 1)
}

@MainActor
@Test func leavingTheAppReadsAWaitingChangeAtOnce() async throws {
    let session = V1PlannedSessionItem(id: "s1", date: calendar.startOfDay(for: .now), type: "RUN")
    let mutator = RecordingMutator()
    let editor = PlanEditor(mutator: mutator, tokenProvider: { "tok" }, plan: await loadedPlan(with: [session]), quiet: .seconds(60))
    var reads = 0
    editor.onChanged = { reads += 1 }

    editor.delete(session)
    for _ in 0..<50 where mutator.calls.isEmpty { try await Task.sleep(for: .milliseconds(10)) }
    try await Task.sleep(for: .milliseconds(50))
    editor.flush()
    editor.flush()
    #expect(reads == 1)
}

@MainActor
@Test func anEditShowsAtOnceAndSendsOnlyTheChange() async throws {
    let today = calendar.startOfDay(for: .now)
    let session = V1PlannedSessionItem(id: "s1", date: today, title: "Footing", type: "RUN", durationMin: 45)
    let plan = await loadedPlan(with: [session])
    let mutator = RecordingMutator()
    let editor = PlanEditor(mutator: mutator, tokenProvider: { "tok" }, plan: plan)
    var changed = false
    editor.onChanged = { changed = true }

    let original = PlannedSessionDraft(session: session)
    var draft = original
    draft.durationMin = 30
    let shown = editor.save(draft, from: original, of: session)
    #expect(shown.durationMin == 30)
    #expect(shown.title == "Footing")

    for _ in 0..<50 where !changed { try await Task.sleep(for: .milliseconds(10)) }
    let call = try #require(mutator.calls.first)
    #expect(call.method == "PATCH")
    #expect(call.fields?.values.keys.sorted() == ["durationMin"])
}

@MainActor
@Test func aMovePutBackReachesTheServerAfterTheMove() async throws {
    let today = calendar.startOfDay(for: .now)
    let tomorrow = try #require(calendar.date(byAdding: .day, value: 1, to: today))
    let session = V1PlannedSessionItem(id: "s1", date: today, type: "RUN")
    let plan = await loadedPlan(with: [session])
    let mutator = RecordingMutator()
    let editor = PlanEditor(mutator: mutator, tokenProvider: { "tok" }, plan: plan)
    var reads = 0
    editor.onChanged = { reads += 1 }

    // Put back from where it now stands: from the session as it was, nothing would have changed.
    let moved = editor.move(session, to: tomorrow)
    let back = editor.move(moved, to: session.date)
    #expect(calendar.isDate(back.date, inSameDayAs: today))

    for _ in 0..<50 where reads == 0 { try await Task.sleep(for: .milliseconds(10)) }
    #expect(mutator.calls.compactMap { $0.fields?.values["date"]?.string }.count == 2)
    #expect(mutator.calls.last?.fields?.values["date"]?.string?.hasPrefix(APIDate.dayString(today)) == true)
    #expect(reads == 1, "the plan is read again once both are sent")
}

@MainActor
@Test func aCreationWaitsForTheServerThenShowsTheSession() async throws {
    let plan = await loadedPlan(with: [])
    let editor = PlanEditor(mutator: RecordingMutator(), tokenProvider: { "tok" }, plan: plan)
    var draft = PlannedSessionDraft.new(on: .now)
    draft.description = "40 min faciles"

    let created = try await editor.create(draft)
    #expect(created.id == "new")
}

@MainActor
@Test func aRefusedCreationSaysTheServersReason() async {
    let plan = await loadedPlan(with: [])
    let editor = PlanEditor(
        mutator: RecordingMutator(refusal: .message("Le déroulé de la séance est requis")),
        tokenProvider: { "tok" },
        plan: plan
    )
    await #expect(throws: SharpitAPIError.self) {
        try await editor.create(PlannedSessionDraft.new(on: .now))
    }
}
