import Foundation
import Testing
@testable import Sharpit

/// The server holds a session's start as the clock on the wall, written in UTC (`docs/adr/0119`).
@Suite("The hour of a session")
struct SessionStartTests {
    private let paris = TimeZone(identifier: "Europe/Paris")!

    @Test func aStartIsReadAtTheHourItWasDone() throws {
        for (stored, instant) in [("2026-12-31T17:52:03.539Z", "2026-12-31T16:52:03.539Z"), ("2026-07-07T09:00:00.000Z", "2026-07-07T07:00:00.000Z"), ("2026-10-25T01:30:00.000Z", "2026-10-24T23:30:00.000Z"), ("2026-10-25T04:30:00.000Z", "2026-10-25T03:30:00.000Z")] {
            let read = try #require(APIDate.sessionStart(stored, in: paris))
            #expect(read == APIDate.instant(instant))
            #expect(APIDate.wallClock(read, in: paris) == stored)
        }
        #expect(APIDate.sessionStart("Tuesday") == nil)
    }

    @Test func aStartIsSentWithItsOffset() throws {
        let start = try #require(APIDate.instant("2026-12-31T16:52:03.539Z"))
        #expect(APIDate.withOffset(start, in: paris) == "2026-12-31T17:52:03.539+01:00")
        #expect(APIDate.instant(APIDate.withOffset(start, in: paris)) == start)
    }

    @Test func aSessionKeepsItsHourThroughACorrection() throws {
        let detail = try JSONDecoder().decode(V1ActivityDetail.self, from: Data(#"{"id":"a","type":"STRENGTH","date":"2026-12-31T17:52:00.000Z","duration":3480}"#.utf8))
        #expect(SteelMomentLines.hour(of: detail.date) == "17 h 52")
        let original = ActivityDraft(detail: detail)
        #expect(original.changes(from: original)["date"] == nil)
        var moved = original
        moved.date = original.date.addingTimeInterval(600)
        #expect(moved.changes(from: original)["date"] == .string(APIDate.withOffset(moved.date)))
        #expect(moved.changes(from: original)["date"]?.string?.hasPrefix("2026-12-31T18:02:00") == true)
    }
}
