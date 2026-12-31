import Foundation

/// What a steel page asks its shell to open. The pages know no other page.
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
    /// A morning said whole; nil for today's.
    case morning(String?)
    case settings(SettingsRoute?)
    /// What the coach keeps; the foods the athlete made; their goals, to put in order.
    case memory, ownFoods, ownGoals
    /// One goal, over the page that names it.
    case goal(String)
    /// A strength session to follow now.
    case workout(GuidedStrengthSession)
    case trips, newSession, generator, review, goals
    /// The adapter, with what changed already said.
    case adapter(String)
    /// The athlete's own data changed: what depends on it is read again.
    case feelingSaved, planChanged
    /// Today's change of plan, waiting or decided, with the coach.
    case decision
    /// Pulled by the finger: the watch and the scale are asked now, however recent the last answer.
    case pulled
}

typealias SteelOpener = (SteelOpening) -> Void
