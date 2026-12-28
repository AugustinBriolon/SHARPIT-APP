import SwiftUI

// MARK: - Effort and feeling drawer

/// « Ressenti » on the five tiles the morning asks it on, under its name: the same question
/// answered the same way wherever it is asked.
struct SessionFeelingPicker: View {
    let selection: SessionFeeling?
    let onPick: (SessionFeeling) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Ressenti")
                .font(SharpitTypography.system(size: 16, weight: .semibold, relativeTo: .body))
                .foregroundStyle(SharpitColor.foreground)
            RessentiStepPicker(
                steps: SessionFeeling.allCases.map { ($0.rawValue, $0.storedValue, $0.emoji) },
                selection: selection?.rawValue
            ) { raw in
                if let feeling = SessionFeeling(rawValue: raw) { onPick(feeling) }
            }
        }
    }
}

nonisolated enum SessionEffortReadout {
    /// The word a perceived effort stands for, on the 1–10 scale.
    static func word(_ rpe: Int) -> String? {
        switch rpe {
        case 1: String(localized: "Très facile")
        case 2...3: String(localized: "Facile")
        case 4...5: String(localized: "Modéré")
        case 6: String(localized: "Soutenu")
        case 7...8: String(localized: "Dur")
        case 9: String(localized: "Très dur")
        case 10: String(localized: "Maximal")
        default: nil
        }
    }
}
