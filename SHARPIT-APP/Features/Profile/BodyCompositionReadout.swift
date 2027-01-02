import SwiftUI

/// Turning a weigh-in into what Corps shows.
///
/// Apart from the view so the choices can be tested: which metrics a scale actually wrote,
/// which way the weight moved, and whether a move is worth naming.
nonisolated enum BodyCompositionReadout {
    /// Which scale wrote it, in the athlete's words. Nil when the source means nothing to
    /// them — naming an unknown provider explains less than saying nothing.
    static func scaleLabel(_ source: String?) -> String? {
        switch source?.uppercased() {
        case "WITHINGS": String(localized: "Withings")
        case "RENPHO": String(localized: "Renpho")
        case "GARMIN": String(localized: "Ta balance")
        default: nil
        }
    }
}
