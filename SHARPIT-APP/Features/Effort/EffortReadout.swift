import SwiftUI

/// Words and tones for the Effort screen, kept out of the view so they can be tested. The
/// figures are the server's; this only says them.
enum EffortReadout {
    /// The strain scale's top — the web's ring runs 0–21.
    static let strainScale = 21

    /// « 12,4 » — a strain reads to the tenth. « — » when the day has none.
    static func strain(_ score: Double?) -> String {
        guard let score else { return "—" }
        return score.formatted(.number.precision(.fractionLength(1)).locale(AppLanguage.locale))
    }

    // MARK: - Load, named per reading (ADR 0006)

    /// « 1,21 »; « — » when no ratio can be read yet (the web shows nothing at 0).
    nonisolated static func ramp(_ acwr: Double) -> String {
        guard acwr > 0 else { return "—" }
        return acwr.formatted(.number.precision(.fractionLength(2)).locale(AppLanguage.locale))
    }

    /// « 8 400 » steps, the French way.
    nonisolated static func steps(_ value: Double) -> String {
        Int(value.rounded()).formatted(.number.locale(AppLanguage.locale))
    }
}
