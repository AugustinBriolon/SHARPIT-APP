import Foundation

/// How the race blocks word the server's `raceAnalysis`: the figures are the server's, this only
/// says them.
enum RaceAnalysisReadout {
    private static let locale = AppLanguage.locale

    static func segments(_ analysis: V1RaceAnalysis) -> [RaceLegSegment] {
        RaceLegsTimeline.segments(analysis.legs.map(\.multisportLeg))
    }

    /// Each leg's first half against its second, then the run's cardiac drift.
    static func effortRows(_ analysis: V1RaceAnalysis) -> [ActivityTechnicalRow] {
        let labelled = zip(analysis.legs.filter { $0.durationSec > 0 }, segments(analysis))
        var rows: [ActivityTechnicalRow] = labelled.compactMap { leg, segment in
            guard let pacing = leg.pacing else { return nil }
            return ActivityTechnicalRow(
                label: segment.label,
                value: "\(pace(pacing.firstHalf, pacing.unit)) → \(pace(pacing.secondHalf, pacing.unit))",
                note: "\(unitLabel(pacing.unit)) · \(changeNote(pacing.changePct))"
            )
        }
        if let drift = analysis.runHrDriftPct {
            rows.append(ActivityTechnicalRow(
                label: String(localized: "Dérive cardiaque"),
                value: "\(drift > 0 ? "+" : "")\(percent(drift)) %",
                note: ActivityTechnicalReadout.decouplingNote(abs(drift))
            ))
        }
        return rows
    }

    /// « Allure tenue » within 2 %, else which way the second half went.
    static func changeNote(_ changePct: Double) -> String {
        if abs(changePct) < 2 { return String(localized: "Allure tenue") }
        let amount = "\(percent(abs(changePct))) %"
        return changePct > 0 ? String(localized: "Ralenti de \(amount) en 2e moitié") : String(localized: "Accéléré de \(amount) en 2e moitié")
    }

    static func pace(_ value: Double, _ unit: V1RaceAnalysis.Pacing.Unit) -> String {
        switch unit {
        case .kmh: value.formatted(.number.precision(.fractionLength(1)).locale(locale))
        case .secPer100m, .secPerKm: RaceTime.clock(value)
        }
    }

    /// The unit sits in the note, so the two halves stay on one line in the grid.
    private static func unitLabel(_ unit: V1RaceAnalysis.Pacing.Unit) -> String {
        switch unit {
        case .kmh: "km/h"
        case .secPer100m: "/100 m"
        case .secPerKm: "/km"
        }
    }

    private static func percent(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(0...1)).locale(locale))
    }
}

extension V1RaceAnalysis.Leg {
    /// The shape the legs bar reads.
    nonisolated var multisportLeg: V1MultisportLeg {
        V1MultisportLeg(
            kind: kind, label: label, durationSec: durationSec, movingDurationSec: nil, distanceM: distanceM,
            avgHr: avgHr, avgSpeedMs: nil, elevationM: nil, calories: nil, transitionIndex: nil,
            sourceActivityId: sourceActivityId
        )
    }
}
