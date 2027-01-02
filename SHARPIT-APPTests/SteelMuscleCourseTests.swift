import Foundation
import Testing
@testable import Sharpit

/// The athlete's own 2 January 2027: strength on Thursday, a ride on Friday, a tempo run planned at 11:15.
struct SteelMuscleCourseTests {
    private func course(planned: Bool = true, quads: [Int] = [90, 93, 66, 70, 78, 66, 71, 76, 78, 47, 61, 77, 83, 87]) throws -> SteelMuscleCourse {
        let times = ["2026-12-31T00:00:00.000Z", "2026-12-31T17:51:59.999Z", "2026-12-31T17:52:00.000Z", "2027-01-01T00:00:00.000Z", "2027-01-01T16:14:59.999Z", "2027-01-01T16:15:00.000Z", "2027-01-02T00:00:00.000Z",
                     "2027-01-02T08:00:00.000Z", "2027-01-02T11:14:59.999Z", "2027-01-02T11:15:00.000Z", "2027-01-03T00:00:00.000Z", "2027-01-04T00:00:00.000Z", "2027-01-04T12:00:00.000Z", "2027-01-05T00:00:00.000Z"]
        let run = #",{"id":"r","type":"RUN","title":"Tempo","at":"2027-01-02T11:15:00.000Z","isPlanned":true,"doses":{"quads":3.07,"calves":3.58}}"#
        let json = """
        {"now":"2027-01-02T08:00:00.000Z","times":[\(times.map { "\"\($0)\"" }.joined(separator: ","))],
         "freshness":{"quads":[\(quads.map(String.init).joined(separator: ","))],"delts":[85,92,65,72,84,84,88,91,92,92,95,98,98,99]},
         "sessions":[{"id":"s","type":"STRENGTH","at":"2026-12-31T17:52:00.000Z","isPlanned":false,"doses":{"quads":2.8,"delts":2.8}},
                     {"id":"b","type":"BIKE","at":"2027-01-01T16:15:00.000Z","isPlanned":false,"doses":{"quads":1.4}}\(planned ? run : "")],
         "halfLifeHours":{"quads":30,"delts":20}}
        """
        return try #require(SteelMuscleCourse(JSONDecoder().decode(V1MuscleTimeline.self, from: Data(json.utf8))))
    }

    private func at(_ iso: String) throws -> Date { try Date("\(iso):00Z", strategy: .iso8601) }

    @Test func aMomentIsReadBetweenTheTwoAroundIt() throws {
        let course = try course()
        #expect(course.percent("quads", at: course.now) == 76)
        #expect(course.percent("quads", at: try at("2027-01-02T11:15")) == 47)
        #expect(course.percent("quads", at: try at("2027-01-03T12:00")) == 69)
        #expect(course.percent("biceps", at: course.now) == nil)
        #expect(course.lead == "quads")
    }

    /// Ready tonight without the run, Monday with it: the plan is what makes the forecast true.
    @Test func readyMeansReadyForGood() throws {
        let course = try course()
        #expect(course.readyMoment("quads", after: course.now) == (try at("2027-01-04T12:00")))
        #expect(course.readyMoment("delts", after: course.now) == course.now)
        #expect(try self.course(quads: Array(repeating: 50, count: 14)).readyMoment("quads", after: course.now) == nil)
    }

    @Test func aFatigueIsSharedByWhatIsLeftOfEachSession() throws {
        let course = try course(), now = course.sources(of: "quads", at: course.now)
        #expect(now.map { $0.session?.id } == ["s", "b"] && abs(now.reduce(0) { $0 + $1.share } - 1) < 0.001)
        #expect(course.sources(of: "quads", at: try at("2027-01-02T12:00")).first?.session?.id == "r")
        #expect(course.sources(of: "biceps", at: course.now).isEmpty)
    }

    @Test func thePageSaysWhatIsAboutToHappen() throws {
        let course = try course(), rested = try self.course(planned: false)
        #expect(SteelMuscleWords.said(of: ["quads"], in: course, at: course.now) == ("Encore un peu pour tes cuisses.", "Ta course de 11:15 va recharger tes mollets et tes cuisses."))
        #expect(SteelMuscleWords.said(of: ["quads"], in: rested, at: course.now).note == "En forme lundi après-midi.")
        #expect(SteelMuscleWords.said(of: [], in: rested, at: course.now) == ("Tous tes muscles sont prêts.", "Rien ne te retient."))
    }

    @Test func thePastAndTheFutureAreSaidAsSuch() throws {
        let course = try course(), rested = try self.course(planned: false), monday = try at("2027-01-04T13:00")
        #expect(SteelMuscleWords.said(of: ["quads", "delts"], in: course, at: try at("2026-12-31T19:00")) == ("Jeudi soir, après ta force.", "Il fallait ménager tes cuisses et tes épaules."))
        #expect(SteelMuscleWords.said(of: [], in: course, at: monday) == ("Lundi après-midi, tout est prêt.", "En comptant ta course de 11:15."))
        #expect(SteelMuscleWords.said(of: [], in: rested, at: monday).note == "Si tu te reposes d’ici là.")
        #expect(SteelMuscleWords.moment(try at("2027-01-03T09:00"), from: course.now) == "demain matin")
        #expect(SteelMuscleWords.moment(try at("2027-01-02T20:00"), from: course.now) == "ce soir")
    }

    /// Ready now and about to be loaded: it says so, not a day further on.
    @Test func aReadyMuscleSaysWhatIsAboutToTireIt() throws {
        let course = try course(quads: [90, 93, 66, 70, 78, 66, 80, 83, 84, 53, 64, 79, 84, 88])
        #expect(SteelMuscleWords.ready(["quads"], in: course, after: course.now) == "En forme, avant ta course de 11:15.")
        #expect(SteelMuscleWords.ready(["delts"], in: course, after: course.now) == "En forme.")
        #expect(SteelMuscleWords.ready(["quads"], in: course, after: try at("2027-01-02T12:00")) == "En forme lundi après-midi.")
    }

    @Test func placesAreSaidAsTheyAreKnown() {
        #expect(SteelMuscleWords.places(["quads", "hamstrings"]) == "tes cuisses")
        #expect(SteelMuscleWords.places(["quads", "glutes", "calves"]) == "tes jambes")
        #expect(SteelMuscleWords.places(["quads", "delts", "calves"]) == nil && SteelMuscleWords.places([]) == nil)
    }

    @Test func aServerWithoutForecastStillReads() throws {
        let read = try JSONDecoder().decode(V1MuscleFreshness.self, from: Data(#"{"trainingDayId":"2027-01-02","muscles":[]}"#.utf8))
        #expect(SteelMuscleCourse(read.timeline) == nil)
    }
}
