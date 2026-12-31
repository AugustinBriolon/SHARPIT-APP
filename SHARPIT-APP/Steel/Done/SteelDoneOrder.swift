import Foundation

/// What a session is read for (`docs/adr/0110`).
nonisolated enum SteelDoneGroup: Hashable, Sendable {
    case felt, session, heart, muscles
    /// What surrounds it: the routines, the athlete's own notes.
    case around
    /// What it was for.
    case goal

    /// The same order whatever the sport; a lift is looked at for its muscles before its heart.
    static func order(isLift: Bool) -> [SteelDoneGroup] { isLift ? [.felt, .session, .muscles, .heart, .around, .goal] : [.felt, .session, .heart, .muscles, .around, .goal] }

    func title(of type: V1ActivityType, isRaced: Bool = false) -> String? {
        switch self {
        case .felt: String(localized: "Ressenti")
        case .session: type == .triathlon ? String(localized: "Détails de la course") : String(localized: "Détails de la séance")
        case .heart: String(localized: "Cœur")
        case .muscles: String(localized: "Muscles")
        case .around: nil
        case .goal: isRaced ? String(localized: "Courue pour") : String(localized: "Cette séance prépare")
        }
    }

    func parts(of type: V1ActivityType, isLift: Bool) -> [SteelDonePart] {
        switch self {
        case .felt: [.felt, .pains]
        case .session: [.plan, .figures, .coach] + Self.measured(type, isLift: isLift)
        // The effort stands beside the zones it is read from, away from the plan's own ring. Weights have none.
        case .heart: isLift ? [.heart, .zones, .recovery] : [.heart, .effort, .zones, .recovery]
        case .muscles: [.muscles]
        case .around: [.routines, .notes]
        case .goal: [.goal]
        }
    }

    /// What the sport itself is looked at for.
    private static func measured(_ type: V1ActivityType, isLift: Bool) -> [SteelDonePart] {
        // A session of weights is told by its sets, whatever the sport it is filed under.
        if isLift { return [.exercises] }
        return switch type {
        case .run: [.lines, .kilometres]
        case .bike: [.lines, .powerEffort, .powerZones, .kilometres]
        // A pool's sets say its pace; without them, its line does.
        case .swim: [.lanes, .lines]
        // A hike is its relief.
        case .hike: [.lines, .descent]
        // A race is read sport by sport, from its legs.
        case .triathlon: []
        case .strength, .other: [.lines]
        }
    }
}

/// One card of a session's page.
nonisolated enum SteelDonePart: Hashable, Sendable {
    case felt, pains
    case plan, figures, coach
    /// How hard it was, on the heart; on the power when the ride has it.
    case effort, powerEffort
    /// The sets of a swim.
    case lanes
    case exercises
    /// Every line but the heart's.
    case lines
    case powerZones, descent, kilometres
    case heart, zones, recovery
    case muscles
    case routines, notes, goal

    /// Said of a race as a whole: one of its sports shows what was measured only.
    var isOfTheWhole: Bool { [.felt, .pains, .plan, .coach, .muscles, .routines, .notes, .goal].contains(self) }
}
