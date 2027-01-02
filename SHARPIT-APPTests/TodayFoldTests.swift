import Foundation
import Testing
@testable import Sharpit

@Test func foldKeepsOnlyOvernightGauges() throws {
    let response = try JSONDecoder().decode(V1TodayResponse.self, from: fixtureData("full.json"))
    let fold = TodayFoldMapper.map(response)
    let keys = fold.gauges.map(\OvernightGaugeModel.key)
    #expect(keys == [V1TodaySignalKey.sleep, V1TodaySignalKey.recovery])
}

@Test func foldMapsPlateTrustFields() throws {
    let response = try JSONDecoder().decode(V1TodayResponse.self, from: fixtureData("full.json"))
    let fold = TodayFoldMapper.map(response)
    #expect(fold.plate.statusLabel == "FEU VERT")
    #expect(fold.plate.actionLine == "Entraîne-toi — légèrement")
    #expect(fold.plate.packTier == V1TodayPackTier.partial)
    #expect(fold.sessions.first?.sport == "Course")
    #expect(fold.sessions.first?.priority == true)
}

// MARK: - Consistency

@Test func foldCarriesConsistencyFromThePayload() throws {
    let response = try JSONDecoder().decode(V1TodayResponse.self, from: fixtureData("full.json"))
    let fold = TodayFoldMapper.map(response)

    let consistency = try #require(fold.consistency)
    #expect(consistency.days.count == 8)
    #expect(consistency.thisWeekSessionCount == 2)
    #expect(consistency.days.filter(\.isToday).count == 1)
}

@Test func consistencyDaysAreUniquelyIdentified() throws {
    let response = try JSONDecoder().decode(V1TodayResponse.self, from: fixtureData("full.json"))
    let consistency = try #require(response.consistency)

    #expect(Set(consistency.days.map(\.id)).count == consistency.days.count)
}

@Test func aPayloadWithoutConsistencyStillDecodes() throws {
    // Snapshots cached before the field existed must not fail to decode — the strip is
    // simply absent for them.
    let data = try fixtureData("full.json")
    var json = try #require(
        try JSONSerialization.jsonObject(with: data) as? [String: Any]
    )
    json.removeValue(forKey: "consistency")
    let stripped = try JSONSerialization.data(withJSONObject: json)

    let response = try JSONDecoder().decode(V1TodayResponse.self, from: stripped)
    #expect(response.consistency == nil)
    #expect(TodayFoldMapper.map(response).consistency == nil)
}

// MARK: - Brick group

/// A done brick's `id` is its first activity, so the fold keeps the group for its evaluation.
@Test func foldCarriesABrickLinesGroup() throws {
    var response = try JSONDecoder().decode(V1TodayResponse.self, from: fixtureData("full.json"))
    response.sessions = [
        V1TodaySession(
            id: "act-bike", kind: .done, title: "Brick · Vélo → Course", subtitle: nil, metrics: [],
            brickLegs: [
                V1TodayBrickLeg(id: "leg-bike", type: "BIKE", title: "Vélo"),
                V1TodayBrickLeg(id: "leg-run", type: "RUN", title: "Course"),
            ],
            brickGroupId: "brick-1"
        ),
    ]

    #expect(TodayFoldMapper.map(response).sessions.first?.brickGroupId == "brick-1")
}
