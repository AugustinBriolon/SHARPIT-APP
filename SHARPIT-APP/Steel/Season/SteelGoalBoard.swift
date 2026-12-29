import Foundation

/// The races ahead under the three levels the plan knows, as rows to drag: a race's level is the one it
/// stands under. In a level the day decides, so the place there says nothing.
nonisolated enum SteelGoalBoard {
    static func header(_ role: GoalRole) -> String { "level-\(role.rawValue)" }

    static func role(ofHeader id: String) -> GoalRole? { GoalRole.allCases.first { header($0) == id } }

    /// `races` come soonest first. One without a level reads as the form does: the main one.
    static func rows(_ races: [V1Goal]) -> [String] {
        GoalRole.allCases.flatMap { role in [header(role)] + races.filter { ($0.role ?? .primary) == role }.map(\.id) }
    }

    /// Dropped over the first level's name, a race is still in it.
    static func role(of id: String, in rows: [String]) -> GoalRole {
        let above = rows.prefix { $0 != id }
        return above.last { role(ofHeader: $0) != nil }.flatMap(role(ofHeader:)) ?? .primary
    }
}

extension GoalRole {
    /// The level's name over its races, and what the plan does of them.
    var level: (name: String, effect: String) {
        switch self {
        case .primary: (String(localized: "Objectif principal"), String(localized: "Le plan s’articule autour"))
        case .step: (String(localized: "Courses étapes"), String(localized: "Quelques jours d’affûtage"))
        case .training: (String(localized: "Courses d’entraînement"), String(localized: "Comptent comme une séance dure"))
        }
    }
}
