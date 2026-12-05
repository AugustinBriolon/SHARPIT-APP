import Foundation
import Testing
@testable import Sharpit

@Test func thePositionReadsAsTheExerciseAndTheSetCountedFromOne() {
    let position = GuidedStrengthRestAttributes.Position(exercise: 3, exerciseCount: 6, set: 2, setCount: 4, setsDone: 1)
    #expect(GuidedStrengthLivePositionCopy.line(position) == "Exercice 3/6 · série 2/4")
    #expect(GuidedStrengthLivePositionCopy.setFraction(position) == "2/4")
    #expect(GuidedStrengthLivePositionCopy.nextLabel(position) == "Ensuite · série 2/4")
    #expect(GuidedStrengthLivePositionCopy.nextLabel(nil) == "Ensuite")
    #expect(GuidedStrengthLivePositionCopy.nextLine(position: position, load: "8 × 60 kg") == "Ensuite · série 2/4 · 8 × 60 kg")
    #expect(GuidedStrengthLivePositionCopy.nextLine(position: nil, load: nil) == "Ensuite")
}

@Test func theVolumeReadsInKilosUnderATonneAndInTonnesAbove() {
    let fr = Locale(identifier: "fr_FR")
    #expect(GuidedStrengthLivePositionCopy.tonnes(850, locale: fr) == "850 kg")
    #expect(GuidedStrengthLivePositionCopy.tonnes(12_440, locale: fr) == "12,4 t")
    #expect(GuidedStrengthLivePositionCopy.tonnes(3_000, locale: fr) == "3 t")
    #expect(GuidedStrengthLivePositionCopy.tonnes(.nan, locale: fr) == "0 kg")
    let summary = GuidedStrengthRestAttributes.Summary(duration: "52 min", sets: 1, volumeKg: 400)
    #expect(GuidedStrengthLivePositionCopy.summaryLine(summary) == "52 min · 400 kg · 1 série")
}

@MainActor
@Test func theActivityFollowsTheSetInHandAndTheLastOneTicked() throws {
    let prescription: JSONValue = .object([
        "version": .number(1),
        "sets": .array([
            .object(["exercise": .string("Squat"), "sets": .number(2), "reps": .number(8), "weightKg": .number(60), "order": .number(0)]),
            .object(["exercise": .string("Rowing"), "sets": .number(3), "reps": .number(10), "weightKg": .number(40), "order": .number(1)]),
        ]),
    ])
    var session = try #require(GuidedStrengthSession.make(title: "Force", plannedSessionId: "ps", prescription: prescription))
    let first = try #require(session.current)
    session.completeSet(id: first.id)

    let context = GuidedStrengthRestLiveActivityController.Context(session: session)
    #expect(context.position == .init(exercise: 1, exerciseCount: 2, set: 2, setCount: 2, setsDone: 1))
    #expect(context.load == "8 × 60 kg")
    #expect(context.lastSet == "8 × 60 kg")
    #expect(context.sessionPaused == false)
}

@Test func aRaceClockRoundsToTheMinute() {
    #expect(PlanDayLiveCopy.raceClock(1_680) == "28'")
    #expect(PlanDayLiveCopy.raceClock(4_320) == "1 h 12")
    #expect(PlanDayLiveCopy.raceClock(9_060) == "2 h 31")
    #expect(PlanDayLiveCopy.raceClock(-5) == "0'")
}

@Test func theProfileSharesTheSessionByStepLength() {
    let blocks: [SessionDayAttributes.Block] = [.init(work: false, seconds: 600), .init(work: true, seconds: 1_800)]
    #expect(PlanDayLiveCopy.shares(blocks) == [0.25, 0.75])
    #expect(PlanDayLiveCopy.shares([]).isEmpty)
}

/// The server writes these attributes in JSON: the keys and the Unix date must decode as pushed.
@Test func aPushedSessionDayDecodes() throws {
    let json = """
    {"sessionId":"ps1","sport":"RUN","title":"Course · Seuil","detail":"58 min","startsAt":1765000000,
     "isKey":true,"blocks":[{"work":false,"seconds":600},{"work":true,"seconds":1800}]}
    """
    let attributes = try JSONDecoder().decode(SessionDayAttributes.self, from: Data(json.utf8))
    #expect(attributes.activityType == .run)
    #expect(attributes.startDate == Date(timeIntervalSince1970: 1_765_000_000))
    let race = """
    {"goalId":"g","title":"Tri M","legs":[{"sport":"SWIM","seconds":1680}],"finishSec":9060}
    """
    let decoded = try JSONDecoder().decode(RaceDayAttributes.self, from: Data(race.utf8))
    #expect(decoded.legs.first?.activityType == .swim)
    #expect(decoded.targetSec == nil)
}

@MainActor
@Test func aSessionCardLeavesOnceItsStartHasCome() {
    let start = Date(timeIntervalSince1970: 1_796_000_000)
    let attributes = SessionDayAttributes(
        sessionId: "s", sport: "RUN", title: "Sortie longue", detail: "70 min",
        startsAt: start.timeIntervalSince1970, isKey: false, blocks: []
    )
    #expect(!PlanDayLiveActivityTokens.hasStarted(attributes, now: start.addingTimeInterval(-60)))
    #expect(PlanDayLiveActivityTokens.hasStarted(attributes, now: start))
    #expect(PlanDayLiveActivityTokens.hasStarted(attributes, now: start.addingTimeInterval(600)))
}
