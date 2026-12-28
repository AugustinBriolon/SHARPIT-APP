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
