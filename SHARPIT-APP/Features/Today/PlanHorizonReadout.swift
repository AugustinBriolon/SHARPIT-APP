import SwiftUI

enum PlanHorizonReadout {
    /// « 4 séances dès lundi 21 déc. ».
    static func title(_ horizon: V1TodayPlanHorizon) -> String {
        let count = String(localized: "\(horizon.sessionCount) séance\(horizon.sessionCount > 1 ? "s" : "")")
        guard let day = TrainingDayId.date(horizon.startDate) else { return count }
        let label = day.formatted(.dateTime.weekday(.wide).day().month(.abbreviated).locale(SharpitLocale.current))
        return String(localized: "\(count) dès \(label)")
    }

    /// What happens if nothing is touched: the server adds it the day before.
    static func subtitle(_ horizon: V1TodayPlanHorizon) -> String {
        String(localized: "Garde celles qui te vont. Sans retouche, elle s'ajoute telle quelle la veille.")
    }
}
