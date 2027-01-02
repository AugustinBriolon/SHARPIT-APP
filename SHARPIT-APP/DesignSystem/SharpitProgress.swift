import SwiftUI

/// The arithmetic behind the progress readouts, kept pure so it is tested apart from drawing.
enum SharpitProgressMath {
    /// A fraction held to 0…1; a non-finite value reads as empty.
    static func clamped(_ fraction: Double) -> Double {
        guard fraction.isFinite else { return 0 }
        return min(max(fraction, 0), 1)
    }
}
