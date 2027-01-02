import SwiftUI

/// One line of the technical reading: the figure, and what it says in a few words.
struct ActivityTechnicalRow: Equatable, Identifiable {
    let label: String
    let value: String
    var note: String?

    var id: String { label }
}

/// How the expert reading names a session's analysis — the web's `buildPerformanceRows`, in the
/// same order and the same words, so a figure reads the same on both.
enum ActivityTechnicalReadout {
    static func decouplingNote(_ magnitude: Double) -> String {
        if magnitude < 5 { return String(localized: "Peu de dérive cardiaque") }
        if magnitude < 10 { return String(localized: "Correct pour une sortie longue") }
        return String(localized: "Dérive élevée : chaleur, fatigue ou endurance")
    }
}
