import SwiftUI

/// A running clock for a Live Activity, always on one line.
///
/// On a dimmed (Always-On) screen the system drops the seconds and spells the time out
/// (« 13 minutes »), far wider than « 13:42 ». The size-dependent variant lets it pick
/// « 13 min » for the room it has, and scaling covers what still does not fit.
struct SharpitLiveTimerText: View {
    let interval: Range<Date>
    var countsDown = false
    /// Tests lower it to draw what the system draws on a dimmed screen.
    var maxPrecision: Duration = .seconds(1)

    var body: some View {
        Text(.currentDate, format: format)
            .textVariant(.sizeDependent)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
    }

    private var format: SystemFormatStyle.Timer {
        countsDown
            ? .init(countingDownIn: interval, showsHours: false, maxPrecision: maxPrecision)
            : .init(countingUpIn: interval, maxPrecision: maxPrecision)
    }
}
