import Foundation

/// What a steel page asks its shell to open. The pages know no other page: what has no steel page yet
/// opens in the shipped look.
enum SteelOpening {
    case session(String)
    /// A session done, by its activity.
    case activity(String)
    /// The coach, with what was on screen.
    case discuss(CoachDiscussContext)
    /// An activity was linked to its session, or a session was added.
    case sessionDone
    case gauge(SteelGauge.Kind)
    case week, day
    case sources, status, race
    case coach, journal, zones
    /// The week that holds a day.
    case plan(Date)
    /// What a message of the coach leads to, as its notification does.
    case notification(NotificationDestination)
    /// The morning said whole.
    case morning
    case settings(SettingsRoute?)
    /// What the coach keeps, and the athlete's own foods.
    case memory, ownFoods
    /// A strength session to follow now.
    case workout(GuidedStrengthSession)
    /// Straight to adding what was eaten.
    case noteMeal
    case trips, newSession, generator, review, goals
    /// The adapter, with what changed already said.
    case adapter(String)
    /// The athlete's own data changed: what depends on it is read again.
    case feelingSaved, planChanged
    /// Pulled by the finger: the watch and the scale are asked now, however recent the last answer.
    case pulled
}

typealias SteelOpener = (SteelOpening) -> Void
