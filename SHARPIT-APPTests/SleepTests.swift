import Foundation
import Testing
@testable import Sharpit

private let sleepJSON = """
{
  "apiVersion": 1, "trainingDayId": "2026-09-21", "nightStatus": "present", "empty": null,
  "score": 82, "adequacy": { "key": "ADEQUATE", "label": "Sommeil suffisant" },
  "durationMin": 452, "targetMin": 480, "targetDeltaMin": -28, "delta7dMin": 18,
  "stages": { "deepMin": 80, "remMin": 110, "lightMin": 240, "awakeMin": 22 },
  "bedtimeMin": 1390, "wakeMin": 422,
  "breakdown": { "durationScore": 88, "architectureScore": 74.5, "restorativeRatio": 0.42 },
  "averages": { "score": 76, "durationMin": 434.4, "deepPct": 17.2, "remPct": 23, "nights": 7 },
  "regularityMin": 35.4, "recommendedBedtimeMin": 1350, "recommendedDurationMin": 495,
  "debt7Min": 96, "debt14Min": 150, "recoveryNote": null,
  "history": [{ "date": "2026-09-20", "minutes": null }, { "date": "2026-09-21", "minutes": 452 }],
  "insights": [{ "tone": "moderate", "title": "Dette légère", "detail": "Couche-toi plus tôt." }],
  "confidencePct": 74
}
"""

private func decodedSleep(_ json: String = sleepJSON) throws -> V1SleepResponse {
    try JSONDecoder().decode(V1SleepResponse.self, from: Data(json.utf8))
}

// MARK: - Contract

/// Averages and regularity are computed server-side and may arrive fractional; one such
/// value must not fail the whole night.
@Test func sleepDecodesFractionalMeasures() throws {
    let sleep = try decodedSleep()
    #expect(sleep.regularityMin == 35.4)
    #expect(sleep.averages.durationMin == 434.4)
    #expect(sleep.adequacy.key == .adequate)
    #expect(sleep.history.count == 2)
    #expect(sleep.insights.first?.tone == .moderate)
}

@Test func anUnknownAdequacyOrToneDegradesInsteadOfFailing() throws {
    let json = sleepJSON
        .replacingOccurrences(of: "\"ADEQUATE\"", with: "\"SOMETHING_NEW\"")
        .replacingOccurrences(of: "\"moderate\"", with: "\"sparkly\"")
    let sleep = try decodedSleep(json)
    #expect(sleep.adequacy.key == .unknown)
    #expect(sleep.insights.first?.tone == .neutral)
}

// MARK: - Readout

@Test func bedtimesPastMidnightWrapOnTheClock() {
    #expect(SleepReadout.clock(1390) == "23:10")
    #expect(SleepReadout.clock(1470) == "00:30")
    #expect(SleepReadout.clock(422) == "07:02")
}

// MARK: - Picking another day

@Test func theNightsCourseComesFromTheSourceThatRecordedTheMostSleep() {
    let start = Date(timeIntervalSince1970: 0)
    func sample(_ stage: HealthSleepSample.Stage, _ minutes: Double, _ source: String) -> HealthSleepSample {
        HealthSleepSample(start: start, end: start.addingTimeInterval(minutes * 60), stage: stage, source: source)
    }
    let watch = [sample(.deep, 90, "Watch"), sample(.awake, 30, "Watch")]
    let phone = [sample(.asleep, 60, "iPhone")]
    #expect(HealthSleepSample.fromDominantSource(phone + watch) == watch)
    #expect(HealthSleepSample.fromDominantSource([sample(.awake, 20, "Watch")]).isEmpty)
}

// MARK: - Estimated course

@Test func anEstimatedNightKeepsEveryTotalAndRunsFromBedToWake() throws {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "Europe/Paris")!
    let day = try #require(calendar.date(from: DateComponents(year: 2026, month: 12, day: 17, hour: 12)))
    let stages = V1SleepStages(deepMin: 90, remMin: 110, lightMin: 220, awakeMin: 20)
    // 23:10 → 06:30: 440 min, the totals' sum.
    let course = try #require(SleepCourseEstimate.segments(bedtimeMin: 1_390, wakeMin: 390, stages: stages, nightEndingOn: day, calendar: calendar))
    let first = try #require(course.first), last = try #require(course.last)
    #expect(calendar.component(.hour, from: first.start) == 23)
    #expect(abs(last.end.timeIntervalSince(first.start) / 60 - 440) < 0.01)
    for (a, b) in zip(course, course.dropFirst()) { #expect(a.end == b.start) }
    func total(_ stage: HealthSleepSample.Stage) -> Double { course.filter { $0.stage == stage }.reduce(0) { $0 + $1.minutes } }
    #expect(abs(total(.deep) - 90) < 0.01)
    #expect(abs(total(.rem) - 110) < 0.01)
    #expect(abs(total(.core) - 220) < 0.01)
    // Deep sleep comes early in the night, REM late.
    func centre(_ stage: HealthSleepSample.Stage) -> Double {
        let parts = course.filter { $0.stage == stage }
        return parts.reduce(0) { $0 + $1.start.timeIntervalSince(first.start) * $1.minutes } / parts.reduce(0) { $0 + $1.minutes }
    }
    #expect(centre(.deep) < centre(.rem))
}

@Test func eachNightDrawsItsOwnCourseAndTheSameNightTheSameOne() throws {
    let stages = V1SleepStages(deepMin: 90, remMin: 110, lightMin: 220, awakeMin: 20)
    let day = Date(timeIntervalSince1970: 1_797_000_000)
    let one = try #require(SleepCourseEstimate.segments(bedtimeMin: 1_390, wakeMin: 390, stages: stages, nightEndingOn: day, seed: 1))
    let again = try #require(SleepCourseEstimate.segments(bedtimeMin: 1_390, wakeMin: 390, stages: stages, nightEndingOn: day, seed: 1))
    let other = try #require(SleepCourseEstimate.segments(bedtimeMin: 1_390, wakeMin: 390, stages: stages, nightEndingOn: day, seed: 2))
    #expect(one == again)
    #expect(one != other)
    #expect(abs(other.filter { $0.stage == .deep }.reduce(0) { $0 + $1.minutes } - 90) < 0.01)
}

@Test func aNightWithoutTotalsIsNotEstimated() throws {
    let empty = V1SleepStages(deepMin: nil, remMin: nil, lightMin: nil, awakeMin: nil)
    #expect(SleepCourseEstimate.segments(bedtimeMin: 1_390, wakeMin: 390, stages: empty, nightEndingOn: .now) == nil)
}
