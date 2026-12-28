import SwiftUI

enum ActivityFormat {
    static func dayLabel(for date: Date) -> String {
        if Calendar.current.isDateInToday(date) { return String(localized: "Aujourd’hui") }
        if Calendar.current.isDateInYesterday(date) { return String(localized: "Hier") }
        let formatter = DateFormatter()
        formatter.locale = AppLanguage.locale
        formatter.setLocalizedDateFormatFromTemplate("EEEE d MMMM")
        return formatter.string(from: date)
    }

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

    /// Session load, in the words of the reading it is shown in (ADR 0006).
    ///
    /// Visible in both readings: the magnitude is not the barrier, the acronym is — so the
    /// essential reading keeps the number and calls it « charge », exactly as the web's
    /// `formatTrainingLoad` does.
    static func trainingLoad(_ load: Double, isExpertReading: Bool) -> String {
        let rounded = Int(exactly: load.rounded()) ?? 0
        return isExpertReading ? "\(rounded) TSS" : String(localized: "charge \(rounded)")
    }
}
