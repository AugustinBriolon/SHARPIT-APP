import Foundation

/// What follows a session's sentence and figures, the most wanted first: what the athlete has to say, what
/// the coach says of it, what its sport is really looked at for, then the detail.
nonisolated enum SteelDonePart: Hashable, Sendable {
    case felt, pains, coach
    /// The sets of a swim.
    case lanes
    /// What was lifted, and the muscles worked.
    case exercises, muscles
    case zones, graphs, load, kilometres
    case routines, notes, goal

    /// One sport of a race: what was measured of it. What is said of a session is said of the whole.
    static func read(of type: V1ActivityType) -> [SteelDonePart] {
        order(of: type, isLift: false).filter { [.lanes, .zones, .graphs, .kilometres].contains($0) }
    }

    /// A session of weights is told by its sets, whatever the sport it is filed under.
    static func order(of type: V1ActivityType, isLift: Bool) -> [SteelDonePart] {
        let sport: [SteelDonePart] = if isLift {
            [.exercises, .muscles, .zones, .load]
        } else {
            switch type {
            case .run: [.zones, .graphs, .muscles, .kilometres, .load]
            // Five kilometres on a road say less than what they cost.
            case .bike: [.zones, .graphs, .muscles, .load, .kilometres]
            case .swim: [.lanes, .graphs, .muscles, .load, .zones]
            // A hike is its relief.
            case .hike: [.graphs, .muscles, .kilometres, .load, .zones]
            case .triathlon, .strength, .other: [.zones, .graphs, .muscles, .load, .kilometres]
            }
        }
        return [.felt, .pains, .coach] + sport + [.routines, .notes, .goal]
    }
}
