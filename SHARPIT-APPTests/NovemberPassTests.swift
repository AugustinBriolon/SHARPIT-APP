import Foundation
import Testing
@testable import Sharpit

@Test func aCodeKeepsItsDigitsOnlyAndStopsAtSix() {
    #expect(SharpitOTPReadout.sanitized("12a3") == "123")
    #expect(SharpitOTPReadout.sanitized("123 456") == "123456")
    #expect(SharpitOTPReadout.sanitized("Code : 1234567") == "123456")
    #expect(SharpitOTPReadout.sanitized("١٢٣") == "")
}

@Test func aCodeIsCompleteAtSixDigitsOnly() {
    #expect(!SharpitOTPReadout.isComplete("12345"))
    #expect(SharpitOTPReadout.isComplete("123456"))
    #expect(!SharpitOTPReadout.isComplete("12345a"))
}

@Test func aStrengthStepOpensOnlyWhenItNamesAKnownExercise() {
    #expect(PlannedExerciseLink.opens(V1PlannedSessionStep(key: "s0", label: "Développé couché", detail: "4 × 8")))
    #expect(!PlannedExerciseLink.opens(V1PlannedSessionStep(key: "s1", label: "Échauffement", detail: "15 min")))
}

@Test func everyJournalSignalHasItsOwnEmoji() {
    for trackable in JournalCatalogue.all {
        #expect(trackable.emoji.unicodeScalars.contains { $0.properties.isEmoji && $0.value > 0x238C }, "\(trackable.id)")
    }
    #expect(JournalCatalogue.emoji(forAuto: "unknown_signal") == "📈")
}

@Test func aWellnessFaceFollowsTheWayTheQuestionRuns() {
    #expect(WellnessDimension.mood.emoji(for: .init(rawValue: 5)!) == "😄")
    #expect(WellnessDimension.stress.emoji(for: .init(rawValue: 5)!) == "😫")
}

@Test func aZoneTakesItsShareOfTheTimeSpentInAll() {
    let zones = [
        V1ActivityAnalysis.Zone(id: "z1", label: "Récup", shortLabel: "Z1", seconds: 300, percent: 25),
        V1ActivityAnalysis.Zone(id: "z2", label: "Endurance", shortLabel: "Z2", seconds: 900, percent: 76),
    ]
    #expect(ActivityZoneReadout.fraction(zones[0], of: zones) == 0.25)
    #expect(ActivityZoneReadout.dominant(zones)?.id == "z2")
}

@Test func theLoadMarkerSitsOnATrackOfTwoAndAHalfUsualDays() {
    #expect(LoadImpactReadout.position(1) == 0.4)
    #expect(LoadImpactReadout.position(4) == 1)
    #expect(LoadImpactReadout.word(.veryHigh) == "Très forte")
}

@Test @MainActor func musclesSplitByVolumeOrBySetsWithoutALoad() {
    let loaded = [
        V1ActivityStrengthSet(exercise: "a", sets: 4, reps: 10, durationSec: nil, weightKg: 75),
        V1ActivityStrengthSet(exercise: "b", sets: 3, reps: 10, durationSec: nil, weightKg: 25),
    ]
    let byName: @MainActor @Sendable (V1ActivityStrengthSet) -> Muscle? = { $0.exercise == "a" ? .pectorals : .triceps }
    let volume = MuscleSplitReadout.split(loaded, muscleOf: byName)
    #expect(volume.unit == .volume)
    #expect(volume.slices.map(\.muscle) == [.pectorals, .triceps])
    #expect(volume.slices[0].share == 0.8)

    let bodyweight = [loaded[0], V1ActivityStrengthSet(exercise: "b", sets: 4, reps: 12, durationSec: nil, weightKg: nil)]
    let sets = MuscleSplitReadout.split(bodyweight, muscleOf: byName)
    #expect(sets.unit == .sets)
    #expect(sets.slices[0].share == 0.5)
}

@Test func aLoadImpactIsReadFromTheDetail() throws {
    let detail = try JSONDecoder().decode(V1ActivityDetail.self, from: Data(#"{"id":"x","type":"RUN","date":"2026-11-12T07:30:00Z","load":72,"loadImpact":{"ratio":1.4,"ctl":51,"band":"HIGH"}}"#.utf8))
    #expect(detail.loadImpact?.band == .high)
    #expect(detail.withSubjective(rpe: 6, feeling: nil).loadImpact == detail.loadImpact)
}
