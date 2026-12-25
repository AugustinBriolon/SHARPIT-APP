import Foundation

/// The date shapes the API sends and reads, in one place: an instant (ISO 8601, with or without
/// fractional seconds) and a day (`yyyy-MM-dd`). Each reader keeps the time zone it always had;
/// only the parsing and formatting live here, so a format change lands once.
nonisolated enum APIDate {
    /// Gregorian in the athlete's time zone: the day as their calendar shows it.
    static var localCalendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        return calendar
    }

    /// Gregorian in UTC: a day the server keeps as UTC midnight.
    static var utcCalendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        return calendar
    }

    // Styles are values: a formatter was built for every date read, thousands of them for a year of series.
    private static let fractional = Date.ISO8601FormatStyle(includingFractionalSeconds: true)
    private static let plain = Date.ISO8601FormatStyle()

    /// An instant, with or without fractional seconds.
    static func instant(_ text: String) -> Date? {
        if text.utf8.last == UInt8(ascii: "Z") {
            if let date = try? (text.utf8.contains(UInt8(ascii: ".")) ? fractional : plain).parse(text) { return date }
        }
        return offsetInstant(text)
    }

    /// The rare instant written with an offset (`+02:00`), or not an instant at all.
    private static func offsetInstant(_ text: String) -> Date? {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = formatter.date(from: text) { return date }
        formatter.formatOptions = [.withInternetDateTime]
        return formatter.date(from: text)
    }

    /// An instant as the API writes it: with milliseconds, in UTC.
    static func string(from date: Date) -> String { fractional.format(date) }

    /// A `yyyy-MM-dd` day, read at its midnight in `calendar`'s time zone; nil when it does not parse.
    static func day(_ text: String, calendar: Calendar = localCalendar) -> Date? {
        let digits = Array(text.utf8)
        guard digits.count == 10, digits[4] == UInt8(ascii: "-"), digits[7] == UInt8(ascii: "-") else { return nil }
        func number(_ range: Range<Int>) -> Int? {
            digits[range].reduce(0 as Int?) { sum, digit in
                (UInt8(ascii: "0")...UInt8(ascii: "9")).contains(digit) ? sum.map { $0 * 10 + Int(digit - UInt8(ascii: "0")) } : nil
            }
        }
        guard let year = number(0..<4), let month = number(5..<7), let day = number(8..<10) else { return nil }
        let parts = DateComponents(year: year, month: month, day: day)
        // The 30th of February is no day: a calendar would roll it over.
        guard let date = calendar.date(from: parts), calendar.dateComponents([.year, .month, .day], from: date) == parts else { return nil }
        return date
    }

    /// A day as `yyyy-MM-dd` in `calendar`'s time zone.
    static func dayString(_ date: Date, calendar: Calendar = localCalendar) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        func padded(_ value: Int?, _ width: Int) -> String {
            let text = String(value ?? 0)
            return String(repeating: "0", count: max(0, width - text.count)) + text
        }
        return "\(padded(parts.year, 4))-\(padded(parts.month, 2))-\(padded(parts.day, 2))"
    }
}
