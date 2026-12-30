import Foundation

/// The four things a session is read for (`docs/adr/0109`).
nonisolated enum SteelDoneGroup: Hashable, Sendable {
    case felt, session, heart, muscles
    /// What surrounds it: the routines, the athlete's own notes, what it was for.
    case around

    /// The same order whatever the sport; a lift is looked at for its muscles before its heart.
    static func order(isLift: Bool) -> [SteelDoneGroup] { isLift ? [.felt, .session, .muscles, .heart, .around] : [.felt, .session, .heart, .muscles, .around] }

    func title(of type: V1ActivityType) -> String? {
        switch self {
        case .felt: String(localized: "Ressenti")
        case .session: type == .triathlon ? String(localized: "Détails de la course") : String(localized: "Détails de la séance")
        case .heart: String(localized: "Cœur")
        case .muscles: String(localized: "Muscles")
        case .around: nil
        }
    }

    func parts(of type: V1ActivityType, isLift: Bool) -> [SteelDonePart] {
        switch self {
        case .felt: [.felt, .pains]
        // Weights are not read on the heart's zones.
        case .session: [.plan] + (isLift ? [] : [.effort]) + [.figures, .coach] + Self.measured(type, isLift: isLift)
        case .heart: [.heart, .zones, .recovery]
        case .muscles: [.muscles]
        case .around: [.routines, .notes, .goal]
        }
    }

    /// What the sport itself is looked at for.
    private static func measured(_ type: V1ActivityType, isLift: Bool) -> [SteelDonePart] {
        // A session of weights is told by its sets, whatever the sport it is filed under.
        if isLift { return [.exercises] }
        return switch type {
        case .run: [.lines, .kilometres]
        case .bike: [.lines, .powerZones, .kilometres]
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
    case plan, effort, figures, coach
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
