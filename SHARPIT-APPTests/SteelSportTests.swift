import Foundation
import Testing
@testable import Sharpit

struct SteelSportTests {
    private func detail(_ fields: String) throws -> V1ActivityDetail {
        try JSONDecoder().decode(V1ActivityDetail.self, from: Data(#"{"id":"a","date":"2026-12-25T12:15:16.000Z",\#(fields)}"#.utf8))
    }

    /// A match as the server hands it over.
    private var match: String {
        #""type":"OTHER","sport":"soccer","title":"Villevêque Football","duration":1826,"measures":{"distanceM":841.95,"avgHr":147,"maxHr":165,"maxSpeedMps":4.413,"calories":177}"#
    }

    @Test("A match is a match: its name, its sign and its own figures, never a pace")
    func aMatch() throws {
        let match = try detail(match)
        #expect(match.said.name == String(localized: "Football"))
        #expect(match.said.detail == "Villevêque")
        #expect(match.face.symbol == "figure.outdoor.soccer")
        #expect(match.distanceM == 841.95)
        #expect(SteelMeasureReading.measures(of: match, stream: nil).map(\.kind) == [.distance, .heart])
        let figures = SteelSportFigures.figures(of: match, samples: [])
        #expect(figures.map(\.value).contains("165"))
        #expect(figures.map(\.value).contains("177"))
        #expect(figures.contains { $0.name == String(localized: "km/h en pointe") })
    }

    @Test("Running counts the time spent above the threshold, a pause left out")
    func running() throws {
        let samples = try JSONDecoder().decode([V1ActivityStreamSample].self, from: Data("""
        [{"t":0,"d":0,"speed":1},{"t":10,"d":9,"speed":5},{"t":14,"d":30,"speed":6},{"t":600,"d":40,"speed":1},{"t":610,"d":50,"speed":4.5}]
        """.utf8))
        // Four seconds, then thirty at most for a sample followed by a long hole.
        #expect(SteelSportFigures.running(samples) == 34)
        #expect(SteelSportFigures.running([]) == nil)
    }

    @Test("An unknown sport, an older server and a corrected type fall back on the type")
    func fallsBack() throws {
        #expect(SteelSport.of(.other, key: "quidditch").label == V1ActivityType.other.label)
        #expect(SteelSport.of(.run, key: nil).label == V1ActivityType.run.label)
        #expect(SteelSport.of(.run, key: "soccer").label == V1ActivityType.run.label)
        let old = try detail(#""type":"RUN","title":"Villevêque Course","duration":1500"#)
        #expect(old.said.name == "Villevêque Course")
    }

    @Test("A name the athlete wrote is kept, the sport beside it")
    func ownTitle() throws {
        let match = try detail(#""type":"OTHER","sport":"padel","title":"Avec Paul","duration":3600"#)
        #expect(match.said.name == "Avec Paul")
        #expect(match.said.detail == String(localized: "Padel"))
    }

    @Test("Yoga lifts nothing, a strength session does")
    func whatLifts() throws {
        #expect(try !detail(#""type":"STRENGTH","sport":"yoga""#).isLift)
        #expect(try detail(#""type":"STRENGTH","sport":"strength_training""#).isLift)
        #expect(try detail(#""type":"STRENGTH""#).isLift)
    }
}

/// Garmin asks for its device by name beside what it measured, and never where it measured nothing.
@Test func aSessionNamesTheGarminThatRecordedIt() {
    #expect(V1ActivityDetail.credit(source: "garmin", device: "Garmin Forerunner 955") == "Garmin Forerunner 955")
    #expect(V1ActivityDetail.credit(source: "garmin+strava+apple-health", device: "fenix 8") == "Garmin fenix 8")
    #expect(V1ActivityDetail.credit(source: "both", device: nil) == "Garmin")
    #expect(V1ActivityDetail.credit(source: "strava", device: nil) == nil)
    #expect(V1ActivityDetail.credit(source: nil, device: "Garmin Edge 850") == nil)
}
