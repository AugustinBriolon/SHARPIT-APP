import SwiftUI

/// How the app words and colours a muscle's freshness; the figures are the web's (SHARPIT ADR-151).
enum MuscleFreshnessReadout {
    enum Filter: Hashable, CaseIterable {
        case all, recovered, fatigued, exhausted
    }

    static func name(_ entry: V1MuscleFreshnessEntry) -> String { ExerciseAnatomy.muscle(entry.muscle) }

    /// What the athlete can say of a muscle (SHARPIT ADR-158), and the freshness it stands for.
    static let feelings: [(label: String, freshnessPct: Int)] = [
        (String(localized: "Frais"), 100),
        (String(localized: "Un peu fatigué"), 70),
        (String(localized: "Fatigué"), 50),
        (String(localized: "Très fatigué"), 25),
    ]

    /// The most tired first; a muscle still calibrating says nothing yet, so it goes last.
    static func ranked(_ muscles: [V1MuscleFreshnessEntry], filter: Filter = .all) -> [V1MuscleFreshnessEntry] {
        muscles
            .filter { entry in
                switch filter {
                case .all: true
                case .recovered: entry.state == .recovered
                case .fatigued: entry.state == .fatigued
                case .exhausted: entry.state == .exhausted
                }
            }
            .sorted { lhs, rhs in
                let lhsCalibrating = lhs.state == .calibrating, rhsCalibrating = rhs.state == .calibrating
                if lhsCalibrating != rhsCalibrating { return rhsCalibrating }
                return lhs.freshnessPct < rhs.freshnessPct
            }
    }

    /// Where a muscle sits on the figure's 100 × 200 grid, both sides together.
    static func frame(of muscle: Muscle, front: Bool) -> CGRect {
        let points = MuscleOutlines.muscles(front: front).filter { $0.0 == muscle }.flatMap(\.1.points)
        guard let minX = points.map(\.x).min(), let maxX = points.map(\.x).max(),
              let minY = points.map(\.y).min(), let maxY = points.map(\.y).max()
        else { return CGRect(x: 0, y: 0, width: 100, height: 200) }
        return CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
    }

    /// The face of the body a muscle is drawn on, for its icon.
    static func showsFront(_ muscle: Muscle) -> Bool {
        MuscleOutlines.muscles(front: true).contains { $0.0 == muscle }
    }
}
