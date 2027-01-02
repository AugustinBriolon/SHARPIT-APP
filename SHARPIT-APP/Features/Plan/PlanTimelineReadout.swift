import Observation
import SwiftUI

enum PlanTimelineReadout {
    static func dayLabel(_ day: Date, calendar: Calendar = .current) -> String {
        if calendar.isDateInToday(day) { return String(localized: "Aujourd'hui") }
        let weekday = day.sharpitFormatted(.dateTime.weekday(.abbreviated))
        return "\(weekday.prefix(1).uppercased())\(weekday.dropFirst()) \(day.sharpitFormatted(.dateTime.day()))"
    }
}
