import SwiftUI

enum SharpitMotion {
    static let revealResponse: Double = 0.32
    /// Critically damped — settle without bounce. Underdamped springs (~0.8) stay reserved
    /// for momentum-driven paths (DaySwipe flick, velocity sheet dismiss).
    static let revealDamping: Double = 1.0
    static let fadeDuration: TimeInterval = 0.28
    /// How content comes onto a screen: a quiet fade over a few points of rise, no spring. An
    /// arrival that bounced, travelled far or fell in one piece after another read as cheap
    /// (the athlete's remark, 2026-11-18); a ring filling is the only thing that takes its time.
    static let arrivalDuration: TimeInterval = 0.24
    static let arrivalTravel: CGFloat = 6
    static let staggerStep: TimeInterval = 0.048
    static let countUpDuration: TimeInterval = 0.42
    static let gaugeFillDuration: TimeInterval = 0.72
    /// Past this many items a stagger stops adding delay: a long list would otherwise
    /// keep its last rows invisible for more than a second.
    static let maxStaggeredItems = 6
    static let selectionResponse: Double = 0.24
    /// Critically damped — see `revealDamping`.
    static let selectionDamping: Double = 1.0

    /// Reduce-motion gate for non-View helpers (`run`, `staggerDelay`, static animations).
    /// Views should prefer `@Environment(\.accessibilityReduceMotion)` so they update when
    /// the setting flips; `UIAccessibility` stays here because these APIs are callable
    /// outside a View hierarchy.
    static var reduceMotion: Bool {
        UIAccessibility.isReduceMotionEnabled
    }

    /// Any curve a screen tunes itself (a map's spring, a streaming caret), near-instant under
    /// Reduce Motion as the named ones are.
    static func gated(_ animation: Animation) -> Animation {
        reduceMotion ? .easeOut(duration: 0.01) : animation
    }

    static var reveal: Animation {
        if reduceMotion {
            return .easeOut(duration: 0.01)
        }
        return .spring(response: revealResponse, dampingFraction: revealDamping)
    }

    static var arrival: Animation {
        if reduceMotion {
            return .easeOut(duration: 0.01)
        }
        return .easeOut(duration: arrivalDuration)
    }

    static var fade: Animation {
        if reduceMotion {
            return .easeOut(duration: 0.01)
        }
        return .easeOut(duration: fadeDuration)
    }

    /// Overnight gauges: empty → filled with a smooth ease-in-out.
    static var gaugeFill: Animation {
        if reduceMotion {
            return .easeOut(duration: 0.01)
        }
        return .easeInOut(duration: gaugeFillDuration)
    }

    /// A control following the finger — segmented answers, chips. Faster than `reveal`
    /// because the athlete is waiting on it, not watching it.
    static var selection: Animation {
        if reduceMotion {
            return .easeOut(duration: 0.01)
        }
        return .spring(response: selectionResponse, dampingFraction: selectionDamping)
    }

    /// The system keyboard's own curve (UIKit's keyboard spring), for what rides on it: the
    /// composer opening and closing as the keyboard comes and goes. Never gated: Reduce Motion
    /// does not stop the keyboard sliding, and a composer snapping beside it read as the
    /// keyboard itself closing without animation (the athlete's remark, 2026-12-19).
    static let keyboard = Animation.interpolatingSpring(mass: 3, stiffness: 1000, damping: 500, initialVelocity: 0)

    static func staggerDelay(index: Int) -> TimeInterval {
        reduceMotion ? 0 : Double(min(max(index, 0), maxStaggeredItems)) * staggerStep
    }

    static func run(_ animation: Animation = reveal, _ body: () -> Void) {
        if reduceMotion {
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction, body)
        } else {
            withAnimation(animation, body)
        }
    }
}
