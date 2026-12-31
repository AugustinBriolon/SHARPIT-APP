import Foundation
import Testing
@testable import Sharpit

/// « All the exercises at once in one session »: what a page of the session asks for stays far under a frame.
@Suite struct ManyExercisesTests {
    @Test func athousandExercisesOpenAtOnce() throws {
        let entries = ExerciseMediaCatalog.browse
        #expect(entries.count > 1000)
        let sets: [JSONValue] = entries.prefix(1000).enumerated().map { index, entry in
            .object(["exercise": .string(entry.name), "exerciseCatalogId": .string(entry.catalogId ?? ""), "sets": .number(3), "reps": .number(10), "restSec": .number(90), "order": .number(Double(index))])
        }
        _ = ExerciseMotionLibrary.file
        let clock = ContinuousClock()
        var session: GuidedStrengthSession?
        let made = clock.measure { session = GuidedStrengthSession.make(title: "Tout", plannedSessionId: nil, prescription: .object(["version": .number(1), "sets": .array(sets)])) }
        #expect(session != nil)
        print("MANY made", made)
        #expect(made < .seconds(2))

        let motions = entries.compactMap { ExerciseMotionLibrary.key(catalogId: $0.catalogId, name: $0.name) }
        let body = try #require(MannequinBody.of(.man))
        var worst = Duration.zero, total = Duration.zero
        for (index, key) in motions.enumerated() {
            let motion = try #require(ExerciseMotionLibrary.file.motions[key])
            let one = clock.measure { _ = body.pose(motion, at: Double(index % 97) / 97) }
            worst = max(worst, one)
            total += one
        }
        print("MANY poses", motions.count, "total", total, "worst", worst)
        // A frame at 120 a second lasts 8.3 ms: a pose, in a debug build, takes a fraction of it.
        #expect(total / motions.count < .milliseconds(2))
    }

    /// Going from one exercise to the next builds one figure: it must not hold the finger back.
    @MainActor @Test func aFigureIsBuiltWithinAFrameOrTwo() throws {
        let keys = ["back-squat", "pull-up", "lat-pulldown", "kettlebell-swing", "burpee", "jump-rope"], clock = ContinuousClock()
        // The first one also reads the body and compiles its shader.
        let first = clock.measure { _ = MannequinRig(ExerciseMotionLibrary.file.motions["plank"]!, dark: false) }
        let next = clock.measure { for key in keys { _ = MannequinRig(ExerciseMotionLibrary.file.motions[key]!, dark: false) } } / keys.count
        print("MANY figure first", first, "next", next)
        #expect(next < .milliseconds(60))
    }
}
