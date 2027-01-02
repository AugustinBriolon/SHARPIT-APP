import SwiftUI

/// Formatting and tones for the sleep screen, kept out of the view so they can be tested.
enum SleepReadout {
    /// Minutes after midnight → "23:10". Values past 24 h wrap, as a bedtime can.
    static func clock(_ minutes: Double?) -> String {
        guard let minutes else { return "—" }
        let wrapped = ((Int(minutes.rounded()) % 1_440) + 1_440) % 1_440
        return String(format: "%02d:%02d", wrapped / 60, wrapped % 60)
    }

    /// The sleep structure: the three stages of actual sleep, in shades of the sleep hue. Time awake is not sleep, so it is not a share of it.
    enum Stage: CaseIterable, Identifiable {
        case deep, rem, light

        var id: Self { self }

        var label: String {
            switch self {
            case .deep: String(localized: "Profond")
            case .rem: String(localized: "Paradoxal")
            case .light: String(localized: "Léger")
            }
        }

        var tone: Color {
            switch self {
            // The mock-up's stage marks: chart hues, never text.
            case .deep: SharpitColor.pillarCoach
            case .rem: SharpitColor.pillarNutrition
            case .light: SharpitColor.pillarSleep
            }
        }

        func minutes(in stages: V1SleepStages) -> Double? {
            switch self {
            case .deep: stages.deepMin
            case .rem: stages.remMin
            case .light: stages.lightMin
            }
        }
    }
}
