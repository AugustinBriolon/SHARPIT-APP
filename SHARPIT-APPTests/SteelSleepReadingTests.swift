import CoreGraphics
import Foundation
import Testing
@testable import Sharpit

/// The night against the athlete's own months (SHARPIT ADR-254).
@Suite("The Sommeil page's reading")
struct SteelSleepReadingTests {
    private func measure(_ key: String, last: String, low: Double = 10, high: Double = 20) throws -> V1SleepMeasure {
        try JSONDecoder().decode(V1SleepMeasure.self, from: Data(#"{"key":"\#(key)","values":[12,null,\#(last)],"usual":{"low":\#(low),"high":\#(high)}}"#.utf8))
    }

    @Test("A value is apart only past the lane, and nothing is said without one")
    func standing() throws {
        #expect(try measure("awake", last: "55").standing == .above)
        #expect(try measure("hrv", last: "20").standing == .usual)
        #expect(try measure("hrv", last: "9").standing == .below)
        #expect(try measure("hrv", last: "null").standing == nil)
        #expect(SteelSleepWords.standing(try measure("hrv", last: "9")) == "Plus basse que d’habitude")
        #expect(SteelSleepWords.standing(try measure("bedtime", last: "55")) == "Plus tard que d’habitude")
        #expect(SteelSleepWords.standing(try measure("debt", last: "133", low: 0, high: 90)) == "À rattraper")
    }

    @Test("A bedtime of the evening is read as the hour it was")
    func bedtime() {
        #expect(SteelSleepWords.says(-7, .bedtime) == "23 h 53")
        #expect(SteelSleepWords.says(80, .bedtime) == "1 h 20")
        #expect(SteelSleepWords.says(54, .hrv) == "54 ms")
    }

    @Test("Minutes gained or lost carry their sign, none does not")
    func gained() {
        #expect(SteelSleepWords.gained(64) == "+ " + SteelBodyWords.minutes(64))
        #expect(SteelSleepWords.gained(-26) == "− " + SteelBodyWords.minutes(26))
        #expect(SteelSleepWords.gained(0) == SteelBodyWords.minutes(0))
    }

    @Test("What a newer server adds is passed over, not fatal")
    func unknown() throws {
        let read = try JSONDecoder().decode(V1SleepReading.self, from: Data(#"""
        {"measures":[{"key":"snoring","values":[1],"usual":null}],"weights":[{"key":"alcohol","minutes":-40,"nights":6,"isSure":false}],"heart":null}
        """#.utf8))
        #expect(read.measures.first?.key == .unknown)
        #expect(read.weights.first?.key == .unknown)
    }

    @Test("The month is dated back from its night, holes left out")
    func points() throws {
        let points = try measure("awake", last: "55").points(until: "2026-12-31")
        #expect(points.map(\.value) == [12, 55])
        #expect(points.map { TrainingDayId.today(now: $0.date) } == ["2026-12-29", "2026-12-31"])
    }

    @Test("A night broken more than usual says so after its length; without the months, the old word stands")
    func sentence() async throws {
        var sleep = try await SteelDemoBodyDay().sleep(trainingDayId: "2026-12-31", token: "")
        #expect(SteelSleepWords.night(sleep) == ("Courte et", "agitée."))
        sleep.reading = nil
        #expect(SteelSleepWords.night(sleep) == ("", "Agitée."))
    }

    @Test("What is out of the ordinary is set apart; a debt paid back is not")
    func apart() throws {
        #expect(try measure("awake", last: "55").isApart)
        #expect(try measure("hrv", last: "9").isApart)
        #expect(try !measure("hrv", last: "15").isApart)
        #expect(try !measure("debt", last: "0", low: 5, high: 90).isApart)
        #expect(try measure("debt", last: "133", low: 0, high: 90).isApart)
    }

    @Test("A gauge stays on its rule, its usual range with it")
    func rail() throws {
        let rail = try #require(try measure("rem", last: "55").rail)
        #expect(rail.place == 1)
        #expect(rail.usual.lowerBound == 0 && rail.usual.upperBound < 1)
        #expect(try measure("rem", last: "null").rail == nil)
    }

    @Test("Every measure says what it means, whichever way it stands")
    func meaning() throws {
        for key in ["awake", "hrv", "restingHr", "rem", "deep", "bedtime", "wake", "debt"] {
            for last in ["55", "15", "1", "null"] { #expect(try !SteelSleepWords.meaning(measure(key, last: last)).isEmpty) }
        }
    }

    @Test("A panel never takes more than the room on its side")
    func panelRoom() {
        let high = CGRect(x: 0, y: 200, width: 100, height: 40), low = CGRect(x: 0, y: 700, width: 100, height: 40)
        #expect(SteelRoom.tallest(of: high, in: 852) == 852 - SteelRoom.foot - 240)
        #expect(SteelRoom.tallest(of: low, in: 852) == 700 - SteelRoom.head)
    }
}
