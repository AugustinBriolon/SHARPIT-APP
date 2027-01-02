import Foundation
import SwiftUI

/// The trips the coach knows about (Mémoire du coach, `/api/v1/coach-memory`) that fall in the
/// week Plan shows — the web's `TravelContextBanner` beside the planning week
/// (`filterTravelsOverlappingRange`): a trip is a span of calendar days, kept by the server as
/// UTC midnights, so it is compared day by day, never instant by instant.
nonisolated enum PlanTravel {
    /// The trips and constraints, split on today: those under way, then those ahead, each the
    /// earliest first. Injuries, preferences and notes belong to the coach's memory.
    static func schedule(
        _ entries: [CoachMemoryEntry],
        today: Date = Date(),
        calendar: Calendar = .current
    ) -> (current: [CoachMemoryEntry], upcoming: [CoachMemoryEntry], isEmpty: Bool) {
        let day = dayKey(today, in: calendar)
        let dated = entries
            .filter { $0.type == .travel || $0.type == .constraint }
            .sorted { $0.startDate < $1.startDate }
        let current = dated.filter { dayKey($0.startDate, in: utc) <= day }
        let upcoming = dated.filter { dayKey($0.startDate, in: utc) > day }
        return (current, upcoming, dated.isEmpty)
    }

    /// A calendar day as one comparable number (20261005).
    static func dayKey(_ date: Date, in calendar: Calendar) -> Int {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return (parts.year ?? 0) * 10_000 + (parts.month ?? 0) * 100 + (parts.day ?? 0)
    }

    private static var utc: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        return calendar
    }
}
