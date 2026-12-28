import StoreKit
import SwiftData
import SwiftUI

// MARK: - Season

enum GoalFormat {
    /// « 12 octobre 2026 · Marathon · Paris »
    static func raceLine(_ goal: V1Goal) -> String {
        let date = goal.targetDate?.sharpitFormatted(.dateTime.day().month(.wide).year())
        return [date, goal.raceFormat, goal.location]
            .compactMap { $0 }
            .filter { !$0.isEmpty }
            .joined(separator: " · ")
    }

    /// « Terminée · 5:40:03 · −19:57 vs objectif »; the time against the aim only when it
    /// names one, « Terminée » alone without a linked time.
    static func doneLine(_ goal: V1Goal) -> String {
        let time = goal.result?.durationSec
        let delta = time.flatMap { seconds in
            RaceTime.targetSeconds(from: goal.targetPerformance).map { RaceDelta(seconds: seconds - $0).label }
        }
        return [String(localized: "Terminée"), time.map(RaceTime.clock), delta].compactMap { $0 }.joined(separator: " · ")
    }

    static func number(_ value: Double) -> String {
        value.truncatingRemainder(dividingBy: 1) == 0
            ? String(Int(value))
            : String(format: "%.1f", value).replacingOccurrences(of: ".", with: AppLanguage.decimalMark)
    }
}

private extension V1Goal {
    static let placeholders: [V1Goal] = [
        V1Goal(id: "skeleton-0", title: String(localized: "Semi-marathon de printemps"), kind: .race, targetDate: .now.addingTimeInterval(60 * 86_400)),
        V1Goal(id: "skeleton-1", title: String(localized: "Poids de forme"), kind: .metric, currentValue: 72, targetValue: 70, unit: "kg"),
    ]
}
