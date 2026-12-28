import SwiftUI

/// How the adapter words its counts.
nonisolated enum PlanAdapterReadout {
    /// « Appliquer le changement », « Appliquer les 2 changements ».
    static func apply(_ count: Int) -> String {
        count == 1 ? String(localized: "Appliquer le changement") : String(localized: "Appliquer les \(count) changements")
    }
}

private extension V1AdaptAction {
    /// The change as a heading: what happens to the session.
    var verb: String {
        switch self {
        case .add: String(localized: "Ajout")
        case .modify: String(localized: "Modification")
        case .remove: String(localized: "Suppression")
        }
    }
}

private extension V1AdaptChange {
    static let placeholder = V1AdaptChange(
        action: .modify, date: "2026-01-05", type: .run, title: String(localized: "Séance en cours d'ajustement"),
        durationMin: 45, reason: String(localized: "Le coach relit ta semaine.")
    )
}
