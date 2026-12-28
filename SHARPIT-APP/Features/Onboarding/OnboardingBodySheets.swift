import SwiftUI

// MARK: - Zone sheet

/// What the athlete can still do, as a ladder from « all of it » to « nothing ».
struct ZoneImpact: Identifiable, Hashable {
    let value: String
    let label: String
    let detail: String
    let symbol: String

    var id: String { value }

    static let all = [
        ZoneImpact(value: "NONE", label: String(localized: "Aucune gêne"), detail: String(localized: "Tu fais tout comme d'habitude."), symbol: "figure.run"),
        ZoneImpact(value: "MILD", label: String(localized: "Gêne légère"), detail: String(localized: "Tu la sens, sans changer ta séance."), symbol: "figure.walk"),
        ZoneImpact(value: "MODERATE", label: String(localized: "Gêne modérée"), detail: String(localized: "Tu adaptes certaines séances."), symbol: "figure.cooldown"),
        ZoneImpact(value: "LIMITING", label: String(localized: "Limite l'entraînement"), detail: String(localized: "Tu réduis ou coupes des séances."), symbol: "figure.stand"),
        ZoneImpact(value: "STOPPED", label: String(localized: "Empêche de s'entraîner"), detail: String(localized: "Tu ne peux pas t'entraîner."), symbol: "bed.double"),
    ]
}

// MARK: - Health ground sheet

private extension OnboardingInjuryDraft.Side {
    var symbolName: String {
        switch self {
        case .left: "arrow.left"
        case .right: "arrow.right"
        case .both: "arrow.left.and.right"
        }
    }
}

private extension OnboardingInjuryDraft.Onset {
    var symbolName: String {
        switch self {
        case .recent: "clock"
        case .weeks: "calendar"
        case .persistent: "hourglass"
        }
    }
}

private extension OnboardingInjuryDraft.Kind {
    /// The hue of its row: a pain warns, an injury in progress stops, a healed one is watched.
    var hue: Color {
        switch self {
        case .pain: SharpitColor.signalCaution
        case .injury: SharpitColor.signalRisk
        case .fragile: SharpitColor.pillarSleep
        }
    }
}
