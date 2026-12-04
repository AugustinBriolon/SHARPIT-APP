import Foundation
import Testing
@testable import Sharpit

// MARK: - Logging a session

@Test func aLoggedRunSendsSecondsAndMetres() {
    var draft = ActivityDraft(date: TrainingDayId.date("2026-10-04")!)
    draft.durationMin = 50
    draft.distanceText = "10,5"
    draft.avgHrText = "148"
    draft.rpe = 6
    draft.feeling = .good

    let fields = draft.creation()
    #expect(fields["type"] == .string("RUN"))
    #expect(fields["duration"] == .number(3000))
    #expect(fields["rpe"] == .number(6))
    #expect(fields["feeling"] == .string("Bien"))
    #expect(fields["runMetrics"]?["distanceM"] == .number(10_500))
    #expect(fields["runMetrics"]?["avgHr"] == .number(148))
    #expect(fields["runMetrics"]?["elevationM"] == nil)
    #expect(fields["strengthSets"] == nil)
}

@Test func aSwimCountsItsDistanceInMetres() {
    var draft = ActivityDraft(date: .now.addingTimeInterval(-600))
    draft.sport = .swim
    draft.distanceText = "1500"
    #expect(draft.creation()["swimMetrics"]?["distanceM"] == .number(1500))
}

@Test func aRunTellsItsPaceFromDistanceAndDuration() {
    var draft = ActivityDraft(date: TrainingDayId.date("2026-10-04")!)
    draft.durationMin = 50
    draft.distanceText = "10"

    #expect(draft.paceText == "5:00 /km")
    #expect(draft.creation()["runMetrics"]?["paceSecPerKm"] == .number(300))
}

@Test func aSwimTellsItsPacePer100Metres() {
    var draft = ActivityDraft(date: .now.addingTimeInterval(-600))
    draft.sport = .swim
    draft.durationMin = 30
    draft.distanceText = "1500"

    #expect(draft.paceText == "2:00 /100 m")
    #expect(draft.creation()["swimMetrics"]?["avgPaceSecPer100m"] == .number(120))
}

@Test func aRideTellsItsSpeedNotAPace() {
    var draft = ActivityDraft(date: .now.addingTimeInterval(-600))
    draft.sport = .bike
    draft.durationMin = 347
    draft.distanceText = "142,8"

    #expect(draft.paceText == nil)
    #expect(draft.speedText == "24,7 km/h")
    draft.sport = .run
    #expect(draft.speedText == nil)
}

@Test func noDistanceMeansNoPace() {
    var draft = ActivityDraft(date: .now.addingTimeInterval(-600))
    #expect(draft.paceText == nil)
    #expect(draft.creation()["runMetrics"] == nil)

    draft.sport = .bike
    draft.distanceText = "40"
    #expect(draft.paceText == nil)
}

@Test func aRideCarriesItsDistanceInMetres() {
    var draft = ActivityDraft(date: .now.addingTimeInterval(-600))
    draft.sport = .bike
    draft.distanceText = "42,5"

    #expect(draft.creation()["bikeMetrics"]?["distanceM"] == .number(42_500))
    #expect(draft.creation()["bikeMetrics"]?["paceSecPerKm"] == nil)
}

@Test func changingTheDurationOfARunSendsTheNewPace() {
    var original = ActivityDraft(date: TrainingDayId.date("2026-10-04")!)
    original.durationMin = 50
    original.distanceText = "10"
    var draft = original
    draft.durationMin = 60

    #expect(draft.changes(from: original)["runMetrics"]?["paceSecPerKm"] == .number(360))
}

@Test func aStrengthSessionNeedsAnExerciseAndSendsItsSets() {
    var draft = ActivityDraft(date: .now.addingTimeInterval(-600))
    draft.sport = .strength
    #expect(draft.missingRequirement == "Ajoute au moins un exercice.")

    draft.exercises = [StrengthExerciseDraft(name: "Squat", sets: 4, reps: 0, weightKg: 60), StrengthExerciseDraft()]
    #expect(draft.missingRequirement == nil)
    let sets = draft.creation()["strengthSets"]?.array
    #expect(sets?.count == 1)
    #expect(sets?.first?["reps"] == .number(1))
    #expect(sets?.first?["weightKg"] == .number(60))
}

@Test func aSessionInTheFutureIsRefused() {
    let draft = ActivityDraft(date: .now.addingTimeInterval(3600))
    #expect(draft.missingRequirement != nil)
}

// MARK: - Editing one

@Test func anEditSendsOnlyWhatMoved() {
    var original = ActivityDraft(date: TrainingDayId.date("2026-10-04")!)
    original.distanceText = "10"
    original.elevationText = "120"
    var draft = original
    draft.elevationText = ""
    draft.notes = "Vent de face"

    let fields = draft.changes(from: original)
    #expect(fields.keys.sorted() == ["notes", "runMetrics"])
    #expect(fields["runMetrics"] == .object(["elevationM": .null]))
}

@Test func aNewSportTakesItsMeasuresWhole() {
    var original = ActivityDraft(date: TrainingDayId.date("2026-10-04")!)
    original.distanceText = "10"
    var draft = original
    draft.sport = .hike
    let fields = draft.changes(from: original)
    #expect(fields["type"] == .string("HIKE"))
    #expect(fields["hikeMetrics"]?["distanceM"] == .number(10_000))
}

@Test func editedSetsGoWithTheType() {
    var original = ActivityDraft(date: TrainingDayId.date("2026-10-04")!)
    original.sport = .strength
    original.exercises = [StrengthExerciseDraft(name: "Squat", sets: 4, reps: 8)]
    var draft = original
    draft.exercises[0].reps = 10
    let fields = draft.changes(from: original)
    #expect(fields["type"] == .string("STRENGTH"))
    #expect(fields["strengthSets"]?.array?.first?["reps"] == .number(10))
}

// MARK: - Pain after a session

private func zone(_ id: String, category: String = "PAIN", status: String = "ACTIVE", severity: Int, readings: [String] = []) throws -> V1SensitiveZone {
    let timeline = readings.enumerated().map { index, date in
        #"{"id":"r\#(index)","date":"\#(date)","kind":"reading","label":"Point","severity":3}"#
    }.joined(separator: ",")
    let json = """
    {"id":"\(id)","title":"Genou \(id)","category":"\(category)","categoryLabel":"Douleur","bodyPart":"Genou",
     "side":"LEFT","sideLabel":"Gauche","status":"\(status)","statusLabel":"Active","severity":\(severity),
     "startDate":"2026-09-01T08:00:00.000Z","resolvedAt":null,"strategy":"protect","strategyLabel":"À protéger",
     "strategyDetail":"","timeline":[\(timeline)]}
    """
    return try JSONDecoder().decode(V1SensitiveZone.self, from: Data(json.utf8))
}

@Test func aRecentSessionAsksAboutOpenPainsWorstFirst() throws {
    let session = Date.fromAPIOrNil("2026-10-04T07:00:00.000Z")
    let now = Date.fromAPIOrNil("2026-10-04T12:00:00.000Z")
    let zones = try [
        zone("a", severity: 2),
        zone("b", severity: 7),
        zone("c", severity: 5, readings: ["2026-10-04T09:00:00.000Z"]),
        zone("d", status: "RESOLVED", severity: 4),
        zone("e", category: "MOBILITY", severity: 6),
    ]
    let due = PainReassessment.due(after: session, zones: zones, now: now)
    #expect(due.map(\.id) == ["b", "a"])
    #expect(due.first?.question == "Comment va « Genou b » après cette séance ?")
}

@Test func anOldSessionAsksNothing() throws {
    let session = Date.fromAPIOrNil("2026-09-20T07:00:00.000Z")
    let now = Date.fromAPIOrNil("2026-10-04T12:00:00.000Z")
    #expect(PainReassessment.due(after: session, zones: [try zone("a", severity: 5)], now: now).isEmpty)
}

private extension Date {
    static func fromAPIOrNil(_ text: String) -> Date {
        (try? Date.fromAPI(text)) ?? .distantPast
    }
}

@Test func durationStepsStayInsideTheRange() {
    var draft = ActivityDraft(date: .now)
    draft.durationMin = nil
    draft.adjustDuration(by: 5)
    #expect(draft.durationMin == 50)
    draft.durationMin = 5
    draft.adjustDuration(by: -5)
    #expect(draft.durationMin == 5)
    draft.durationMin = 1440
    draft.adjustDuration(by: 5)
    #expect(draft.durationMin == 1440)
}

@Test func movingTheDayKeepsTheTimeOfDay() {
    let calendar = Calendar.current
    let now = calendar.date(from: DateComponents(year: 2026, month: 10, day: 23, hour: 20, minute: 0))!
    let started = calendar.date(from: DateComponents(year: 2026, month: 10, day: 23, hour: 7, minute: 30))!
    var draft = ActivityDraft(date: started)
    draft.move(toDaysAgo: 1, now: now)
    let parts = calendar.dateComponents([.day, .hour, .minute], from: draft.date)
    #expect(parts.day == 22 && parts.hour == 7 && parts.minute == 30)
}

@Test func movingToTodayNeverLandsInTheFuture() {
    let calendar = Calendar.current
    let now = calendar.date(from: DateComponents(year: 2026, month: 10, day: 23, hour: 8, minute: 0))!
    let started = calendar.date(from: DateComponents(year: 2026, month: 10, day: 20, hour: 18, minute: 0))!
    var draft = ActivityDraft(date: started)
    draft.move(toDaysAgo: 0, now: now)
    #expect(draft.date == now)
}

@Test func effortWordsCoverTheScale() {
    #expect(ActivityDraft.effortWord(1) != ActivityDraft.effortWord(10))
    #expect((1...10).allSatisfy { !ActivityDraft.effortWord($0).isEmpty })
}

@Test func aBlocksKindGoesOutWithItsSetsAndAWorkingOneSaysNothing() throws {
    var draft = ActivityDraft(date: .now.addingTimeInterval(-600))
    draft.sport = .strength
    var warmup = StrengthExerciseDraft(name: "Squat", sets: 1, reps: 10, weightKg: 40)
    warmup.kind = .warmup
    draft.exercises = [warmup, StrengthExerciseDraft(name: "Squat", sets: 2, reps: 8, weightKg: 60)]
    let sets = try #require(draft.creation()["strengthSets"]?.array)
    #expect(sets[0]["kind"] == .string("WARMUP"))
    #expect(sets[1]["kind"] == nil)
}
