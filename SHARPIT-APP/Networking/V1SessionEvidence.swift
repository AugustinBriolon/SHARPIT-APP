import Foundation

/// One figure of a session before and after a morning change, worded by the server: the blocks,
/// their target, the length, the load.
nonisolated struct V1SessionChangeRow: Codable, Sendable, Hashable {
    var label: String
    var from: String
    var to: String
    /// « +18 % », on a figure whose two sides compare.
    var delta: String? = nil
}

/// A figure the body gave that morning, against the athlete's own range: the proof of a change.
nonisolated struct V1BodySignal: Codable, Sendable, Hashable {
    enum Status: String, Codable, Sendable { case good = "GOOD", low = "LOW", high = "HIGH" }

    /// One morning's measure, in minutes for sleep, 0 or 1 for hard work.
    struct Day: Codable, Sendable, Hashable {
        /// yyyy-MM-dd.
        var day: String
        var value: Double
    }

    var label: String
    var value: String
    var reference: String
    var status: Status
    /// « HRV_TREND », « SLEEP »…: how the measures read.
    var key: String? = nil
    /// The measures behind the figure, oldest first; nil where there is nothing to draw.
    var days: [Day]? = nil
    /// The athlete's range in the unit of `days`; a side is nil where the range is open.
    var low: Double? = nil
    var high: Double? = nil
}

/// An endurance session before and after a change, as it is drawn (SHARPIT ADR-200).
nonisolated struct V1SessionShapes: Codable, Sendable, Hashable {
    /// As wide as it lasts, as tall as a minute of it costs: a session's area is its load.
    struct Step: Codable, Sendable, Hashable {
        var seconds: Double
        var cost: Double
        /// Tempo or above.
        var isWork: Bool
    }

    var from: [Step]
    var to: [Step]
}
