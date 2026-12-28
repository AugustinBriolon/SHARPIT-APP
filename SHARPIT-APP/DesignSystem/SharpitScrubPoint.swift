import Charts
import SwiftUI

/// One measure on one day, as a scrubbable chart reads it.
struct SharpitScrubPoint: Identifiable, Equatable {
    let date: Date
    let value: Double

    var id: Date { date }

    /// The measure closest in time to where the finger is.
    static func nearest(_ points: [SharpitScrubPoint], to date: Date) -> SharpitScrubPoint? {
        points.min { abs($0.date.timeIntervalSince(date)) < abs($1.date.timeIntervalSince(date)) }
    }
}
