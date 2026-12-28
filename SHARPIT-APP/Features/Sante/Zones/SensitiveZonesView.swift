import Charts
import SwiftUI

// MARK: - Tints

extension V1SensitiveZone.Strategy {
    /// Signal colours only: what the zone does to the plan is a state.
    var tint: Color {
        switch self {
        case .protect: SharpitColor.signalRisk
        case .progressive: SharpitColor.signalCaution
        case .correct: SharpitColor.primary
        case .relapseWatch: SharpitColor.signalNeutral
        case .none: SharpitColor.slate
        }
    }

    var symbol: String {
        switch self {
        case .protect: "shield.lefthalf.filled"
        case .progressive: "chart.line.uptrend.xyaxis"
        case .correct: "figure.cooldown"
        case .relapseWatch: "eye"
        case .none: "minus.circle"
        }
    }
}

// MARK: - List

extension V1SensitiveZone.Strategy {
    /// The status a strategy reads as on a pill.
    var status: CliniqueStatus {
        switch self {
        case .protect: .protect
        case .progressive: .watch
        case .correct: .good
        case .relapseWatch, .none: .unknown
        }
    }
}
