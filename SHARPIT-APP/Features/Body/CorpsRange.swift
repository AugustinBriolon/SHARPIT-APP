import Charts
import SwiftUI

/// A body or health marker over time: the sparkline a tile draws, and the drawer a tile opens,
/// with the ranges the web keeps (`/api/v1/body/series`). Santé opens it from its markers
/// (SHARPIT ADR-053).

extension CorpsTone {
    /// The tone as a status, for the note's pill.
    var status: CliniqueStatus {
        switch self {
        case .neutral: .unknown
        case .inRange: .good
        case .belowRange: .watch
        }
    }

    var color: Color {
        switch self {
        case .neutral: SharpitColor.slate
        case .inRange: SharpitColor.signalRecovery
        case .belowRange: SharpitColor.signalCaution
        }
    }
}

// MARK: - Drawer

nonisolated enum CorpsRange: String, CaseIterable, Identifiable, Sendable {
    case thirtyDays
    case ninetyDays
    case year
    case all

    var id: String { rawValue }

    var label: String {
        switch self {
        case .thirtyDays: "30 j"
        case .ninetyDays: "90 j"
        case .year: String(localized: "1 an")
        case .all: String(localized: "Tout")
        }
    }

    var days: Int? {
        switch self {
        case .thirtyDays: 30
        case .ninetyDays: 90
        case .year: 365
        case .all: nil
        }
    }

    /// The points inside the range, counted back from the latest one rather than from today,
    /// so a scale unused for a month still shows its last weeks.
    func filter(_ points: [CorpsPoint]) -> [CorpsPoint] {
        guard let days, let last = points.last else { return points }
        let cutoff = last.date.addingTimeInterval(-Double(days) * 24 * 3600)
        return points.filter { $0.date >= cutoff }
    }
}
