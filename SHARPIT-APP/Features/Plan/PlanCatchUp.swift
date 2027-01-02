import SwiftUI

/// « Rattraper ma semaine »: a session missed in the last days opens « Ajuster le planning » with
/// the miss already said, so the coach proposes the rest of the week in one tap. An old miss is
/// history, not something to catch up on, so it offers nothing.
struct PlanCatchUp: Equatable, Sendable {
    let label: String
    let date: Date

    /// What the coach is told the athlete asks for.
    func focus(now: Date = .now, calendar: Calendar = .current) -> String {
        String(localized: "J'ai raté « \(label) » \(dayText(now: now, calendar: calendar)). ")
            + String(localized: "Réorganise la suite de ma semaine sans surcharge, en gardant les séances clés.")
    }

    private func dayText(now: Date, calendar: Calendar) -> String {
        if calendar.isDate(date, inSameDayAs: calendar.date(byAdding: .day, value: -1, to: now) ?? now) {
            return "hier"
        }
        return "le " + date.sharpitFormatted(.dateTime.weekday(.wide).day().month(.wide)).lowercased()
    }
}
