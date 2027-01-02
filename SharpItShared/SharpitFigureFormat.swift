import Foundation

/// Figures as the app writes them, French-grouped: shared with the widgets so a kilocalorie or a
/// kilogram reads the same on the home screen as in the app.
nonisolated enum SharpitFigureFormat {
    private static let locale = AppLanguage.locale

    /// `2140` — whole kilocalories. A four-digit figure stays whole, as French typography
    /// allows: in the monospaced readout face the thin space took a full digit's width
    /// (« 1  328 »). Grouped from five digits on.
    static func kcal(_ value: Double?) -> String {
        guard let value, let whole = Int(exactly: value.rounded()) else { return "—" }
        guard abs(whole) >= 10_000 else { return "\(whole)" }
        return whole.formatted(.number.locale(locale))
    }

    /// `72,4` — one decimal.
    static func kilograms(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(1)).locale(locale))
    }

    /// `70 kg`, `68,5 kg` — a target: no trailing `,0`.
    static func target(_ value: Double) -> String {
        guard let whole = Int(exactly: value.rounded()) else { return String(localized: "— kg") }
        return (value.rounded() == value ? whole.formatted(.number.locale(locale)) : kilograms(value)) + " kg"
    }

    /// `−0,6 kg` — a change, signed, a true minus.
    static func kilogramChange(_ delta: Double) -> String {
        let magnitude = kilograms(abs(delta))
        if abs(delta) < 0.05 { return "stable" }
        return "\(delta < 0 ? "−" : "+")\(magnitude) kg"
    }

    /// `32,4` — kilometres, one decimal below a hundred, whole above.
    static func kilometers(_ value: Double) -> String {
        guard let whole = Int(exactly: value.rounded()) else { return "—" }
        return value >= 100
            ? whole.formatted(.number.locale(locale))
            : value.formatted(.number.precision(.fractionLength(1)).locale(locale))
    }

    /// `3 h 10`, `45 min` — a length of time.
    static func duration(minutes: Double) -> String {
        guard let total = Int(exactly: minutes.rounded()) else { return "—" }
        guard total >= 60 else { return "\(total) min" }
        let rest = total % 60
        return rest == 0 ? "\(total / 60) h" : "\(total / 60) h \(String(format: "%02d", rest))"
    }

    /// The same from seconds, the minute cut rather than rounded (« 59 min » until the hour is
    /// run); under a minute it says the seconds — `45 s` — rather than « 0 min ».
    static func duration(seconds: Double) -> String {
        guard let whole = Int(exactly: seconds.rounded(.towardZero)), whole >= 0 else { return "—" }
        return (1..<60).contains(whole) ? "\(whole) s" : duration(minutes: Double(whole / 60))
    }
}
