import SwiftUI

/// Whether this copy of the app may show the steel design before its release (`docs/adr/0089`): Debug
/// builds, where it is on until turned off, and TestFlight, where it is off until turned on. A copy from
/// the App Store never shows it, whatever an earlier TestFlight build kept.
nonisolated enum SteelPreview {
    static let key = "sharpit.steelPreview"
    /// What StoreKit last said. Kept, so a launch draws the right design at once rather than changing it
    /// when StoreKit answers.
    static let testFlightKey = "sharpit.steelPreview.testFlight"
    static let isOnAtFirst = AppDistribution.isDebug

    static func isOffered(isDebug: Bool = AppDistribution.isDebug, isTestFlight: Bool) -> Bool { isDebug || isTestFlight }

    /// Nil when StoreKit could not answer (offline): the last answer stands.
    static func remember(isTestFlight: Bool?, defaults: UserDefaults = .standard) {
        guard let isTestFlight, defaults.bool(forKey: testFlightKey) != isTestFlight else { return }
        defaults.set(isTestFlight, forKey: testFlightKey)
    }
}

/// The choice of design as a view reads it: true only where the steel design is offered and turned on.
@propertyWrapper
struct SteelShown: DynamicProperty {
    @AppStorage(SteelPreview.key) private var isOn = SteelPreview.isOnAtFirst
    @AppStorage(SteelPreview.testFlightKey) private var isTestFlight = false

    var isOffered: Bool { SteelPreview.isOffered(isTestFlight: isTestFlight) }
    var wrappedValue: Bool { isOffered && isOn }
    var projectedValue: Binding<Bool> { $isOn }
}
