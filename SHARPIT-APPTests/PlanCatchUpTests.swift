import Foundation
import Testing
@testable import Sharpit

private let calendar = Calendar(identifier: .gregorian)
private let now = Date(timeIntervalSince1970: 1_789_000_000)

private func daysAgo(_ days: Int) -> Date {
    calendar.date(byAdding: .day, value: -days, to: calendar.startOfDay(for: now))!
}

@MainActor @Test func theCoachIsToldWhatWasMissedAndWhatIsAsked() {
    let focus = PlanCatchUp(label: "Seuil 3×10", date: daysAgo(1)).focus(now: now, calendar: calendar)

    #expect(focus.hasPrefix("J'ai raté « Seuil 3×10 » hier."))
    #expect(focus.contains("sans surcharge"))
}
