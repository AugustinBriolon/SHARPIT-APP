import SwiftUI

enum TravelConflictReadout {
    static func title(_ conflict: V1TodayTravelConflict) -> String {
        if conflict.type == .constraint {
            return String(localized: "« \(conflict.name) » bouscule ton plan")
        }
        return String(localized: "Ton déplacement à \(conflict.name) bouscule ton plan")
    }

    /// « 2 séances ne collent pas, du sam. 7 au dim. 8 nov. ».
    static func subtitle(_ conflict: V1TodayTravelConflict) -> String {
        let count = conflict.sessionCount
        let sessions = count > 1
            ? String(localized: "\(count) séances ne collent pas")
            : String(localized: "1 séance ne colle pas")
        return "\(sessions), \(days(conflict))"
    }

    /// « le sam. 7 nov. » or « du sam. 7 au dim. 8 nov. ». The days are calendar days.
    static func days(_ conflict: V1TodayTravelConflict) -> String {
        guard let start = TrainingDayId.date(conflict.startDate) else { return "" }
        let style = Date.FormatStyle.dateTime.weekday(.abbreviated).day().month(.abbreviated).locale(SharpitLocale.current)
        guard conflict.endDate != conflict.startDate, let end = TrainingDayId.date(conflict.endDate) else {
            return String(localized: "le \(start.formatted(style))")
        }
        return String(localized: "du \(start.formatted(style)) au \(end.formatted(style))")
    }
}
