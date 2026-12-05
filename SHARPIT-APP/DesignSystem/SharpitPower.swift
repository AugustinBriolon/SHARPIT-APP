import Foundation
import Observation

/// Low Power Mode, followed live (the athlete's call, 2026-12-05): an athlete who saves their
/// battery gets an app that stops what moves on its own — the mannequin's loop, confetti, a
/// drifting wash, a breathing mark — while what answers the finger keeps its short motion.
/// Read `SharpitPower.shared.isLow` from a view body: Observation redraws it when the mode flips.
/// `SharpitMotion.isCalm` joins it to Reduce Motion for code outside a view.
@MainActor @Observable
final class SharpitPower {
    static let shared = SharpitPower()

    private(set) var isLow = ProcessInfo.processInfo.isLowPowerModeEnabled
    @ObservationIgnored private var observer: NSObjectProtocol?

    private init() {
        observer = NotificationCenter.default.addObserver(
            forName: .NSProcessInfoPowerStateDidChange, object: nil, queue: .main
        ) { _ in
            MainActor.assumeIsolated {
                SharpitPower.shared.isLow = ProcessInfo.processInfo.isLowPowerModeEnabled
            }
        }
    }
}

extension SharpitMotion {
    /// Continuous or decorative motion should rest: Reduce Motion is on, or Low Power Mode.
    @MainActor static var isCalm: Bool {
        reduceMotion || SharpitPower.shared.isLow
    }
}
