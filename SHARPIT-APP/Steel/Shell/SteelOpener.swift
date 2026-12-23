import Foundation

/// What a steel page asks its shell to open. The pages know no other page: until its lot is built,
/// each of these opens in the shipped look.
enum SteelOpening {
    case session(String)
    case gauge(SteelGauge.Kind)
    case week, day
    case sources, status, race
    case trips, newSession, generator, review, goals
    /// The adapter, with what changed already said.
    case adapter(String)
    /// The athlete's own data changed: what depends on it is read again.
    case feelingSaved, planChanged
}

typealias SteelOpener = (SteelOpening) -> Void
