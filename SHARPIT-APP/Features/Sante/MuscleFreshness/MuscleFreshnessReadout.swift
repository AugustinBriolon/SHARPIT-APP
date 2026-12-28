import SwiftUI

/// How the app words and colours a muscle's freshness; the figures are the web's (SHARPIT ADR-151).
enum MuscleFreshnessReadout {
    enum Filter: Hashable, CaseIterable {
        case all, recovered, fatigued, exhausted
    }

    /// How many muscles Santé's card shows.
    static let highlightCount = 6

    static func name(_ entry: V1MuscleFreshnessEntry) -> String { ExerciseAnatomy.muscle(entry.muscle) }

    /// « Fatigué · 45 % », and « · selon toi » while the athlete's word holds.
    static func line(_ entry: V1MuscleFreshnessEntry) -> String {
        let base = "\(word(entry.state)) · \(entry.freshnessPct) %"
        return entry.overriddenAt == nil ? base : base + String(localized: " · selon toi")
    }

    /// What the athlete can say of a muscle (SHARPIT ADR-158), and the freshness it stands for.
    static let feelings: [(label: String, freshnessPct: Int)] = [
        (String(localized: "Frais"), 100),
        (String(localized: "Un peu fatigué"), 70),
        (String(localized: "Fatigué"), 50),
        (String(localized: "Très fatigué"), 25),
    ]

    static func status(_ state: V1MuscleFreshnessEntry.State) -> CliniqueStatus {
        switch state {
        case .recovered: .good
        case .fatigued: .watch
        case .exhausted: .alert
        case .calibrating: .unknown
        }
    }

    static func word(_ state: V1MuscleFreshnessEntry.State) -> String {
        switch state {
        case .recovered: String(localized: "Récupéré")
        case .fatigued: String(localized: "Fatigué")
        case .exhausted: String(localized: "Épuisé")
        case .calibrating: String(localized: "Étalonnage")
        }
    }

    /// What an empty list says: nothing tired is good news, nothing read yet says what fills it.
    static func empty(_ filter: Filter, hasMuscles: Bool) -> (title: String, detail: String?) {
        guard hasMuscles else {
            return (
                String(localized: "Rien à lire pour l'instant"),
                String(localized: "Après ta prochaine séance, chaque muscle aura son état ici.")
            )
        }
        switch filter {
        case .all, .recovered:
            return (String(localized: "Aucun muscle récupéré pour l'instant"), String(localized: "Ils se rechargent : laisse-leur un peu de temps."))
        case .fatigued:
            return (String(localized: "Aucun muscle fatigué"), String(localized: "Tout va bien de ce côté."))
        case .exhausted:
            return (String(localized: "Aucun muscle épuisé"), String(localized: "Tout va bien : tu peux charger normalement."))
        }
    }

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

    /// Santé's card: the muscles that carry a reading, most tired first; none until two sessions
    /// have calibrated one.
    static func highlights(_ muscles: [V1MuscleFreshnessEntry]) -> [V1MuscleFreshnessEntry] {
        Array(ranked(muscles).filter { $0.state != .calibrating }.prefix(highlightCount))
    }

    /// Lit steps of the five-step bar: 0 % lights one, 100 % all five.
    static func litSteps(_ pct: Int) -> Int { min(5, max(1, Int((Double(pct) / 20).rounded(.up)))) }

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
