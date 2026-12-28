import Foundation
import Testing
@testable import Sharpit

private func listed(_ id: String, _ type: String, daysAgo: Int, duration: Int, distance: Int?, volume: Double? = nil) throws -> V1ActivityListItem {
    let date = Date(timeIntervalSince1970: 1_795_694_400 - Double(daysAgo) * 86_400).ISO8601Format()
    let key = type == "BIKE" ? "bikeMetrics" : "runMetrics"
    let distanceField = distance.map { #","\#(key)":{"distanceM":\#($0)}"# } ?? ""
    var item = try JSONDecoder().decode(V1ActivityListItem.self, from: Data(#"{"id":"\#(id)","type":"\#(type)","date":"\#(date)","duration":\#(duration)\#(distanceField)}"#.utf8))
    item.strengthVolumeKg = volume
    return item
}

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

@Test func aRunComparesItsPaceWithTheLastRun() throws {
    let list = [
        try listed("old", "RUN", daysAgo: 9, duration: 3_000, distance: 10_000),
        try listed("ride", "BIKE", daysAgo: 2, duration: 3_600, distance: 30_000),
        try listed("last", "RUN", daysAgo: 4, duration: 3_000, distance: 10_000),
    ]
    let now = Date(timeIntervalSince1970: 1_795_694_400)
    let previous = ActivityWinsReadout.previous(of: "today", type: .run, date: now, in: list)
    #expect(previous?.id == "last")
    let faster = ActivityWinsReadout.progress(type: .run, duration: 2_940, distanceM: 10_000, volumeKg: nil, previous: previous)
    #expect(faster?.isBetter == true)
    #expect(faster?.text.hasPrefix("↑ 6 s/km plus vite") == true)
    #expect(ActivityWinsReadout.progress(type: .run, duration: 3_005, distanceM: 10_000, volumeKg: nil, previous: previous) == nil)
}

@Test func aStrengthSessionComparesItsVolumeAndNamesItsRecords() throws {
    let previous = try listed("last", "STRENGTH", daysAgo: 3, duration: 3_000, distance: nil, volume: 4_000)
    let more = ActivityWinsReadout.progress(type: .strength, duration: 3_000, distanceM: nil, volumeKg: 4_600, previous: previous)
    #expect(more?.text.hasPrefix("↑ +15 % de volume") == true)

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
