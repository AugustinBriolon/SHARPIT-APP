import Observation
import SwiftUI

enum PlanTimelineReadout {
    enum Mark: Equatable {
        case done
        case missed
        case today
        case ahead
        case rest
    }

    static func mark(for entry: PlanEntry?, on day: Date, calendar: Calendar = .current) -> Mark {
        switch entry {
        case nil: .rest
        case .executed, .doneBrick: .done
        case .missed: .missed
        case .brick(let brick) where brick.isMissed: .missed
        case .planned, .brick: calendar.isDateInToday(day) ? .today : .ahead
        }
    }

    /// The sport a line shows as its tile: a brick, legs chained, reads as triathlon.
    static func sport(of entry: PlanEntry) -> V1ActivityType {
        switch entry {
        case .executed(let executed): executed.activity.type
        case .planned(let session), .missed(let session): session.activityType
        case .brick, .doneBrick: .triathlon
        }
    }

    /// A session's own name on its line, without the sport its tile already shows: « Course · Tempo »
    /// reads « Tempo »; a session named only by its sport keeps it.
    static func name(_ title: String?, sport: V1ActivityType) -> String {
        guard let title = title.named else { return sport.label }
        let prefix = "\(sport.label) · "
        guard title.lowercased().hasPrefix(prefix.lowercased()), title.count > prefix.count else { return title }
        return String(title.dropFirst(prefix.count))
    }

    /// « Lun. 10 », or « Aujourd'hui » on the day itself.
    /// What opens a line: the day for its first session, « 2ᵉ séance » for the ones that share it.
    static func lead(_ day: Date, rank: Int, calendar: Calendar = .current) -> String {
        rank == 0 ? dayLabel(day, calendar: calendar) : String(localized: "\(rank + 1)ᵉ séance")
    }

    static func dayLabel(_ day: Date, calendar: Calendar = .current) -> String {
        if calendar.isDateInToday(day) { return String(localized: "Aujourd'hui") }
        let weekday = day.sharpitFormatted(.dateTime.weekday(.abbreviated))
        return "\(weekday.prefix(1).uppercased())\(weekday.dropFirst()) \(day.sharpitFormatted(.dateTime.day()))"
    }
}
