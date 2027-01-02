import SwiftUI

// MARK: - MacroWeekRowView

/// The macro plan's marks and words.
enum MacroPlanReadout {
    /// What a phase is for, in a few words.
    static func purpose(_ phase: V1PlanPhase) -> String {
        switch phase {
        case .base: String(localized: "du volume facile pour construire l'endurance.")
        case .build: String(localized: "l'intensité monte, semaine après semaine.")
        case .peak: String(localized: "les allures de course et les séances clés.")
        case .taper: String(localized: "la charge baisse pour arriver frais.")
        case .race: String(localized: "la semaine de ta course.")
        }
    }
}
