import Foundation
import Testing
import UserNotifications
@testable import Sharpit

/// The 2026-12-17 design pass (`docs/adr/0076`): what each new readout says.

@Test func aNotificationWithTheAppOpenIsATitleInTheToastAndNoBanner() {
    #expect(ForegroundNotice.line(title: " 📅 Ta semaine est prête ", body: "4 séances") == "📅 Ta semaine est prête")
    #expect(ForegroundNotice.line(title: "", body: "Ta séance t'attend") == "Ta séance t'attend")
    #expect(ForegroundNotice.line(title: "", body: "  ") == nil)
    #expect(!ForegroundNotice.options.contains(.banner))
    #expect(!ForegroundNotice.options.contains(.sound))
    #expect(ForegroundNotice.options.contains(.list))
}

@Test func theVerdictTimeReadsAndWritesHoursAndMinutes() {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "Europe/Paris")!
    let day = Date(timeIntervalSince1970: 1_797_000_000)
    #expect(MorningTime.string(MorningTime.date("07:30", calendar: calendar, now: day), calendar: calendar) == "07:30")
    // No time set reads as the earliest, when the night is read.
    #expect(MorningTime.string(MorningTime.date(nil, calendar: calendar, now: day), calendar: calendar) == "05:30")
}

@Test @MainActor func aWeekIsNamedByItsSevenDays() throws {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "Europe/Paris")!
    let locale = Locale(identifier: "fr_FR")
    let december = try #require(calendar.date(from: DateComponents(year: 2026, month: 12, day: 14, hour: 12)))
    #expect(PlanWeekRange.label(start: december, calendar: calendar, locale: locale) == "14–20 décembre")
    let turn = try #require(calendar.date(from: DateComponents(year: 2026, month: 12, day: 28, hour: 12)))
    let label = PlanWeekRange.label(start: turn, calendar: calendar, locale: locale)
    #expect(label.hasPrefix("28 déc") && label.contains("3 janv"))
}

@Test func theReviewStaysOnResumeForThreeDays() {
    let written = Date(timeIntervalSince1970: 1_797_000_000)
    let review = V1WeeklyReview(id: "r", weekStart: "2026-12-07", content: "", generatedAt: written)
    #expect(WeekReviewHomeReadout.isFresh(review, now: written.addingTimeInterval(2 * 24 * 3600)))
    #expect(!WeekReviewHomeReadout.isFresh(review, now: written.addingTimeInterval(4 * 24 * 3600)))
    #expect(!WeekReviewHomeReadout.isFresh(V1WeeklyReview(id: "r", weekStart: "2026-12-07", content: ""), now: written))
}

@Test func theReviewCardGivesSessionsTimeAndLoadChange() {
    var stats = V1WeeklyStats()
    stats.sessionsCompleted = 4
    stats.sessionsPlanned = 5
    stats.totalDurationMin = 312
    stats.totalLoad = 330
    stats.prevTotalLoad = 300
    #expect(WeekReviewHomeReadout.figures(stats).map(\.value) == ["4/5", "5 h 12", "+10 %"])
    #expect(WeekReviewHomeReadout.figures(nil).isEmpty)
}

@Test func aRangeNeedsFiveDays() {
    #expect(RecoveryTrend.spread([50, 52, 48]) == nil)
    let range = RecoveryTrend.spread([50, 50, 50, 50, 50])
    #expect(range == 50...50)
}
