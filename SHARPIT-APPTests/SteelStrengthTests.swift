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

    @Test("A muscle of a session names the exercises that work it, those made for it first")
    func aMuscleNamesItsExercises() throws {
        let loads = SteelMuscleLoad.of([
            .init(name: "Pont fessier", sets: 4), .init(name: "Squat gobelet", sets: 3), .init(name: "Squat gobelet", sets: 1),
        ])
        #expect(loads.first?.share == 1 && loads.map(\.share) == loads.map(\.share).sorted(by: >))
        let quads = try #require(loads.first { $0.muscle == .quads })
        #expect(quads.exercises.first == "Squat gobelet" && Set(quads.exercises).count == quads.exercises.count)
        let warmup = V1ActivityStrengthSet(exercise: "Squat gobelet", sets: 1, reps: 10, durationSec: nil, weightKg: 12, kind: "WARMUP")
        #expect(SteelMuscleLoad.of([warmup]).isEmpty)
    }

    @Test("A sport asks its own muscles, and one nobody can tell asks none")
    func aSportHasItsMuscles() {
        #expect(SteelMuscleLoad.of(V1ActivityType.run).map(\.muscle) == [.calves, .quads, .hamstrings, .glutes])
        #expect(SteelMuscleLoad.of(V1ActivityType.bike).first?.muscle == .quads)
        #expect(Set(SteelMuscleLoad.of(V1ActivityType.swim).prefix(2).map(\.muscle)) == [.lats, .delts])
        #expect(SteelMuscleLoad.of(V1ActivityType.other).isEmpty && SteelMuscles.said([]) == nil)
    }

    @Test("The finger stops at the nearest session of the curve")
    func theCurveStopsAtSessions() {
        let start = Date(timeIntervalSince1970: 0)
        let points = [0.0, 10, 40, 100].map { ExerciseProgressionReadout.Point(date: start.addingTimeInterval($0 * 86_400), value: 20 + $0, measure: .estimatedMax) }
        #expect(SteelEvolution.shares(of: points) == [0, 0.1, 0.4, 1])
        #expect([-0.5, 0.04, 0.06, 0.6, 0.75, 3].map { SteelEvolution.nearest(to: $0, in: points) } == [0, 0, 1, 2, 3, 3])
    }
}
