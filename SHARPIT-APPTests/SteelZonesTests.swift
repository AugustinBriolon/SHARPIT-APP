import Foundation
import simd
import Testing
@testable import Sharpit

@MainActor
struct SteelZonesTests {
    private static let now = Date(timeIntervalSince1970: 1_798_880_400) // 2 January 2027

    private func past(_ readings: [(daysAgo: Double, severity: Int)]) -> SteelZonePast {
        SteelZonePast(readings.map { .init(date: Self.now.addingTimeInterval(-$0.daysAgo * 86_400), severity: $0.severity) }, now: Self.now)
    }

    private func zone(_ id: String = "z", category: String = "PAIN", part: String = "Genou", side: String = "LEFT", severity: Int = 0) throws -> V1SensitiveZone {
        let json = #"{"bodyParts":["\#(part)"],"zones":[{"id":"\#(id)","title":"Zone","category":"\#(category)","categoryLabel":"","sideLabel":null,"affectsTraining":true,"startDate":"2026-07-01T00:00:00.000Z","strategy":"none","strategyLabel":"","strategyDetail":"","bodyPart":"\#(part)","side":"\#(side)","status":"ACTIVE","statusLabel":"Active","severity":\#(severity)}]}"#
        return try #require(JSONDecoder().decode(V1SensitiveZones.self, from: Data(json.utf8)).zones.first)
    }

    // MARK: - Through time

    @Test func theCeilingIsTheMostOfLateAndSinceWhenItHolds() throws {
        let ceiling = try #require(past([(200, 6), (180, 2), (60, 1), (30, 2), (3, 0)]).ceiling)
        #expect(ceiling.most == 2)
        #expect(ceiling.since == Self.now.addingTimeInterval(-180 * 86_400))
    }

    @Test func nothingIsConcludedFromTooLittle() {
        #expect(past([(3, 0), (1, 0)]).ceiling == nil, "Two readings say nothing")
        #expect(past([(5, 4), (3, 2), (2, 1), (1, 0)]).ceiling == nil, "Nor do a few days")
        #expect(past([(0.5, 1), (0.1, 0)]).span == nil)
        #expect(past([(3, 2)]).span == nil)
    }

    @Test func atMostSixMonthsAreDrawn() throws {
        #expect(try #require(past([(400, 3), (1, 0)]).span).lowerBound == Self.now.addingTimeInterval(-183 * 86_400))
        #expect(try #require(past([(40, 3), (1, 0)]).span).lowerBound == Self.now.addingTimeInterval(-40 * 86_400))
    }

    @Test func theStringIsStillWhereItDidNotHurtAndHumsWhereItDid() {
        let size = CGSize(width: 300, height: 100)
        func widest(_ past: SteelZonePast, _ range: ClosedRange<CGFloat>) -> CGFloat { SteelZoneString.wave(past, in: size).filter { range.contains($0.x) }.map { abs($0.y - 50) }.max() ?? -1 }
        #expect(widest(past([(100, 0), (50, 0), (0, 0)]), 0...300) == 0)
        let felt = past([(100, 0), (50, 3), (0, 0)])
        #expect(widest(felt, 0...90) < 0.1 && widest(felt, 210...300) < 0.1)
        #expect(widest(felt, 140...160) > 20)
        #expect(widest(past([(100, 0), (50, 10), (0, 0)]), 0...300) <= 46, "It never leaves its frame")
    }

    // MARK: - Words and light

    @Test func aPostureIsNeverAPain() throws {
        let posture = try zone(category: "POSTURE", severity: 5)
        #expect(SteelZoneLight(posture) == .trait)
        #expect(!SteelZoneWords.state(posture).contains("5"))
        #expect(SteelZoneLight(try zone(severity: 3)) == .felt(3))
        #expect(SteelZoneLight(try zone()) == .calm)
    }

    @Test func santeNamesWhatIsFollowedEvenWhenNothingHurts() throws {
        let posture = { (id: String) in try self.zone(id, category: "POSTURE", severity: 5) }
        let followed = SteelFollowed([try posture("a"), try posture("b"), try zone("quiet")])
        #expect(followed.pains.map(\.id) == ["quiet"])
        #expect(followed.traits?.contains("2") == true)
        #expect(SteelFollowed([try posture("a")]).traits == "Zone", "One alone is named")
        #expect(SteelFollowed([]).traits == nil)
    }

    @Test func onlyTheFirstSentenceOfAVerdictIsSaid() {
        #expect(SteelZoneWords.first("Très courant. Rien à corriger.") == "Très courant.")
        #expect(SteelZoneWords.first("Une seule phrase.") == "Une seule phrase.")
    }

    // MARK: - Pinned on the body

    @Test func namesNeverTouchAndStayBesideTheBody() {
        let placed = SteelPinnedBody.spread([100, 110, 430, 435], in: 440)
        #expect(zip(placed, placed.dropFirst()).allSatisfy { $1 - $0 >= SteelPinnedBody.gap })
        #expect(placed.allSatisfy { (SteelPinnedBody.gap / 2...440 - SteelPinnedBody.gap / 2).contains($0) })
        #expect(SteelPinnedBody.spread([100, 300], in: 440) == [100, 300], "Names with room do not move")
    }

    @Test func aNameStandsOnTheSideItsPlaceIsSeenOn() throws {
        let mesh = try #require(SteelHumanMesh.of(.man)), size = CGSize(width: 354, height: 440)
        let pins = SteelPinnedBody.pins([try zone("left"), try zone("right", side: "RIGHT"), try zone("back", part: "Ischio")], on: mesh, in: size)
        #expect(pins.count == 3)
        #expect(pins.first { $0.id == "left" }?.isLeft == false && pins.first { $0.id == "right" }?.isLeft == true)
        #expect(pins.first { $0.id == "back" }?.isBehind == true && pins.first { $0.id == "left" }?.isBehind == false)
    }

    @Test func aPlaceIsSeenWhereAFingerWouldTouchIt() throws {
        let mesh = try #require(SteelHumanMesh.of(.man)), size = CGSize(width: 354, height: 440), knee = SteelBodySpot(part: "Genou", side: "LEFT").place(on: mesh)
        let seen = SteelHumanMesh.seen(knee, in: size, turned: 0.3).at
        let point = try #require(mesh.point(at: seen, in: size, turned: 0.3))
        #expect(simd_distance(mesh.place(point), knee) < 0.06)
        let zoom = SteelHumanMesh.zoom(on: [knee], by: 2.3, in: size, turned: 0.3), middle = SteelHumanMesh.seen(knee, in: size, turned: 0.3, zoom: zoom).at
        #expect(abs(middle.x - 177) < 1 && abs(middle.y - 220) < 1)
    }
}
