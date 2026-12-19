import Foundation
import Testing
@testable import Sharpit

@MainActor
@Suite struct CoachSessionChoicesTests {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Paris")!
        return calendar
    }

    private func day(_ offset: Int, from today: Date) -> Date {
        calendar.date(byAdding: .day, value: offset, to: calendar.startOfDay(for: today))!
    }

    @Test func theListReadsFromYesterdayToSixDaysAhead() {
        let today = calendar.date(from: DateComponents(year: 2026, month: 12, day: 19, hour: 21))!
        let window = CoachSessionChoices.window(today: today, calendar: calendar)
        #expect(window.from == day(-1, from: today))
        #expect(window.to == day(6, from: today))
    }

    @Test func sessionsComeByDayThenHourThenLeg() {
        let today = Date.now
        let sessions = [
            V1PlannedSessionItem(id: "tomorrow", date: day(1, from: today), startTime: "07:00"),
            V1PlannedSessionItem(id: "untimed", date: day(0, from: today)),
            V1PlannedSessionItem(id: "run-leg", date: day(0, from: today), startTime: "18:00", brickOrder: 1),
            V1PlannedSessionItem(id: "bike-leg", date: day(0, from: today), startTime: "18:00", brickOrder: 0),
            V1PlannedSessionItem(id: "morning", date: day(0, from: today), startTime: "06:30"),
        ]
        let ordered = CoachSessionChoices.ordered(sessions, calendar: calendar).map(\.id)
        #expect(ordered == ["morning", "bike-leg", "run-leg", "untimed", "tomorrow"])
    }

    @Test func aPickedSessionTagsTheConversationWithItself() {
        let session = V1PlannedSessionItem(id: "s1", date: .now, startTime: "18:00", title: "Seuil 2 × 12 min", type: "BIKE", durationMin: 75)
        let context = CoachSessionChoices.context(for: session, calendar: calendar)
        #expect(context.target == .plannedSession(sessionId: "s1"))
        #expect(context.label.hasPrefix("Seuil 2 × 12 min · "))
        #expect(context.symbol == V1ActivityType.bike.symbolName)
        #expect(context.prompt == CoachQuickAction.adjustSession.prompt)
    }

    @Test func anUntitledSessionTakesItsSportsName() {
        let session = V1PlannedSessionItem(id: "s1", date: .now, title: "  ", type: "RUN")
        #expect(CoachSessionChoices.title(of: session) == V1ActivityType.run.label)
        #expect(CoachSessionChoices.title(of: V1PlannedSessionItem(id: "s2", date: .now, type: "???")) == V1ActivityType.other.label)
    }

    @Test func theDetailSaysOnlyWhatTheSessionHas() {
        let today = V1PlannedSessionItem(id: "s1", date: .now, startTime: "18:00", durationMin: 45)
        let bare = V1PlannedSessionItem(id: "s2", date: .now)
        #expect(CoachSessionChoices.detail(of: today, calendar: calendar).components(separatedBy: " · ").count == 3)
        #expect(!CoachSessionChoices.detail(of: bare, calendar: calendar).contains("·"))
    }
}
