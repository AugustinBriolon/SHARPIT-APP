import CoreGraphics
import Foundation
import Testing
@testable import Sharpit

private let payload = """
{"apiVersion":1,"trainingDayId":"2026-11-24","asOf":"2026-11-24T14:00:00.000Z","muscles":[
 {"muscle":"quads","freshnessPct":89,"state":"recovered","lastLoadedAt":"2026-11-22T07:00:00.000Z"},
 {"muscle":"pectorals","freshnessPct":55,"state":"fatigued","lastLoadedAt":"2026-11-23T07:00:00.000Z"},
 {"muscle":"biceps","freshnessPct":100,"state":"calibrating","lastLoadedAt":null},
 {"muscle":"upper back","freshnessPct":30,"state":"exhausted","lastLoadedAt":"2026-11-24T07:00:00.000Z"}
]}
"""

private func reading() throws -> V1MuscleFreshness {
    try JSONDecoder().decode(V1MuscleFreshness.self, from: Data(payload.utf8))
}

private struct StubFreshnessClient: MuscleFreshnessServing {
    let answer: Data
    func muscleFreshnessData(trainingDayId: String, token: String) async throws -> Data { answer }
}

struct MuscleFreshnessTests {
    @Test func theWebsReadingDecodesAndEveryMuscleIsOneTheBodyDraws() throws {
        let muscles = try reading().muscles
        #expect(muscles.count == 4)
        #expect(muscles.allSatisfy { Muscle(rawValue: $0.muscle) != nil })
    }

    @Test func theMostTiredComeFirstAndCalibratingOnesLast() throws {
        let ranked = MuscleFreshnessReadout.ranked(try reading().muscles).map(\.muscle)
        #expect(ranked == ["upper back", "pectorals", "quads", "biceps"])
        #expect(MuscleFreshnessReadout.ranked(try reading().muscles, filter: .fatigued).map(\.muscle) == ["pectorals"])
    }

    @Test func theCardLeavesOutMusclesStillCalibrating() throws {
        #expect(!MuscleFreshnessReadout.highlights(try reading().muscles).contains { $0.state == .calibrating })
    }

    @Test func theBarLightsOneStepPerFifthAndNeverNone() {
        #expect(MuscleFreshnessReadout.litSteps(0) == 1)
        #expect(MuscleFreshnessReadout.litSteps(55) == 3)
        #expect(MuscleFreshnessReadout.litSteps(100) == 5)
    }

    @Test @MainActor func theStoreReadsTheDayItIsAskedFor() async throws {
        let store = MuscleFreshnessStore(
            client: StubFreshnessClient(answer: Data(payload.utf8)),
            tokenProvider: { "token" },
            today: "2026-11-24"
        )
        await store.load()
        #expect(store.phase == .loaded)
        #expect(store.reading?.trainingDayId == "2026-11-24")
    }

    @Test func everyMuscleTheWebScoresHasAFaceAndAFrameOnTheFigure() {
        for name in ["abs", "pectorals", "biceps", "glutes", "delts", "triceps", "lats", "calves", "quads",
                     "forearms", "hamstrings", "spine", "traps", "adductors", "abductors", "upper back"] {
            let muscle = Muscle(rawValue: name)!
            let frame = MuscleFreshnessReadout.frame(of: muscle, front: MuscleFreshnessReadout.showsFront(muscle))
            #expect(frame.width > 0 && frame.width < 100, "\(name)")
        }
    }
}
