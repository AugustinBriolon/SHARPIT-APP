import CoreHaptics
import Foundation

/// The app's haptics, played through Core Haptics: a notch under the finger, and a win — a record,
/// a check-in done, a full day — felt as a short rising double tap (the athlete's call, 2026-11-29,
/// lifting « a success is only seen »). A tap, a choice or a send stays silent.
///
/// Not `UIFeedbackGenerator`, nor SwiftUI's `sensoryFeedback` which rides on it: on the athlete's
/// iPhone neither played anything, anywhere in the app — the value under the height ruler changed
/// on every notch and nothing was felt — while a Core Haptics transient, fired the same way, was.
/// One engine, started on demand and restarted when the system stops or resets it.
enum SharpitHaptics {
    enum Kind {
        /// A notch passed under the finger — a ruler, painted days, a curve scrubbed; `major` on
        /// the tens.
        case notch(major: Bool)
        /// A choice stepping under a grip that is held for long: barely there, a little more where it matters.
        case tick(isMarked: Bool)
        /// A point passed while a graph is only read: a breath, and never a buzz when the finger goes fast.
        case point
        /// A win the screen is showing: two taps, the second firmer.
        case success
    }

    private static var lastPoint = Date.distantPast

    static func play(_ kind: Kind) {
        switch kind {
        case .notch(let major): HapticEngine.shared.transient(intensity: major ? 1 : 0.7, sharpness: major ? 0.8 : 0.6)
        case .tick(let isMarked): HapticEngine.shared.transient(intensity: isMarked ? 0.55 : 0.3, sharpness: 0.4)
        case .point:
            guard Date.now.timeIntervalSince(lastPoint) > 0.05 else { return }
            lastPoint = .now
            HapticEngine.shared.transient(intensity: 0.2, sharpness: 0.25)
        case .success: HapticEngine.shared.pattern([(0, 0.55, 0.4), (0.11, 1, 0.7)])
        }
    }

    /// Starts the engine before a gesture, so the first notch is not late.
    static func prepare() {
        HapticEngine.shared.start()
    }
}

/// The shared Core Haptics engine. Transients only; silent where the hardware has none.
private final class HapticEngine {
    static let shared = HapticEngine()

    private let engine: CHHapticEngine?
    private var isRunning = false

    private init() {
        guard CHHapticEngine.capabilitiesForHardware().supportsHaptics,
              let engine = try? CHHapticEngine()
        else {
            engine = nil
            return
        }
        engine.isAutoShutdownEnabled = true
        engine.playsHapticsOnly = true
        self.engine = engine
        engine.stoppedHandler = { [weak self] _ in self?.isRunning = false }
        engine.resetHandler = { [weak self] in
            self?.isRunning = false
            self?.start()
        }
    }

    func start() {
        guard let engine, !isRunning else { return }
        do {
            try engine.start()
            isRunning = true
        } catch {
            isRunning = false
        }
    }

    func transient(intensity: Float, sharpness: Float) {
        pattern([(0, intensity, sharpness)])
    }

    /// Transients at their times (seconds), each with its intensity and sharpness.
    func pattern(_ taps: [(time: Double, intensity: Float, sharpness: Float)]) {
        guard let engine else { return }
        start()
        let events = taps.map { tap in
            CHHapticEvent(
                eventType: .hapticTransient,
                parameters: [
                    CHHapticEventParameter(parameterID: .hapticIntensity, value: tap.intensity),
                    CHHapticEventParameter(parameterID: .hapticSharpness, value: tap.sharpness),
                ],
                relativeTime: tap.time
            )
        }
        do {
            let pattern = try CHHapticPattern(events: events, parameters: [])
            try engine.makePlayer(with: pattern).start(atTime: CHHapticTimeImmediate)
        } catch {
            // Stopped between the check and the play: start again for the next one.
            isRunning = false
        }
    }
}
