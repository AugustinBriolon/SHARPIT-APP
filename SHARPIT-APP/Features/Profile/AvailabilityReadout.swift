import SwiftData
import SwiftUI

/// How the availability page words a day and turns « 07:30 » into a picker's date and back.
nonisolated enum AvailabilityReadout {
    static func dayName(_ weekday: Int) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = AppLanguage.locale
        let names = calendar.standaloneWeekdaySymbols
        return names.indices.contains(weekday) ? names[weekday].capitalized(with: AppLanguage.locale) : ""
    }

    /// 0 is « no gap kept ».
    static let gapChoices = [0, 2, 3, 4, 6]

    static func gapDetail(_ hours: Int?) -> String {
        guard let hours, hours > 0 else { return String(localized: "Deux séances peuvent s'enchaîner, un brick par exemple.") }
        return String(localized: "Au moins \(hours) h entre la fin de la première et le début de la seconde.")
    }

    /// « 07:30 » as today's 07:30, for a picker.
    static func date(_ clock: String, calendar: Calendar = .current) -> Date {
        let parts = clock.split(separator: ":").compactMap { Int($0) }
        guard parts.count == 2 else { return .now }
        return calendar.date(bySettingHour: parts[0], minute: parts[1], second: 0, of: .now) ?? .now
    }

    static func clock(_ date: Date, calendar: Calendar = .current) -> String {
        let parts = calendar.dateComponents([.hour, .minute], from: date)
        return String(format: "%02d:%02d", parts.hour ?? 0, parts.minute ?? 0)
    }
}
