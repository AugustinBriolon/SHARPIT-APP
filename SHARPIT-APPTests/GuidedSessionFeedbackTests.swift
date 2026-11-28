import Foundation
import Testing
@testable import Sharpit

private func temporaryDisk() -> ActivityDiskCache {
    ActivityDiskCache(directory: FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory))
}

private func exercise(_ name: String, on date: String) -> V1StrengthExercise {
    V1StrengthExercise(name: name, last: .init(date: date, sets: 3, reps: 8, weightKg: nil, durationSec: nil))
}

@Test func theAthletesExercisesAreOneLineEachMostRecentFirst() {
    let library = [
        exercise("Squat", on: "2026-11-01"),
        exercise("Dips lestés", on: "2026-11-20"),
        exercise("dips  lestés", on: "2026-10-02"),
        exercise("Tractions", on: "2026-11-25"),
    ]
    let own = ExercisePickerReadout.ownExercises(library)
    #expect(own.map(\.name) == ["Tractions", "Dips lestés", "Squat"])
    #expect(Set(own.map(\.id)).count == own.count)
    #expect(ExercisePickerReadout.results(query: "", library: library).own.count == 3)
}

@Test @MainActor func recordsOpenOnTheLastAnswerKeptOnTheIPhone() throws {
    let disk = temporaryDisk()
    let json = #"{ "prs": { "run": [], "bike": [], "swim": [] }, "powerCurve": [], "runBests": [], "streamsAnalyzed": 3, "totalActivities": 12, "generatedAt": null }"#
    disk.write(Data(json.utf8), .listRead, id: RecordsClient.storedKey)
    let store = RecordsStore(client: RecordsClient(disk: disk)) { "token" }
    #expect(store.records?.totalActivities == 12)
    #expect(RecordsStore(client: RecordsClient(disk: temporaryDisk())) { "token" }.records == nil)
}

@Test @MainActor func theExerciseLibraryOpensOnTheListKeptOnTheIPhone() {
    let disk = temporaryDisk()
    let json = #"{ "exercises": [ { "name": "Squat", "sessions": 4, "athleteNote": "Talons au sol", "last": { "date": "2026-11-20", "sets": 4, "reps": 8 }, "best": {} } ] }"#
    disk.write(Data(json.utf8), .listRead, id: StrengthExerciseClient.storedKey)
    let store = StrengthLibraryStore(client: StrengthExerciseClient(disk: disk))
    #expect(store.exercises.map(\.name) == ["Squat"])
    #expect(store.athleteNote(of: "squat") == "Talons au sol")
}

@Test func theSessionSheetLetsGoOnlyFromItsHeaderAndPastTheThreshold() {
    #expect(GuidedWorkoutSheetDrag.startsOnHeader(40))
    #expect(!GuidedWorkoutSheetDrag.startsOnHeader(300))
    #expect(GuidedWorkoutSheetDrag.minimizes(translation: 160, predicted: 160))
    #expect(GuidedWorkoutSheetDrag.minimizes(translation: 60, predicted: 400))
    #expect(!GuidedWorkoutSheetDrag.minimizes(translation: 60, predicted: 120))
}

@Test func aLiveActivityWithNoSessionBehindItIsEndedAtLaunch() {
    #expect(GuidedStrengthRestLiveActivityController.shouldEndOrphans(sessionIsActive: false, tracked: false))
    #expect(!GuidedStrengthRestLiveActivityController.shouldEndOrphans(sessionIsActive: true, tracked: false))
    #expect(!GuidedStrengthRestLiveActivityController.shouldEndOrphans(sessionIsActive: false, tracked: true))
}
