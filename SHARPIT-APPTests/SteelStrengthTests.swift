import Foundation
@testable import Sharpit
import Testing

@MainActor
struct SteelStrengthTests {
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

    @Test func everyMovementSaysWhatItWorks() {
        let unknown = ExerciseMotionLibrary.file.motions.keys.filter { !SteelMuscles.work(ofMotion: $0).isKnown }
        #expect(unknown.isEmpty, "\(unknown.sorted())")
        #expect(SteelMuscles.work(name: "Squat gobelet").target == .quads)
        // The catalog files these under another muscle, or under one that only helps.
        for (motion, target) in [
            ("triceps-pushdown", Muscle.triceps), ("cable-crossover", .pectorals), ("ball-dumbbell-press-barbell", .pectorals), ("bodyweight-squat", .quads),
            ("flutter-kicks", .abs), ("rope-climb", .lats), ("handstand-push-up", .delts), ("deadlift", .glutes), ("reverse-fly-one-arm", .delts),
        ] { #expect(SteelMuscles.work(ofMotion: motion).target == target, "\(motion)") }
        // One exercise works the same muscle whatever is held.
        let byBase = Dictionary(grouping: ExerciseMotionLibrary.file.motions.keys, by: ExerciseHowToLibrary.baseMotion)
        for (base, motions) in byBase { #expect(Set(motions.map { SteelMuscles.work(ofMotion: $0).target }).count == 1, "\(base)") }
        #expect(byBase.keys.allSatisfy { MuscleSecondary.byMotion[$0] != nil }, "\(byBase.keys.filter { MuscleSecondary.byMotion[$0] == nil })")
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
