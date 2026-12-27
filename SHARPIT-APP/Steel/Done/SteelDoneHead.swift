import SwiftUI

/// When and where a session was.
enum SteelMomentLines {
    /// « Vendredi 25 décembre, de 11 h 13 à 11 h 39 ».
    static func time(of detail: V1ActivityDetail) -> String {
        let day = detail.date.sharpitFormatted(.dateTime.weekday(.wide).day().month(.wide)).capitalizedFirst, start = hour(of: detail.date)
        guard let seconds = detail.duration, seconds > 0 else { return "\(day), \(start)" }
        return String(localized: "\(day), de \(start) à \(hour(of: detail.date.addingTimeInterval(seconds)))")
    }

    /// « Vincennes, 11 °C »; a weather noted by hand is said as it was written.
    static func place(of detail: V1ActivityDetail) -> String? {
        guard let raw = detail.weather else { return nil }
        let weather = V1ActivityWeather(rawValue: raw)
        let said = [weather.city, weather.temperature.map { "\(Int($0.rounded())) °C" }, weather.note].compactMap(\.self).filter { !$0.isEmpty }
        return said.isEmpty ? nil : said.joined(separator: ", ")
    }

    /// « 18 h 31 ».
    static func hour(of date: Date) -> String {
        let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
        return SteelWords.clock(Double(parts.hour ?? 0) + Double(parts.minute ?? 0) / 60)
    }
}
