import Foundation
import Testing
@testable import Sharpit

/// Records what the page asked the server to set.
private actor RecordingFreshness: MuscleFreshnessServing {
    private(set) var set: [(String, Int?)] = []
    let answer: Data
    init(answer: Data) { self.answer = answer }
    func muscleFreshnessData(trainingDayId: String, token: String) async throws -> Data { answer }
    func setFreshness(muscle: String, freshnessPct: Int?, token: String) async throws {
        set.append((muscle, freshnessPct))
    }
}

private let todayPayload = """
{"apiVersion":1,"trainingDayId":"\(TrainingDayId.today())","asOf":"2026-11-30T10:00:00.000Z","muscles":[
 {"muscle":"quads","freshnessPct":45,"state":"fatigued","lastLoadedAt":"2026-11-29T07:00:00.000Z","overriddenAt":"2026-11-30T09:00:00.000Z"},
 {"muscle":"calves","freshnessPct":90,"state":"recovered","lastLoadedAt":null}
]}
"""

@MainActor
@Suite struct StrengthEffortAndFreshnessTests {
    /// Each word stands for the RPE the server's freshness reads (8 = a working set).
    @Test func theEffortWordsMapToRPE() {
        #expect(StrengthSetEffort.allCases.map(\.rpe) == [5, 6, 7, 9, 10])
        #expect(StrengthSetEffort(rpe: 8) == .right || StrengthSetEffort(rpe: 8) == .hard)
        #expect(StrengthSetEffort(rpe: 10) == .failed)
        #expect(StrengthSetEffort(rpe: nil) == nil)
    }

    /// The effort picked for an exercise goes out with its sets; an unrated one goes without.
    @Test func aGuidedSessionSendsEachExercisesEffort() throws {
        let prescription: JSONValue = .object([
            "sets": .array([
                .object(["exercise": .string("Squat"), "sets": .number(1), "reps": .number(5), "order": .number(0)]),
                .object(["exercise": .string("Row"), "sets": .number(1), "reps": .number(8), "order": .number(1)]),
            ]),
        ])
        var session = try #require(GuidedStrengthSession.make(title: "Mix", plannedSessionId: nil, prescription: prescription))
        session.completeCurrent()
        session.completeCurrent()

        let draft = session.activityDraft(efforts: ["Squat": .hard])
        #expect(draft.exercises.map(\.rpe) == [9, nil])
        let sets = try #require(draft.creation()["strengthSets"]?.array)
        #expect(sets[0]["rpe"] == .number(9))
        #expect(sets[1]["rpe"] == nil)
    }

    @Test func aMuscleTheAthleteSetSaysSo() throws {
        let reading = try JSONDecoder().decode(V1MuscleFreshness.self, from: Data(todayPayload.utf8))
        let quads = try #require(reading.muscles.first)
        #expect(quads.overriddenAt != nil)
        #expect(MuscleFreshnessReadout.line(quads) == "Fatigué · 45 % · selon toi")
        #expect(MuscleFreshnessReadout.line(reading.muscles[1]) == "Récupéré · 90 %")
        #expect(MuscleFreshnessReadout.feelings.map(\.freshnessPct) == [100, 70, 50, 25])
    }

    @Test func adjustingAMuscleSetsItThenReadsAgain() async {
        let client = RecordingFreshness(answer: Data(todayPayload.utf8))
        let store = MuscleFreshnessStore(client: client, tokenProvider: { "t" })

        #expect(await store.adjust(muscle: "quads", to: 50))
        #expect(await store.adjust(muscle: "quads", to: nil))
        let set = await client.set
        #expect(set.map(\.0) == ["quads", "quads"])
        #expect(set.map(\.1) == [50, nil])
        #expect(store.reading?.muscles.first?.muscle == "quads")
    }
}
