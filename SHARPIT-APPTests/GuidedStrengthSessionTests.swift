import Foundation
import Testing
@testable import Sharpit

@Test func aPrescriptionExpandsIntoOneTargetPerSet() {
    let prescription: JSONValue = .object([
        "version": .number(1),
        "sets": .array([
            .object([
                "exercise": .string("Squat"),
                "sets": .number(3),
                "reps": .number(8),
                "weightKg": .number(60),
                "restSec": .number(90),
                "restMode": .string("time"),
                "order": .number(0),
            ]),
            .object([
                "exercise": .string("Étirement 90/90"),
                "sets": .number(2),
                "reps": .number(0),
                "durationSec": .number(45),
                "order": .number(1),
            ]),
        ]),
    ])

    let session = GuidedStrengthSession.make(
        title: "Force + mobilité",
        plannedSessionId: "ps-1",
        prescription: prescription
    )

    #expect(session?.targets.count == 5)
    #expect(session?.targets.prefix(3).allSatisfy { $0.exerciseName == "Squat" } == true)
    #expect(session?.targets[0].restIsTimed == true)
    #expect(session?.targets[0].restSec == 90)
    #expect(session?.targets[3].isHold == true)
    #expect(session?.targets[3].targetDurationSec == 45)
}

@Test func aSupersetGoesRoundItsExercisesSetBySet() throws {
    func exercise(_ name: String, sets: Double, rest: Double, group: String?, order: Double) -> JSONValue {
        .object([
            "exercise": .string(name), "sets": .number(sets), "reps": .number(8), "order": .number(order),
            "restSec": .number(rest), "restMode": .string("time"), "group": group.map(JSONValue.string) ?? .null,
        ])
    }
    let prescription: JSONValue = .object([
        "version": .number(1),
        "sets": .array([
            exercise("Squat gobelet", sets: 2, rest: 30, group: "A", order: 0),
            exercise("Rowing haltère", sets: 3, rest: 105, group: "A", order: 1),
            exercise("Dead Bug", sets: 1, rest: 60, group: nil, order: 2),
            exercise("Planche", sets: 1, rest: 60, group: nil, order: 3),
        ]),
    ])
    var session = try #require(GuidedStrengthSession.make(title: "Renfo", plannedSessionId: nil, prescription: prescription))

    #expect(session.targets.map(\.exerciseName) == [
        "Squat gobelet", "Rowing haltère", "Squat gobelet", "Rowing haltère", "Rowing haltère", "Dead Bug", "Planche",
    ])
    #expect(session.targets.map(\.setNumber) == [1, 1, 2, 2, 3, 1, 1])

    // The short breath inside the pair, the real rest after it, and one line per exercise saved.
    let first = try #require(session.current)
    session.completeSet(id: first.id)
    #expect(session.current?.exerciseName == "Rowing haltère")
    #expect(GuidedRestPolicy.seconds(after: first, next: session.current) == 30)
    while session.current != nil { session.completeCurrent() }
    #expect(session.activityExercises().map(\.sets) == [2, 3, 1, 1])

    // A pair is two exercises while both are there; its sets read round by round, added ones too.
    #expect(session.partners(of: "Rowing haltère") == ["Squat gobelet", "Rowing haltère"])
    #expect(session.partners(of: "Dead Bug") == ["Dead Bug"])
    session.addSet(toExercise: "Squat gobelet")
    #expect(session.setsInTurn(with: "Rowing haltère").map(\.exerciseName) == [
        "Squat gobelet", "Rowing haltère", "Squat gobelet", "Rowing haltère", "Squat gobelet", "Rowing haltère",
    ])
    // Moved together they keep their turns; moved apart they are two exercises like any other.
    var moved = try #require(GuidedStrengthSession.make(title: "Renfo", plannedSessionId: nil, prescription: prescription))
    moved.moveExercises(fromOffsets: [2], toOffset: 0)
    #expect(moved.targets.prefix(4).map(\.exerciseName) == ["Dead Bug", "Squat gobelet", "Rowing haltère", "Squat gobelet"])
    moved.insertExercise(ExercisePick(name: "Curl"), .after("Squat gobelet"))
    #expect(moved.exerciseGroups.map(\.name) == ["Dead Bug", "Squat gobelet", "Rowing haltère", "Curl", "Planche"])
    moved.moveExercises(fromOffsets: [1], toOffset: 5)
    #expect(moved.partners(of: "Rowing haltère") == ["Rowing haltère"])
    #expect(moved.targets.suffix(2).map(\.exerciseName) == ["Squat gobelet", "Squat gobelet"])

    session.removeExercise("Squat gobelet")
    #expect(session.partners(of: "Rowing haltère") == ["Rowing haltère"])

    // The letter survives an edit of the planned session.
    let edited = StrengthExerciseDraft.prescription(StrengthExerciseDraft.exercises(in: prescription))
    #expect(StrengthExerciseDraft.exercises(in: edited).map(\.superset) == ["A", "A", nil, nil])
}

@Test func completingSetsBuildsAStrengthActivityPayload() throws {
    let prescription: JSONValue = .object([
        "version": .number(1),
        "sets": .array([
            .object([
                "exercise": .string("Squat"),
                "sets": .number(3),
                "reps": .number(8),
                "weightKg": .number(60),
                "order": .number(0),
            ]),
            .object([
                "exercise": .string("Planche"),
                "sets": .number(2),
                "reps": .number(0),
                "durationSec": .number(40),
                "order": .number(1),
            ]),
        ]),
    ])
    var session = try #require(GuidedStrengthSession.make(
        title: "Muscu",
        plannedSessionId: "ps-2",
        prescription: prescription,
        startedAt: Date(timeIntervalSince1970: 1_800_000_000)
    ))

    // Two squat sets at 70 kg / 6 reps, skip the third; one plank hold.
    session.targets[0].loggedReps = 6
    session.targets[0].loggedWeightKg = 70
    session.completeCurrent()
    session.targets[1].loggedReps = 6
    session.targets[1].loggedWeightKg = 70
    session.completeCurrent()
    session.skipCurrent()
    session.targets[3].loggedDurationSec = 40
    session.completeCurrent()
    session.skipCurrent()

    let draft = session.activityDraft(
        finishedAt: Date(timeIntervalSince1970: 1_800_000_000 + 25 * 60),
        rpe: 7,
        feeling: .good
    )
    #expect(draft.sport == .strength)
    #expect(draft.title == "Muscu")
    #expect(draft.durationMin == 25)
    #expect(draft.rpe == 7)
    #expect(draft.feeling == .good)
    #expect(draft.exercises.map(\.name) == ["Squat", "Planche"])
    #expect(draft.exercises[0].sets == 2)
    #expect(draft.exercises[0].reps == 6)
    #expect(draft.exercises[0].weightKg == 70)
    #expect(draft.exercises[1].sets == 1)
    #expect(draft.exercises[1].durationSec == 40)

    let sets = draft.creation()["strengthSets"]?.array
    #expect(sets?.count == 2)
    #expect(sets?[0]["exercise"] == .string("Squat"))
    #expect(sets?[0]["sets"] == .number(2))
    #expect(sets?[0]["reps"] == .number(6))
    #expect(sets?[0]["weightKg"] == .number(70))
    #expect(sets?[1]["durationSec"] == .number(40))
    #expect(sets?[1]["reps"] == .number(1))
}

@Test func previousSetValuesCarryToTheNextOfTheSameExercise() throws {
    let prescription: JSONValue = .object([
        "sets": .array([
            .object([
                "exercise": .string("Deadlift"),
                "sets": .number(2),
                "reps": .number(5),
                "weightKg": .number(100),
                "order": .number(0),
            ]),
        ]),
    ])
    var session = try #require(GuidedStrengthSession.make(
        title: "DL",
        plannedSessionId: nil,
        prescription: prescription
    ))
    session.targets[0].loggedReps = 4
    session.targets[0].loggedWeightKg = 110
    session.completeCurrent()
    #expect(session.targets[1].loggedReps == 4)
    #expect(session.targets[1].loggedWeightKg == 110)
}

@Test func addingASetExtendsTheExerciseAndKeepsOrder() throws {
    let prescription: JSONValue = .object([
        "sets": .array([
            .object([
                "exercise": .string("Bench Press"),
                "sets": .number(2),
                "reps": .number(8),
                "weightKg": .number(60),
                "order": .number(0),
            ]),
        ]),
    ])
    var session = try #require(GuidedStrengthSession.make(
        title: "Push",
        plannedSessionId: nil,
        prescription: prescription
    ))
    #expect(session.exerciseGroups.count == 1)
    #expect(session.targets.count == 2)
    session.addSet(toExercise: "Bench Press")
    #expect(session.targets.count == 3)
    #expect(session.targets.map(\.setNumber) == [1, 2, 3])
    #expect(session.targets.map(\.setCount) == [3, 3, 3])

    let removed = session.targets[1].id
    #expect(session.canRemoveSet(id: removed))
    session.removeSet(id: removed)
    #expect(session.targets.count == 2)
    #expect(session.targets.map(\.setNumber) == [1, 2])
    session.removeSet(id: session.targets[1].id)
    #expect(session.targets.count == 1)
    #expect(!session.canRemoveSet(id: session.targets[0].id))
    session.removeSet(id: session.targets[0].id)
    #expect(session.targets.count == 1)
}

@Test func prescriptionCatalogIdResolvesToGymVisualGifURL() throws {
    let prescription: JSONValue = .object([
        "version": .number(1),
        "sets": .array([
            .object([
                "exercise": .string("Développé couché barre"),
                "exerciseCatalogId": .string("0025"),
                "sets": .number(1),
                "reps": .number(8),
                "order": .number(0),
            ]),
        ]),
    ])
    var session = try #require(GuidedStrengthSession.make(
        title: "Push",
        plannedSessionId: nil,
        prescription: prescription
    ))
    #expect(session.targets[0].exerciseCatalogId == "0025")
    #expect(session.exerciseGroups[0].exerciseCatalogId == "0025")

    // The catalog id finds the app's own demonstration: nothing is fetched from a third party.
    #expect(ExerciseMotionLibrary.key(catalogId: "0025") == "bench-press")

    session.addSet(toExercise: "Développé couché barre")
    #expect(session.targets.last?.exerciseCatalogId == "0025")
}

@Test func frenchExerciseNameResolvesMediaWithoutCatalogId() throws {
    let prescription: JSONValue = .object([
        "version": .number(1),
        "sets": .array([
            .object([
                "exercise": .string("Pompe"),
                "sets": .number(1),
                "reps": .number(10),
                "order": .number(0),
            ]),
        ]),
    ])
    let session = try #require(GuidedStrengthSession.make(
        title: "Push",
        plannedSessionId: nil,
        prescription: prescription
    ))
    #expect(session.targets[0].exerciseCatalogId == "0662")
    #expect(ExerciseMotionLibrary.key(name: "Pompe") == "push-up")
    #expect(ExerciseMediaCatalog.resolveCatalogId(name: "Développé couché barre") == "0025")
}

@Test func aPlanPreviewCarriesItsStrengthPrescriptionForPhoneFollow() {
    let prescription: JSONValue = .object([
        "version": .number(1),
        "sets": .array([
            .object(["exercise": .string("Squat"), "sets": .number(3), "reps": .number(8), "order": .number(0)]),
        ]),
    ])
    let session = V1PlannedSessionItem(
        id: "ps-strength",
        date: Date(timeIntervalSince1970: 1_789_000_000),
        title: "Force",
        type: "STRENGTH",
        durationMin: 40,
        strengthPrescription: prescription
    )
    let preview = PlannedSessionPreview(session: session)
    #expect(preview.canFollowOnPhone)
    #expect(preview.strengthPrescription != nil)
}

@Test func flippingASetBetweenKgAndMinutes() throws {
    let prescription: JSONValue = .object([
        "sets": .array([
            .object([
                "exercise": .string("Squat"),
                "sets": .number(1),
                "reps": .number(8),
                "weightKg": .number(60),
                "order": .number(0),
            ]),
        ]),
    ])
    var session = try #require(GuidedStrengthSession.make(
        title: "Test",
        plannedSessionId: nil,
        prescription: prescription
    ))
    let id = session.targets[0].id
    #expect(session.targets[0].usesDuration == false)
    session.setUsesDuration(id: id, true)
    #expect(session.targets[0].usesDuration == true)
    #expect(session.targets[0].loggedDurationSec == 60)
    #expect(session.targets[0].durationUsesMinutes == true)
    session.targets[0].loggedDurationSec = 60
    session.completeSet(id: id)
    let draft = session.activityDraft()
    #expect(draft.exercises[0].durationSec == 60)
    #expect(draft.exercises[0].weightKg == nil)
    #expect(draft.exercises[0].reps == 0)
}

@Test func theVolumeTemplateIsAsWideAsAnyFiveDigitVolume() {
    let template = GuidedStrengthSetTarget.volumeFigureTemplate
    #expect(template.count == GuidedStrengthSetTarget.volumeFigure(12_345).count)
    #expect(GuidedStrengthSetTarget.volumeFigure(640).count < template.count)
    #expect(GuidedStrengthSetTarget.volumeFigure(3_200).count < template.count)
}

@Test func theSetInHandIsSteppedInPlaceAndGivesWayToTheNext() throws {
    let prescription: JSONValue = .object([
        "sets": .array([
            .object([
                "exercise": .string("Deadlift"),
                "sets": .number(2),
                "reps": .number(5),
                "weightKg": .number(100),
                "order": .number(0),
            ]),
        ]),
    ])
    var session = try #require(GuidedStrengthSession.make(title: "DL", plannedSessionId: nil, prescription: prescription))
    let first = try #require(session.nextSet(ofExercise: "Deadlift"))
    #expect(first.setNumber == 1)

    session.stepReps(id: first.id, by: -1)
    session.stepWeight(id: first.id, by: 2.5)
    #expect(session.targets[0].loggedReps == 4)
    #expect(session.targets[0].loggedWeightKg == 102.5)

    // Stepped down to nothing, the load is unset rather than « 0 kg »; reps stop at zero.
    session.stepWeight(id: first.id, by: -200)
    session.stepReps(id: first.id, by: -50)
    #expect(session.targets[0].loggedWeightKg == nil)
    #expect(session.targets[0].loggedReps == 0)

    session.completeSet(id: first.id)
    #expect(session.nextSet(ofExercise: "Deadlift")?.setNumber == 2)
    session.completeCurrent()
    #expect(session.nextSet(ofExercise: "Deadlift") == nil)
    // A hold has its own page, so it is never the set in hand.
    #expect(session.nextSet(ofExercise: "Planche") == nil)
}

@Test func anExerciseIsInsertedBeforeOrAfterAnotherOrAtTheEnd() throws {
    let prescription: JSONValue = .object([
        "sets": .array([
            .object(["exercise": .string("Squat"), "sets": .number(1), "reps": .number(5), "order": .number(0)]),
            .object(["exercise": .string("Bench Press"), "sets": .number(1), "reps": .number(5), "order": .number(1)]),
        ]),
    ])
    var session = try #require(GuidedStrengthSession.make(title: "Push", plannedSessionId: nil, prescription: prescription))

    let changed1 = session.insertExercise(ExercisePick(name: "Row"), .before("Bench Press"))
    #expect(changed1)
    #expect(session.exerciseGroups.map(\.name) == ["Squat", "Row", "Bench Press"])

    let changed2 = session.insertExercise(ExercisePick(name: "Plank"), .after("Squat"))
    #expect(changed2)
    #expect(session.exerciseGroups.map(\.name) == ["Squat", "Plank", "Row", "Bench Press"])

    let changed3 = session.insertExercise(ExercisePick(name: "Dip"), .end)
    #expect(changed3)
    #expect(session.exerciseGroups.last?.name == "Dip")
    #expect(session.targets.map(\.setNumber).allSatisfy { $0 >= 1 })
}

@Test func insertingAnExerciseAlreadyInTheSessionChangesNothing() throws {
    let prescription: JSONValue = .object([
        "sets": .array([.object(["exercise": .string("Squat"), "sets": .number(2), "reps": .number(5), "order": .number(0)])]),
    ])
    var session = try #require(GuidedStrengthSession.make(title: "Legs", plannedSessionId: nil, prescription: prescription))
    let before = session.targets.count

    let changed4 = session.insertExercise(ExercisePick(name: "squat"), .end)
    #expect(!changed4)
    #expect(session.targets.count == before)
}

@Test func replacingAnExerciseKeepsItsSetsAndTakesTheNewName() throws {
    let prescription: JSONValue = .object([
        "sets": .array([.object(["exercise": .string("Squat"), "sets": .number(3), "reps": .number(5), "weightKg": .number(80), "order": .number(0)])]),
    ])
    var session = try #require(GuidedStrengthSession.make(title: "Legs", plannedSessionId: nil, prescription: prescription))
    session.completeSet(id: session.targets[0].id)

    let changed5 = session.replaceExercise("Squat", with: ExercisePick(name: "Leg Press", note: "Pieds hauts"))
    #expect(changed5)
    #expect(session.exerciseGroups.map(\.name) == ["Leg Press"])
    #expect(session.targets.count == 3)
    #expect(session.targets.map(\.targetWeightKg) == [80, 80, 80])
    #expect(session.targets[0].isDone)
    #expect(session.targets[0].notes == "Pieds hauts")
}

@Test func replacingWithAnExerciseAlreadyInTheSessionIsRefused() throws {
    let prescription: JSONValue = .object([
        "sets": .array([
            .object(["exercise": .string("Squat"), "sets": .number(1), "reps": .number(5), "order": .number(0)]),
            .object(["exercise": .string("Row"), "sets": .number(1), "reps": .number(5), "order": .number(1)]),
        ]),
    ])
    var session = try #require(GuidedStrengthSession.make(title: "Legs", plannedSessionId: nil, prescription: prescription))

    let changed6 = session.replaceExercise("Squat", with: ExercisePick(name: "Row"))
    #expect(!changed6)
    #expect(session.exerciseGroups.map(\.name) == ["Squat", "Row"])
}

@Test func removingAnExerciseTakesAllItsSetsAndNoOthers() throws {
    let prescription: JSONValue = .object([
        "sets": .array([
            .object(["exercise": .string("Squat"), "sets": .number(3), "reps": .number(5), "order": .number(0)]),
            .object(["exercise": .string("Row"), "sets": .number(2), "reps": .number(8), "order": .number(1)]),
        ]),
    ])
    var session = try #require(GuidedStrengthSession.make(title: "Legs", plannedSessionId: nil, prescription: prescription))

    session.removeExercise("Squat")
    #expect(session.exerciseGroups.map(\.name) == ["Row"])
    #expect(session.targets.count == 2)
}

@Test func severalExercisesAreInsertedInTheOrderChosen() throws {
    let prescription: JSONValue = .object([
        "sets": .array([
            .object(["exercise": .string("Squat"), "sets": .number(1), "reps": .number(5), "order": .number(0)]),
            .object(["exercise": .string("Row"), "sets": .number(1), "reps": .number(5), "order": .number(1)]),
        ]),
    ])
    var session = try #require(GuidedStrengthSession.make(title: "Legs", plannedSessionId: nil, prescription: prescription))

    session.insertExercises([ExercisePick(name: "Plank"), ExercisePick(name: "Dip")], .after("Squat"))
    #expect(session.exerciseGroups.map(\.name) == ["Squat", "Plank", "Dip", "Row"])

    session.insertExercises([ExercisePick(name: "Curl"), ExercisePick(name: "Lunge")], .before("Squat"))
    #expect(session.exerciseGroups.map(\.name) == ["Curl", "Lunge", "Squat", "Plank", "Dip", "Row"])

    session.insertExercises([ExercisePick(name: "Crunch"), ExercisePick(name: "squat")], .end)
    #expect(session.exerciseGroups.last?.name == "Crunch")
    #expect(session.exerciseGroups.count == 7)
}

@Test func thePickerConfirmsWithWhatItWillDo() {
    #expect(ExercisePickerReadout.confirmTitle(count: 1, isReplacing: false) == "Ajouter")
    #expect(ExercisePickerReadout.confirmTitle(count: 3, isReplacing: false) == "Ajouter 3")
    #expect(ExercisePickerReadout.confirmTitle(count: 1, isReplacing: true) == "Remplacer")
}

@Test func aPauseIsLeftOutOfTheSessionLength() throws {
    let start = Date(timeIntervalSince1970: 1_000_000)
    var session = GuidedStrengthSession(title: "Push", plannedSessionId: nil, targets: [], startedAt: start)
    session.pause(at: start.addingTimeInterval(600))
    #expect(session.isPaused)
    #expect(session.elapsed(at: start.addingTimeInterval(900)) == 600, "the clock stands still while paused")
    session.resume(at: start.addingTimeInterval(1_200))
    #expect(session.elapsed(at: start.addingTimeInterval(1_800)) == 1_200)
    #expect(session.activityDraft(finishedAt: start.addingTimeInterval(1_800)).durationMin == 20)
}

@Test func exercisesMoveWithTheirSets() throws {
    let prescription: JSONValue = .object([
        "sets": .array([
            .object(["exercise": .string("Squat"), "sets": .number(2), "reps": .number(5), "order": .number(0)]),
            .object(["exercise": .string("Row"), "sets": .number(1), "reps": .number(5), "order": .number(1)]),
            .object(["exercise": .string("Plank"), "sets": .number(1), "reps": .number(1), "order": .number(2)]),
        ]),
    ])
    var session = try #require(GuidedStrengthSession.make(title: "Mix", plannedSessionId: nil, prescription: prescription))
    session.moveExercises(fromOffsets: IndexSet(integer: 0), toOffset: 3)
    #expect(session.exerciseGroups.map(\.name) == ["Row", "Plank", "Squat"])
    #expect(session.targets.filter { $0.exerciseName == "Squat" }.map(\.setNumber) == [1, 2])
}

@Test func abandoningSaysWhatIsLost() {
    #expect(GuidedStrengthReadout.abandonMessage(done: 0) == "Rien ne sera enregistré.")
    #expect(GuidedStrengthReadout.abandonMessage(done: 1) == "La série faite ne sera pas enregistrée.")
    #expect(GuidedStrengthReadout.abandonMessage(done: 7) == "Les 7 séries faites ne seront pas enregistrées.")
}

@Test func everySetButTheLastOpensARestOfThePlansLengthOrTheDefault() throws {
    let prescription: JSONValue = .object([
        "version": .number(1),
        "sets": .array([
            .object([
                "exercise": .string("Squat"), "sets": .number(2), "reps": .number(8),
                "restSec": .number(120), "restMode": .string("time"), "order": .number(0),
            ]),
            .object([
                "exercise": .string("Gainage"), "sets": .number(1), "reps": .number(0),
                "durationSec": .number(45), "order": .number(1),
            ]),
        ]),
    ])
    var session = try #require(GuidedStrengthSession.make(title: "Force", plannedSessionId: "ps", prescription: prescription))
    let first = try #require(session.current)
    session.completeSet(id: first.id)
    #expect(GuidedRestPolicy.seconds(after: first, next: session.current) == 120)

    let second = try #require(session.current)
    session.completeSet(id: second.id)
    let plank = try #require(session.current)
    #expect(GuidedRestPolicy.seconds(after: second, next: plank) == 120)

    session.completeSet(id: plank.id)
    // No rest planned on the hold: the default — but it was the last set, so none at all.
    #expect(GuidedRestPolicy.seconds(after: plank, next: session.current) == nil)
    #expect(GuidedRestPolicy.seconds(after: plank, next: second) == GuidedRestPolicy.defaultSec)
}

// MARK: - One exercise at a time (the athlete's mock-up, 2026-12-05)

@Test func thePageTurnsOnceAnExerciseHasNoSetLeft() throws {
    let prescription: JSONValue = .object([
        "sets": .array([
            .object(["exercise": .string("Squat"), "sets": .number(2), "reps": .number(5), "order": .number(0)]),
            .object(["exercise": .string("Row"), "sets": .number(1), "reps": .number(5), "order": .number(1)]),
        ]),
    ])
    var session = try #require(GuidedStrengthSession.make(title: "Mix", plannedSessionId: nil, prescription: prescription))
    let squat = session.targets.filter { $0.exerciseName == "Squat" }.map(\.id)
    let row = session.targets.filter { $0.exerciseName == "Row" }.map(\.id)
    #expect(session.setInHand(ofExercise: "Squat")?.id == squat[0])

    session.completeSet(id: squat[0])
    #expect(session.setInHand(ofExercise: "Squat")?.id == squat[1])

    session.completeSet(id: squat[1])
    #expect(session.setInHand(ofExercise: "Squat") == nil)

    session.completeSet(id: row[0])
}

@Test func theCardNamesTheSetInHand() {
    let open = GuidedStrengthReadout.setInHand(number: 2, done: 1, total: 4)
    #expect(open.lead == "Série 2")
    #expect(open.trail == "sur 4")

    let done = GuidedStrengthReadout.setInHand(number: nil, done: 4, total: 4)
    #expect(done.lead == "Série 4", "all done: the title keeps its shape")
    #expect(done.trail == "sur 4")
}
