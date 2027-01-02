import Foundation
import Testing
@testable import Sharpit

@Test func aSessionSaysTheRecordsItHolds() {
    let records = V1Records(prs: V1RecordGroups(run: [
        V1RecordCategory(key: "longest", label: "Plus longue sortie", entries: [
            V1RecordEntry(rank: 1, value: 21_400, displayValue: "21,4 km", activityId: "a1", date: .now),
        ]),
        V1RecordCategory(key: "pace", label: "Meilleure allure", entries: [
            V1RecordEntry(rank: 2, value: 250, displayValue: "4:10/km", activityId: "a1", date: .now),
        ]),
    ]))
    let wins = ActivityWinsReadout.records(of: "a1", in: records)
    #expect(wins.map(\.label) == ["Plus longue sortie"])
    #expect(ActivityWinsReadout.isFresh(wins))
    #expect(!ActivityWinsReadout.isFresh([ActivityRecordWin(label: "x", date: .now.addingTimeInterval(-30 * 86_400))]))
}

@Test func aStrengthSessionNamesItsRecords() {
    let sets = [
        V1ActivityStrengthSet(exercise: "Développé couché", sets: 4, reps: 8, durationSec: nil, weightKg: 72.5),
        V1ActivityStrengthSet(exercise: "Squat", sets: 3, reps: 8, durationSec: nil, weightKg: 80),
        V1ActivityStrengthSet(exercise: "Nouveau", sets: 3, reps: 8, durationSec: nil, weightKg: 20),
    ]
    let records = ActivityWinsReadout.strengthRecords(sets) { name in
        switch name {
        case "Développé couché": (72.5, 6)
        case "Squat": (90, 4)
        case "Nouveau": (20, 1)
        default: nil
        }
    }
    #expect(records == ["Développé couché"])
}

@Test func aRecordIsCelebratedOnceAndTheOldestAreForgottenFirst() throws {
    let name = "wins-\(UUID().uuidString)", defaults = try #require(UserDefaults(suiteName: name))
    defer { defaults.removePersistentDomain(forName: name) }
    #expect(ActivityCelebrations.claim("first", defaults: defaults))
    #expect(!ActivityCelebrations.claim("first", defaults: defaults))
    for index in 0..<199 { #expect(ActivityCelebrations.claim("a\(index)", defaults: defaults)) }
    #expect(!ActivityCelebrations.claim("first", defaults: defaults))
    #expect(ActivityCelebrations.claim("one more", defaults: defaults))
    #expect(!ActivityCelebrations.claim("a0", defaults: defaults))
    #expect(ActivityCelebrations.claim("first", defaults: defaults))
}
