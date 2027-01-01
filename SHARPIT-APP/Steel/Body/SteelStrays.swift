import Foundation

/// Readings that cannot be the athlete's: a resting heart at 143 on a day the watch was not worn at night, someone else
/// on the scale. They leave the drawing, never the data.
nonisolated enum SteelStrays {
    /// Without the points further than `share` from the median of the `around` nearest, or of them all.
    static func dropped(_ points: [CorpsPoint], beyond share: Double, around: Int? = nil) -> [CorpsPoint] {
        guard points.count > 4 else { return points }
        let values = points.map(\.value), whole = around == nil ? median(values) : 0
        return points.enumerated().compactMap { index, point in
            let middle = around.map { near in
                let from = min(max(0, index - near / 2), max(0, values.count - near))
                return median(Array(values[from..<min(values.count, from + near)]))
            } ?? whole
            return abs(point.value - middle) <= share * middle ? point : nil
        }
    }

    static func median(_ values: [Double]) -> Double {
        let sorted = values.sorted(), half = sorted.count / 2
        guard !sorted.isEmpty else { return 0 }
        return sorted.count.isMultiple(of: 2) ? (sorted[half - 1] + sorted[half]) / 2 : sorted[half]
    }

    /// What a year of resting hearts, and years of weighings, hold of the athlete.
    static func pulse(_ points: [CorpsPoint]) -> [CorpsPoint] { dropped(points, beyond: 0.3) }
    static func weight(_ points: [CorpsPoint]) -> [CorpsPoint] { dropped(points, beyond: 0.1, around: 9) }
}
