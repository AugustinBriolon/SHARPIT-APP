import Foundation

/// Reading and writing the values a profile field holds.
///
/// A threshold is stored as a number of seconds but entered as `4:15`, and a bedtime as
/// minutes after midnight but entered as `22:30`. These convert both ways, and mirror the
/// web's `profile-input-format.ts` so the same typing works on both platforms.
///
/// Separate from `ActivityFormat.pace`, which is display-only: it appends `/km` and rounds
/// for a readout, where a field has to round-trip exactly what the athlete typed.
nonisolated enum ProfileFieldFormat {
    /// `255` → `"4:15"`. Empty for a threshold that was never set.
    static func pace(_ secondsPerUnit: Double?) -> String {
        guard let secondsPerUnit, secondsPerUnit > 0 else { return "" }
        let total = Int(secondsPerUnit.rounded())
        return "\(total / 60):\(String(format: "%02d", total % 60))"
    }

    /// `1990-04-12`, the day the server's `@db.Date` reads.
    ///
    /// UTC, because that is the calendar the column stores: a local midnight in Paris is the
    /// previous day there. No time and no zone marker either — the web parses a birth date
    /// with `^(\d{4})-(\d{2})-(\d{2})$` and rejects anything longer.
    static func isoDay(_ date: Date?) -> String? {
        guard let date else { return nil }
        return date.formatted(.iso8601.year().month().day().dateSeparator(.dash))
    }

    /// One decimal, as a weight is weighed. The comma is the French decimal separator and
    /// is what the number pad offers, so it is read as well as written.
    static func decimal(_ value: Double?) -> String {
        guard let value, value > 0 else { return "" }
        return String(format: "%.1f", value).replacingOccurrences(of: ".", with: ",")
    }

    static func parseDecimal(_ text: String) -> Double? {
        let normalised = text
            .trimmingCharacters(in: .whitespaces)
            .replacingOccurrences(of: ",", with: ".")
        guard !normalised.isEmpty, let value = Double(normalised), value > 0 else { return nil }
        return value
    }
}
