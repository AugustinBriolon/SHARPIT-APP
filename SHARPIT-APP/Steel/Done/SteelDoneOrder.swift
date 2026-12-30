import Foundation

/// The four things a session is read for, always in this order whatever the sport (`docs/adr/0109`).
nonisolated enum SteelDoneGroup: CaseIterable, Hashable, Sendable {
    case felt, session, heart, muscles
    /// What surrounds it: the routines, the athlete's own notes, what it was for.
    case around

    var title: String? {
        switch self {
        case .felt: String(localized: "Ton ressenti")
        case .session: String(localized: "Ta séance")
        case .heart: String(localized: "Ton cœur")
        case .muscles: String(localized: "Tes muscles")
        case .around: nil
        }
    }

    func parts(of type: V1ActivityType, isLift: Bool) -> [SteelDonePart] {
        switch self {
        case .felt: [.felt, .pains]
        case .session: [.plan, .effort, .figures, .coach] + Self.measured(type, isLift: isLift)
        // A drift is the heart leaving the pace: nothing without one.
        case .heart: [.heart, .zones, .recovery] + (!isLift && [.run, .bike, .triathlon].contains(type) ? [.drift] : [])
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
        case .bike, .triathlon, .strength, .other: [.lines, .powerZones, .kilometres]
        case .swim: [.lanes, .regularity, .lines]
        // A hike is its relief.
        case .hike: [.lines, .descent, .kilometres]
        }
    }
}

/// One card of a session's page.
nonisolated enum SteelDonePart: Hashable, Sendable {
    case felt, pains
    case plan, effort, figures, coach
    /// The sets of a swim, and how even they were.
    case lanes, regularity
    case exercises
    /// Every line but the heart's.
    case lines
    case powerZones, descent, kilometres
    case heart, zones, recovery, drift
    case muscles
    case routines, notes, goal

    /// Said of a race as a whole: one of its sports shows what was measured only.
    var isOfTheWhole: Bool { [.felt, .pains, .plan, .coach, .muscles, .routines, .notes, .goal].contains(self) }
}
