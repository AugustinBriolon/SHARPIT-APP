import Foundation

/// How hard an exercise's last sets were, said the way it is felt (SHARPIT ADR-158): reps left in
/// reserve under plain words, stored as the RPE the server's muscle freshness and progression read.
nonisolated enum StrengthSetEffort: String, CaseIterable, Identifiable, Sendable {
    case effortless, easy, right, hard, failed

    var id: String { rawValue }

    var label: String {
        switch self {
        case .effortless: String(localized: "Sans effort")
        case .easy: String(localized: "Facile")
        case .right: String(localized: "Juste bien")
        case .hard: String(localized: "Dur")
        case .failed: String(localized: "À bloc")
        }
    }

    var hint: String {
        switch self {
        case .effortless: String(localized: "Aucune difficulté, ni de charge ni de souffle")
        case .easy: String(localized: "Un peu de brûlure sur les dernières répétitions")
        case .right: String(localized: "Encore 2 à 5 répétitions en réserve")
        case .hard: String(localized: "Encore 1 ou 2 répétitions en réserve")
        case .failed: String(localized: "Je n'ai pas pu finir la série")
        }
    }

    /// RPE as stored: 8 is a working set for the freshness model (`rpeFactor`).
    var rpe: Int {
        switch self {
        case .effortless: 5
        case .easy: 6
        case .right: 7
        case .hard: 9
        case .failed: 10
        }
    }

    /// The word for an RPE already stored, the nearest level.
    init?(rpe: Int?) {
        guard let rpe else { return nil }
        self = Self.allCases.min { abs($0.rpe - rpe) < abs($1.rpe - rpe) } ?? .right
    }
}
