import Foundation
@testable import Sharpit
import Testing

@MainActor
struct SteelStrengthTests {
    private struct Writer: ActivityMutating {
        var refuses = false
        func createActivity(_: [String: JSONValue], token _: String) async throws -> String {
            if refuses { throw SharpitAPIError.message("Non") }
            return "new"
        }
        func updateActivity(id _: String, fields _: [String: JSONValue], token _: String) async throws {}
        func deleteActivity(id _: String, token _: String) async throws {}
    }

    private static let prescription = JSONValue.object(["version": .number(1), "sets": .array([
        exercise("Squat gobelet", sets: 2, reps: 12, kilograms: 22.5, order: 0),
        exercise("Planche", sets: 2, reps: 0, seconds: 60, order: 1),
        exercise("Pompes", sets: 3, reps: 10, order: 2),
    ])])

    private static func exercise(_ name: String, sets: Double, reps: Double, kilograms: Double? = nil, seconds: Double? = nil, order: Double) -> JSONValue {
        .object([
            "exercise": .string(name), "sets": .number(sets), "reps": .number(reps), "order": .number(order),
            "weightKg": kilograms.map(JSONValue.number) ?? .null, "durationSec": seconds.map(JSONValue.number) ?? .null,
        ])
    }

    private func workout(refuses: Bool = false, kept: @escaping (GuidedStrengthSession) -> Void = { _ in }) throws -> SteelWorkout {
        let session = try #require(GuidedStrengthSession.make(title: "Renfo", plannedSessionId: "p", prescription: Self.prescription, startedAt: .now.addingTimeInterval(-600)))
        return SteelWorkout(session: session, finish: .init(client: Writer(refuses: refuses), tokenProvider: { "t" }), live: nil, onKept: kept)
    }

    // MARK: - Sets

    @Test func aSetDoneRestsThenTurnsToWhatComesNext() throws {
        var kept = 0
        let workout = try workout { _ in kept += 1 }
        #expect(workout.stage == .sets)
        workout.act()
        #expect(workout.stage == .rest)
        #expect(workout.rest?.total == GuidedRestPolicy.defaultSec)
        #expect(kept > 0, "every set is written down: a killed app loses none")
        workout.endRest()
        workout.act()
        #expect(workout.shown?.name == "Squat gobelet", "the rest announces the next exercise before the page turns")
        workout.endRest()
        #expect(workout.shown?.name == "Planche")
        #expect(workout.inHand?.setNumber == 1)
    }

    @Test func theWayBackFromARestLetsItRun() throws {
        let workout = try workout()
        workout.act()
        workout.isLookingAway = true
        #expect(workout.stage == .sets)
        #expect(workout.rest != nil)
        workout.catchUp(now: .now.addingTimeInterval(200))
        #expect(workout.rest == nil)
    }

    @Test func aRestIsStretchedAndCutShort() throws {
        let workout = try workout()
        workout.act()
        let before = try #require(workout.rest?.endsAt)
        workout.stretchRest(by: 30)
        #expect(workout.rest?.endsAt == before.addingTimeInterval(30))
        #expect(workout.rest?.total == GuidedRestPolicy.defaultSec + 30)
        workout.stretchRest(by: -500)
        #expect(workout.rest == nil)
    }

    @Test func aPauseHoldsTheRestAndTheClock() throws {
        let workout = try workout()
        let now = Date.now
        workout.act()
        workout.togglePause(now: now)
        #expect(workout.rest?.held != nil)
        #expect(!workout.session.targets.contains { $0.isDone && $0.exerciseName == "Planche" })
        let held = try #require(workout.rest?.held)
        workout.catchUp(now: now.addingTimeInterval(3_600))
        #expect(workout.rest?.held == held, "a paused rest never ends by itself")
        workout.togglePause(now: now.addingTimeInterval(600))
        #expect(workout.rest?.held == nil)
        #expect(abs(workout.session.elapsed(at: now.addingTimeInterval(600)) - 600) < 5, "the ten minutes paused are not counted")
    }

    @Test func aTouchedSetIsTheOneTheSentenceSpeaksOf() throws {
        let workout = try workout()
        let second = workout.sets[1]
        workout.pick(second.id)
        #expect(workout.inHand?.id == second.id)
        workout.set(kilograms: 0, of: second.id)
        #expect(workout.inHand?.loggedWeightKg == nil, "no load is no load, not zero kilos")
        workout.complete(second.id)
        workout.endRest()
        workout.go(to: "Squat gobelet")
        #expect(workout.inHand?.setNumber == 1)
    }

    // MARK: - Holds

    @Test func aHoldStoppedShortIsWrittenAsLongAsItWasHeld() throws {
        let workout = try workout()
        workout.go(to: "Planche")
        workout.act()
        #expect(workout.stage == .hold)
        let start = try #require(workout.hold?.startedAt)
        workout.stopHold(now: start.addingTimeInterval(Double(GuidedHoldClock.prepareSec) + 40))
        let planks = workout.session.targets.filter { $0.exerciseName == "Planche" }
        #expect(planks[0].isDone)
        #expect(planks[0].loggedDurationSec == 40)
        #expect(planks[1].loggedDurationSec == 60, "one set cut short does not shorten the next")
    }

    @Test func aHoldLeftBeforeItBeganIsStillToDo() throws {
        let workout = try workout()
        workout.go(to: "Planche")
        workout.act()
        workout.stopHold(now: .now.addingTimeInterval(2))
        #expect(workout.session.completedCount == 0)
        #expect(workout.stage == .sets)
    }

    @Test func aHoldEndsByItselfEvenWhileTheIPhoneIsLocked() throws {
        let workout = try workout()
        workout.go(to: "Planche")
        workout.act()
        workout.catchUp(now: .now.addingTimeInterval(400))
        #expect(workout.session.targets.first { $0.exerciseName == "Planche" }?.loggedDurationSec == 60)
        #expect(workout.session.completedCount == 1)
    }

    @Test func aHoldOnEachSideKeepsTheShorterOne() {
        let clock = GuidedHoldClock(durationSec: 30, perSide: true)
        let first = Double(GuidedHoldClock.prepareSec)
        #expect(SteelWorkout.held(clock, elapsed: first + 30 + 5 + 12) == 12)
        #expect(SteelWorkout.held(clock, elapsed: first + 20) == 20)
        #expect(SteelWorkout.held(clock, elapsed: 3) == nil)
        #expect(SteelWorkout.held(clock, elapsed: 500) == 30)
    }

    // MARK: - Exercises

    @Test func anExerciseMovedTakesItsSetsAlong() throws {
        let workout = try workout()
        workout.move(from: 0, to: 2)
        #expect(workout.groups.map(\.name) == ["Planche", "Pompes", "Squat gobelet"])
        #expect(workout.groups[2].indices.count == 2)
        workout.move(from: 2, to: 0)
        #expect(workout.groups.map(\.name) == ["Squat gobelet", "Planche", "Pompes"])
    }

    // MARK: - End

    @Test func aSessionKeptGivesItsActivity() async throws {
        let workout = try workout()
        workout.act()
        workout.end()
        #expect(workout.stage == .end)
        #expect(await workout.save() == "new")
    }

    @Test func aRefusedSessionStaysOnScreenWithTheReason() async throws {
        let workout = try workout(refuses: true)
        workout.act()
        workout.end()
        #expect(await workout.save() == nil)
        #expect(workout.failure == "Non")
        #expect(workout.session.completedCount == 1)
        workout.goBack()
        #expect(workout.stage == .sets)
    }

    // MARK: - Reading

    @Test func aShorterSessionLosesASetOrKeepsWhatMattersMost() throws {
        var draft = PlannedSessionDraft.new(on: .now)
        draft.sport = .strength
        draft.durationMin = 45
        draft.exercises = [
            StrengthExerciseDraft(name: "Clamshell", sets: 4, reps: 12), StrengthExerciseDraft(name: "Squat gobelet", sets: 4, reps: 12, weightKg: 22.5),
            StrengthExerciseDraft(name: "Rowing", sets: 5, reps: 10), StrengthExerciseDraft(name: "Planche", sets: 4, reps: 0, durationSec: 60),
        ]
        let versions = SteelLiftReading.shorter(draft)
        #expect(versions.count == 2)
        #expect(versions[0].draft.exercises.map(\.sets) == [3, 3, 4, 3])
        #expect(versions[1].draft.exercises.map(\.name) == ["Squat gobelet", "Rowing"])
        #expect(versions.allSatisfy { $0.minutes < 45 && $0.minutes.isMultiple(of: 5) })
        #expect(SteelLiftReading.main(of: draft.exercises) == draft.exercises[1].id)
        draft.durationMin = 15
        #expect(SteelLiftReading.shorter(draft).isEmpty)
    }

    @Test func whatWasDoneStandsBesideWhatWasAsked() {
        let done = [
            V1ActivityStrengthSet(exercise: "Squat gobelet", sets: 1, reps: 10, durationSec: nil, weightKg: 12, kind: "WARMUP"),
            V1ActivityStrengthSet(exercise: "Squat gobelet", sets: 3, reps: 12, durationSec: nil, weightKg: 20),
        ]
        let report = SteelLiftReport(done, asked: StrengthExerciseDraft.exercises(in: Self.prescription))
        #expect(report.lines.count == 1)
        #expect(report.lines[0].reference == "prévu 2\u{A0}×\u{A0}12")
        #expect(report.missed.map(\.name) == ["Planche", "Pompes"])
        #expect(report.sets == 3, "a warm-up counts in no total")
        #expect(report.kilograms == 720)
    }

    @Test func everyMovementHasItsSteelPicture() {
        for key in ExerciseMotionLibrary.file.motions.keys {
            for isDark in [false, true] {
                #expect(Bundle.main.url(forResource: SteelStillCache.name(key, isDark: isDark), withExtension: "heic") != nil, "no picture for \(key): run scripts/steel-stills.sh")
            }
        }
    }

    @Test func everyMovementSaysWhatItWorks() {
        let unknown = ExerciseMotionLibrary.file.motions.keys.filter { !SteelMuscles.work(ofMotion: $0).isKnown }
        #expect(unknown.isEmpty, "\(unknown.sorted())")
        #expect(SteelMuscles.work(name: "Squat gobelet").target == .quads)
        #expect(ExerciseMotionLibrary.key(name: "Clamshell") == "clamshell")
    }

    @Test func aNameWrittenTwiceIsReadOnce() {
        #expect(SteelLiftWords.name("Oiseau avec élastique (Band Pull-Apart)") == "Oiseau avec élastique")
        #expect(SteelLiftWords.name("Planche") == "Planche")
    }

    @Test func theRuleSaysHalfKilosAndSeconds() {
        #expect(SteelRuleScale(range: 0...600, unit: .halfKilogram).words(45) == "22,5")
        #expect(SteelRuleScale(range: 0...600, unit: .halfKilogram).words(40) == "20")
        #expect(SteelRuleScale(range: 1...120, unit: .fiveSeconds).words(9) == "45 s")
        #expect(SteelRuleScale(range: 1...120, unit: .fiveSeconds).words(18) == "1:30")
    }
}
