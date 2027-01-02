import SwiftUI

/// Labels and tones for the recovery screen, kept out of the view so they can be tested.
enum RecoveryReadout {
    /// The web's `PRIMARY_LIMITER_LABEL` wording, shortened to fit a bar's caption.
    static func dimensionLabel(_ key: String) -> String {
        switch key {
        case "autonomic": String(localized: "Système nerveux")
        case "sleep": String(localized: "Sommeil")
        case "subjective": String(localized: "Ressenti")
        case "loadContext": String(localized: "Charge")
        default: key
        }
    }
}
