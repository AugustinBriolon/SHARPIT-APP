import SwiftUI

/// The arithmetic behind the progress readouts, kept pure so it is tested apart from drawing.
enum SharpitProgressMath {
    /// A fraction held to 0…1; a non-finite value reads as empty.
    static func clamped(_ fraction: Double) -> Double {
        guard fraction.isFinite else { return 0 }
        return min(max(fraction, 0), 1)
    }

    /// How far `current` has travelled from `start` toward `goal`, 0…1.
    /// Works both ways: a time going down toward a faster goal, a load going up.
    static func fraction(start: Double, current: Double, goal: Double) -> Double {
        guard goal != start else { return current == goal ? 1 : 0 }
        return clamped((current - start) / (goal - start))
    }
}
