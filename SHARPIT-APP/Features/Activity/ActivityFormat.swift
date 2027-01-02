import SwiftUI

enum ActivityFormat {
    static func duration(_ seconds: Double) -> String {
        SharpitFigureFormat.duration(seconds: seconds)
    }

    static func pace(_ seconds: Double) -> String {
        "\(paceClock(seconds))/km"
    }

    /// « 27,4 » — a ride's average speed in km/h, without its unit.
    static func speedKmh(distanceM: Double, duration: Double) -> String {
        let kmh = distanceM / duration * 3.6
        guard duration > 0, kmh >= 0, Int(exactly: kmh.rounded()) != nil else { return "—" }
        return String(format: "%.1f", kmh).replacingOccurrences(of: ".", with: AppLanguage.decimalMark)
    }

    /// « 1'46" » — a pace without its unit, for a readout that sets the unit apart (/km, /100 m).
    static func paceClock(_ seconds: Double) -> String {
        guard let rounded = Int(exactly: seconds.rounded()), rounded >= 0 else { return "—" }
        return "\(rounded / 60)'\(String(format: "%02d", rounded % 60))\""
    }
}
