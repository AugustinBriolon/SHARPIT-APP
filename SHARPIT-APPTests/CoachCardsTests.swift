import Foundation
import Testing
@testable import Sharpit

/// The web's contract fixtures (SHARPIT `coach/chat/cards/fixtures`), decoded the app's way.
private func cardPart(_ name: String) throws -> JSONValue {
    try JSONDecoder().decode(JSONValue.self, from: fixtureData("CoachCards/\(name)"))
}

private func replacing(_ key: String, with value: JSONValue, in part: JSONValue) -> JSONValue {
    guard case .object(var fields) = part else { return part }
    fields[key] = value
    return .object(fields)
}

@Test func anIntervalWorkoutDecodesWithItsRepeatedGroup() throws {
    let workout = try #require(CoachWorkout(part: try cardPart("workout-run-intervals.json")))

    #expect(workout.type == .run)
    #expect(workout.intensity == "THRESHOLD")
    #expect(workout.durationMin == 60)
    let blocks = try #require(workout.endurancePrescription?.blocks)
    #expect(blocks.map(\.repeats) == [1, 6, 1])
    #expect(blocks[1].steps.map(\.kind) == ["interval", "recovery"])
    #expect(CoachWorkoutFormat.stepDetail(blocks[1].steps[0]) == "1 km · Seuil")
    #expect(CoachWorkoutFormat.stepKind(blocks[1].steps[0]) == "Travail")
    #expect(workout.warnings.count == 1)
}

@Test func aStrengthWorkoutReadsItsExercisesAndNulls() throws {
    let workout = try #require(CoachWorkout(part: try cardPart("workout-strength.json")))
    let exercises = try #require(workout.strengthPrescription?.sets)

    #expect(workout.endurancePrescription == nil)
    #expect(CoachWorkoutFormat.exercise(exercises[0]) == "3 × 10 · 20 kg · repos 90 s")
    // Explicit nulls (weightKg, restSec, notes) read as absent.
    #expect(CoachWorkoutFormat.exercise(exercises[1]) == "3 × 45 s · repos au Lap")
    #expect(exercises[1].notes == nil)
    #expect(workout.warnings.isEmpty)
}

@Test func aMinimalWorkoutDrawsWithoutFigures() throws {
    let workout = try #require(CoachWorkout(part: try cardPart("workout-minimal.json")))

    #expect(workout.type == .swim)
    #expect(workout.endurancePrescription == nil && workout.strengthPrescription == nil)
    #expect(CoachWorkoutFormat.summary(workout, isExpertReading: false) == nil)
}

@MainActor
@Test func theSummaryNamesLoadInTheReadingsWords() throws {
    let workout = try #require(CoachWorkout(part: try cardPart("workout-run-intervals.json")))

    #expect(CoachWorkoutFormat.summary(workout, isExpertReading: false) == "60 min · charge 72")
    #expect(CoachWorkoutFormat.summary(workout, isExpertReading: true) == "60 min · 72 TSS")
}

@Test func anInvalidOrUnfinishedCardIsLeftOut() throws {
    #expect(CoachWorkout(part: try cardPart("workout-invalid.json")) == nil)

    let valid = try cardPart("workout-run-intervals.json")
    #expect(CoachWorkout(part: replacing("state", with: .string("input-streaming"), in: valid)) == nil)
    #expect(CoachWorkout(part: replacing("output", with: .object(["ok": .bool(false), "error": .string("x")]), in: valid)) == nil)
    #expect(CoachWorkout(part: replacing("output", with: .object(["ok": .bool(true), "schemaVersion": .number(2)]), in: valid)) == nil)
    // Another tool's part never reads as a card.
    #expect(CoachWorkout(part: replacing("type", with: .string("tool-createPlannedSession"), in: valid)) == nil)
}

@Test func followUpsDecodeInOrder() throws {
    let followUps = try #require(CoachFollowUps(part: try cardPart("follow-ups.json")))

    #expect(followUps.suggestions.count == 3)
    #expect(followUps.suggestions.first == "Et si je n’ai que 45 min ?")
}

@Test func aTurnReadsProseThenItsCards() throws {
    let message = CoachMessage(role: .assistant, text: "", parts: [
        .object(["type": .string("step-start")]),
        .object(["type": .string("text"), "text": .string("Voici ta séance.")]),
        try cardPart("workout-run-intervals.json"),
        try cardPart("workout-invalid.json"),
        try cardPart("follow-ups.json"),
    ])

    let ids = CoachSegment.segments(of: message).map(\.id)
    #expect(ids == ["text-0", "workout-call-run-1", "follow-ups-call-follow-1"])
    // The cards are not prose: copying the answer takes its words only.
    #expect(CoachMessageCopy.plainText(of: message) == "Voici ta séance.")
}

// The data cards (SHARPIT ADR-119): the web's fixtures, decoded the app's way.
private func dataCardPart(_ name: String) throws -> JSONValue {
    try JSONDecoder().decode(JSONValue.self, from: fixtureData("CoachDataCards/\(name)"))
}

@Test func theDayScoresCardKeepsTheToolsOwnFigures() throws {
    let card = try #require(CoachDataCard(part: try dataCardPart("day-scores.json")))

    guard case .dayScores(let scores) = card else { Issue.record("not a day scores card"); return }
    #expect(scores.energyBank == .init(value: 71, typicalBaseline: 64))
    #expect(scores.stress == 38 && scores.readiness == 66)
    #expect(CoachDataCardFormat.band(try #require(scores.targetBand)) == "8–12")
}

@Test func theSleepCardReadsAMissingNightAsAbsentNotZero() throws {
    let card = try #require(CoachDataCard(part: try dataCardPart("sleep-vs-readiness.json")))

    guard case .sleepVsReadiness(let days, let points) = card else { Issue.record("not a sleep card"); return }
    #expect(days == 7)
    #expect(points[1].sleepMinutes == nil && points[1].readiness == 55)
    #expect(CoachDataCardFormat.sleep(try #require(points[0].sleepMinutes)) == "6 h 50")
}

@Test func theTargetBandCardWordsItsStatus() throws {
    let card = try #require(CoachDataCard(part: try dataCardPart("target-band.json")))

    guard case .targetBand(_, let band, let readiness) = card else { Issue.record("not a band card"); return }
    #expect(CoachDataCardFormat.status(band.status) == "sous la cible")
    #expect(readiness == nil)
}

@Test func aDataCardOfAnotherVersionOrStillRunningIsLeftOut() throws {
    let part = try dataCardPart("day-scores.json")
    guard case .object(var fields) = part, case .object(var output)? = fields["output"] else { return }
    output["schemaVersion"] = .number(2)
    fields["output"] = .object(output)
    #expect(CoachDataCard(part: .object(fields)) == nil)

    fields["state"] = .string("input-available")
    output["schemaVersion"] = .number(1)
    fields["output"] = .object(output)
    #expect(CoachDataCard(part: .object(fields)) == nil)
}

@Test func aReadToolPartWithoutACardDrawsNothing() throws {
    let part = try JSONDecoder().decode(JSONValue.self, from: Data("""
    {"type":"tool-explainDayScores","state":"output-available","input":{},"output":{"ok":true,"markdown":"x"}}
    """.utf8))
    #expect(CoachDataCard(part: part) == nil)
}

// Cards the server lays itself (SHARPIT-WEBAPP ADR-220): a `data-card` part, the same contract.
@Test func aNutritionDayCardLaidByTheServerDecodes() throws {
    let card = try #require(CoachDataCard(part: try dataCardPart("nutrition-day.json")))

    guard case .nutritionDay(let day) = card else { Issue.record("not a nutrition card"); return }
    #expect(day.trainingDayId == "2026-12-20")
    #expect(day.calories == .init(consumed: 1480, goal: 2350))
    #expect(day.protein == .init(consumed: 92, goal: 140) && day.carbohydrates == .init(consumed: 160, goal: 290))
    #expect(day.fat == .init(consumed: 48, goal: nil))
}

@Test func aTrainingLoadCardLaidByTheServerDecodes() throws {
    let card = try #require(CoachDataCard(part: try dataCardPart("training-load.json")))

    guard case .trainingLoad(let load) = card else { Issue.record("not a load card"); return }
    #expect(load.fitness == 62 && load.fatigue == 71 && load.form == -9)
    #expect(load.formSeries.count == 13 && load.formSeries.first == 4 && load.formSeries.last == -9)
    #expect(!load.calibrating)
    #expect(TrainingLoadReadout.signed(load.form) == "−9")
}

@Test func aWeekAheadCardLaidByTheServerDecodes() throws {
    let card = try #require(CoachDataCard(part: try dataCardPart("week-ahead.json")))

    guard case .weekAhead(let days) = card else { Issue.record("not a week card"); return }
    #expect(days.map(\.trainingDayId) == (20...26).map { "2026-12-\($0)" })
    #expect(days.map(\.sessions.count) == [1, 2, 0, 1, 0, 0, 1])
    #expect(days[0].sessions[0] == .init(title: "Footing endurance", type: "RUN", durationMin: 45, completed: true))
    #expect(days[6].sessions[0].durationMin == nil)
}

@Test func aWeekSessionPlannedWithoutANameStillDecodes() throws {
    let untitled: JSONValue = .object(["title": .null, "type": .string("SWIM"), "durationMin": .number(40), "intensity": .null, "completed": .bool(false)])
    let day: JSONValue = .object(["trainingDayId": .string("2026-12-20"), "sessions": .array([untitled])])
    let part = laidPart(card: .object(["kind": .string("weekAhead"), "days": .array([day])]))

    guard case .weekAhead(let days) = try #require(CoachDataCard(part: part)) else { Issue.record("not a week card"); return }
    #expect(days[0].sessions[0].title == nil)
    #expect(days[0].sessions[0].type == "SWIM")
}

/// A `data-card` part around `card`, as the route lays it.
private func laidPart(card: JSONValue, schemaVersion: Double = 1) -> JSONValue {
    .object(["type": .string("data-card"), "id": .string("card"), "data": .object(["schemaVersion": .number(schemaVersion), "card": card, "markdown": .string("x")])])
}

@Test func aKindAReadToolAlsoReturnsDecodesFromALaidPart() throws {
    let card = try #require(try dataCardPart("day-scores.json")["output"]?["card"])

    #expect(CoachDataCard(part: laidPart(card: card)) == CoachDataCard(part: try dataCardPart("day-scores.json")))
    #expect(CoachDataCard(part: laidPart(card: card)) != nil)
}

@Test func aLaidCardOfAnotherVersionAnUnknownKindOrMalformedIsLeftOut() throws {
    let card = try #require(try dataCardPart("training-load.json")["data"]?["card"])
    #expect(CoachDataCard(part: laidPart(card: card, schemaVersion: 2)) == nil)
    #expect(CoachDataCard(part: laidPart(card: .object(["kind": .string("hydrationDay"), "litres": .number(2)]))) == nil)
    // A known kind missing a figure, and a week without days.
    #expect(CoachDataCard(part: laidPart(card: .object(["kind": .string("trainingLoad"), "trainingDayId": .string("2026-12-20")]))) == nil)
    #expect(CoachDataCard(part: laidPart(card: .object(["kind": .string("weekAhead"), "days": .array([])]))) == nil)
    #expect(CoachDataCard(part: .object(["type": .string("data-card"), "id": .string("card")])) == nil)
}

@Test func aLaidCardSitsAboveTheProseAndGoesBackUntouched() throws {
    let laid = try dataCardPart("week-ahead.json")
    let text: JSONValue = .object(["type": .string("text"), "text": .string("Voici ta semaine.")])
    let message = CoachMessage(id: "a", role: .assistant, text: "", parts: [laid, text])

    #expect(CoachSegment.segments(of: message).map(\.id) == ["data-card-card", "text-1"])
    #expect(CoachCards.draws(laid))
    // The server replays the turn: the card's part goes back as it came.
    let wire = try #require(CoachChatClient.wireMessage(message)["parts"] as? [Any])
    let sent = try JSONDecoder().decode(JSONValue.self, from: JSONSerialization.data(withJSONObject: wire[0]))
    #expect(sent == laid)
}

@Test func anIntakeIsReadAgainstItsGoalAndAloneWithoutOne() {
    let protein = CoachDataCard.Intake(consumed: 92, goal: 140)
    #expect(CoachDataCardFormat.goalSuffix(protein, unit: "g") == " / 140 g")
    #expect(CoachDataCardFormat.intakeShare(protein) == 92.0 / 140)
    // No goal, or a goal of nothing: the figure alone, no bar, never « / 0 ».
    for goal in [nil, 0.0] {
        let fat = CoachDataCard.Intake(consumed: 48, goal: goal)
        #expect(CoachDataCardFormat.goalSuffix(fat, unit: "g") == " g")
        #expect(CoachDataCardFormat.intakeShare(fat) == nil)
    }
    #expect(CoachDataCardFormat.intakeShare(.init(consumed: 3000, goal: 2350)) == 1)
}

@Test func questionsDecodeWithTheirAnswers() throws {
    let card = try #require(CoachQuestions(part: try cardPart("questions.json")))
    #expect(card.questions.map(\.question) == ["Combien de temps as-tu cette semaine ?", "Un jour est-il pris ?"])
    #expect(card.questions[1].choices == ["Aucun", "Mercredi", "Jeudi", "Le week-end"])
}

/// One question: the answer alone. Two: nothing until both are answered, then each with its question.
@Test func questionsReplyOnlyOnceEveryQuestionIsAnswered() throws {
    let card = try #require(CoachQuestions(part: try cardPart("questions.json")))
    #expect(card.reply([0: "4 à 6 h"]) == nil)
    #expect(card.reply([0: "4 à 6 h", 1: "Jeudi"]) == "Combien de temps as-tu cette semaine ? 4 à 6 h\nUn jour est-il pris ? Jeudi")

    let single = CoachQuestions.Item(question: "Comment va ton genou ?", choices: ["Mieux", "Pareil", "Pire"])
    let one = try #require(CoachQuestions(part: replacing(
        "input",
        with: .object(["questions": .array([.object([
            "question": .string(single.question),
            "choices": .array(single.choices.map(JSONValue.string)),
        ])])]),
        in: try cardPart("questions.json")
    )))
    #expect(one.reply([0: "Pire"]) == "Pire")
}

@Test func refusedQuestionsAreNotDrawn() throws {
    let refused = replacing("output", with: .object(["ok": .bool(false), "error": .string("double")]), in: try cardPart("questions.json"))
    #expect(CoachQuestions(part: refused) == nil)
}

@Test func questionsTakeTheirPlaceInTheTurn() throws {
    let message = CoachMessage(role: .assistant, text: "", parts: [
        .object(["type": .string("text"), "text": .string("Pour ajuster ta semaine, il me manque deux choses.")]),
        try cardPart("questions.json"),
    ])
    #expect(CoachSegment.segments(of: message).map(\.id) == ["text-0", "questions-call-questions-1"])
    #expect(CoachActivity.current(parts: message.parts ?? []) == nil)
}

/// The coach may end a turn on its questions alone (seen 2026-11-30): that is an answer, not an empty one.
@Test func aTurnOfQuestionsAloneIsAnAnswer() throws {
    #expect(CoachUIParts.hasContent([try cardPart("questions.json")]))
    #expect(!CoachUIParts.hasContent([.object(["type": .string("step-start")])]))
}
