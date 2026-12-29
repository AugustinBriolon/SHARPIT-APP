import SwiftUI

/// When and where a session was.
enum SteelMomentLines {
    /// « 25 décembre 2026, de 11 h 13 à 11 h 39 », and nothing more: the place made the head heavy (the athlete, 2026-12-29).
    static func time(of detail: V1ActivityDetail) -> String {
        let day = detail.date.sharpitFormatted(.dateTime.day().month(.wide).year()), start = hour(of: detail.date)
        guard let seconds = detail.duration, seconds > 0 else { return "\(day), \(start)" }
        return String(localized: "\(day), de \(start) à \(hour(of: detail.date.addingTimeInterval(seconds)))")
    }

    /// « 18 h 31 ».
    static func hour(of date: Date) -> String {
        let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
        return SteelWords.clock(Double(parts.hour ?? 0) + Double(parts.minute ?? 0) / 60)
    }
}
