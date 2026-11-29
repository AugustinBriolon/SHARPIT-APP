import Foundation
import Testing
import UIKit
@testable import Sharpit

private func session(_ json: String) throws -> V1PlannedSessionItem {
    try JSONDecoder().decode(V1PlannedSessionItem.self, from: Data(json.utf8))
}

/// The server's `environmentContext`, as `resolvePlannedSessionContext` stores it.
private let hotWetContext = #"""
"environmentContext":{"intention":{"exposure":"OUTDOOR"},"environment":{"thermalStressLevel":"HIGH"},
"advisories":[
  {"kind":"REDUCE_INTENSITY","priority":1,"headlineCode":"h","rationaleCode":"r","confidence":0.8},
  {"kind":"RAIN_RISK","priority":2,"headlineCode":"h","rationaleCode":"r","confidence":0.7},
  {"kind":"PROCEED","priority":10,"headlineCode":"h","rationaleCode":"r","confidence":0.7},
  {"kind":"SOMETHING_NEW","priority":11,"headlineCode":"h","rationaleCode":"r","confidence":0.5}
],"preparation":[]}
"""#

@Test func aPlannedSessionReadsWhatTheForecastAsksInTheServersOrder() throws {
    let item = try session(#"{"id":"s1","date":"2026-11-27T00:00:00.000Z","#  + hotWetContext + "}")
    #expect(item.conditions?.advisories == [.reduceIntensity, .rainRisk])
}

@Test func aSessionTheServerHasNotReadYetHasNoConditions() throws {
    #expect(try session(#"{"id":"s1","date":"2026-11-27T00:00:00.000Z"}"#).conditions == nil)
    #expect(try session(#"{"id":"s1","date":"2026-11-27T00:00:00.000Z","environmentContext":null}"#).conditions == nil)
    // A shape the app does not know never costs the session itself.
    #expect(try session(#"{"id":"s1","date":"2026-11-27T00:00:00.000Z","environmentContext":{"advisories":7}}"#)
        .conditions?.advisories == [])
}

@Test func onlyASessionStillToDoShowsItsForecast() {
    let now = Date(timeIntervalSince1970: 1_795_694_400) // 2026-11-26, noon UTC
    let conditions = V1SessionConditions(advisories: [.hydration])
    let ahead = V1PlannedSessionItem(id: "a", date: now.addingTimeInterval(86_400), conditions: conditions)
    let today = V1PlannedSessionItem(id: "t", date: now, conditions: conditions)
    let past = V1PlannedSessionItem(id: "p", date: now.addingTimeInterval(-86_400), conditions: conditions)
    let done = V1PlannedSessionItem(id: "d", date: now, completed: true, conditions: conditions)

    #expect(PlannedSessionPreview.conditions(of: ahead, now: now) == [.hydration])
    #expect(PlannedSessionPreview.conditions(of: today, now: now) == [.hydration])
    #expect(PlannedSessionPreview.conditions(of: past, now: now).isEmpty)
    #expect(PlannedSessionPreview.conditions(of: done, now: now).isEmpty)
}

@Test func aMovedSessionDropsAForecastWrittenForAnotherDay() {
    let day = Date(timeIntervalSince1970: 1_795_694_400)
    let item = V1PlannedSessionItem(id: "s", date: day, type: "RUN", conditions: V1SessionConditions(advisories: [.rainRisk]))
    var draft = PlannedSessionDraft(session: item)
    #expect(item.applying(draft).conditions == item.conditions)
    draft.day = day.addingTimeInterval(2 * 86_400)
    #expect(item.applying(draft).conditions == nil)
}

@Test func everyAdvisorySaysWhatToDoAndWhy() {
    for advisory in V1SessionAdvisory.allCases {
        #expect(!advisory.headline.isEmpty)
        #expect(!advisory.rationale.isEmpty)
        #expect(advisory.emoji.unicodeScalars.contains { $0.properties.isEmoji && $0.value > 0x238C }, "\(advisory) has no emoji")
    }
}

@Test func aSessionReadsTheForecastsFiguresAndSaysTheRain() throws {
    let item = try session(#"""
    {"id":"s1","date":"2026-11-27T00:00:00.000Z","environmentContext":{"advisories":[],
     "weather":{"maxPrecipitationMm":0.6,"minTemperatureC":3.6,"maxWindMps":4.2,"maxTemperatureC":5.2,
     "totalPrecipitationMm":1.4,"maxPrecipitationProbabilityPct":70}}}
    """#)
    let weather = try #require(item.conditions?.weather)
    #expect(SessionWeatherReadout.temperature(weather) == "4–5 °C")
    #expect(SessionWeatherReadout.rain(weather)?.hasPrefix("70 % · 1") == true)
    #expect(SessionWeatherReadout.figures(weather).map(\.label) == ["Temp.", "Pluie", "Vent"])
}

@Test func aDryWindowSaysNoRainAndAnOlderContextNoFigures() throws {
    #expect(SessionWeatherReadout.rain(V1SessionWeather(minTemperatureC: 4, totalPrecipitationMm: 0, maxPrecipitationProbabilityPct: 0)) == nil)
    let older = try session(#"{"id":"s1","date":"2026-11-27T00:00:00.000Z","environmentContext":{"advisories":[],"weather":{"maxPrecipitationMm":null,"minTemperatureC":null,"maxWindMps":null}}}"#)
    #expect(older.conditions?.weather == nil)
}

@Test func aRecalibratedSessionSaysWhatChangedAndWhen() throws {
    let item = try session(#"""
    {"id":"s1","date":"2026-11-27T00:00:00.000Z","change":{"kind":"MORNING_RECALIBRATION",
     "at":"2026-11-27T07:40:00.000Z","direction":"UP","summary":"Endurance 45 min → Tempo 40 min","why":"VFC haute",
     "from":{"intensity":"ENDURANCE","durationMin":45,"load":41,"description":null},
     "to":{"intensity":"TEMPO","durationMin":40,"load":null,"description":null}}}
    """#)
    let change = try #require(item.change)
    #expect(change.direction == .up)
    let rows = SessionChangeReadout.rows(change)
    #expect(rows.map(\.label) == ["Intensité", "Durée", "Charge"])
    #expect(rows[0].before == "Endurance" && rows[0].after == "Tempo")
    #expect(rows[2].after == "—")
    #expect(PlannedSessionPreview(session: item).change == change)
    // An unreadable change never costs the session.
    #expect(try session(#"{"id":"s1","date":"2026-11-27T00:00:00.000Z","change":{"at":"nope"}}"#).change == nil)
}

@Test func aChangeIsDatedInWords() {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "UTC")!
    let now = Date(timeIntervalSince1970: 1_795_694_400) // 2026-11-26, noon UTC
    #expect(SessionChangeReadout.when(now.addingTimeInterval(-4 * 3600), now: now, calendar: calendar) == "Modifiée ce matin")
    #expect(SessionChangeReadout.when(now.addingTimeInterval(-86_400), now: now, calendar: calendar) == "Modifiée hier")
}
