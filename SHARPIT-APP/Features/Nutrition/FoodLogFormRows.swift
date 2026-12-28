import SwiftUI

/// The rows the food log's forms share — a portion's figures, the grams with their presets, the
/// meal — so the portion picker and the entry editor read alike.

/// Reading a form's numbers the French way, within what the server accepts.
nonisolated enum FoodLogForm {
    static let maximumGrams = 5000.0

    /// A portion's weight: above zero, at most five kilograms.
    static func grams(_ text: String) -> Double? {
        guard let value = ProfileFieldFormat.parseDecimal(text), value <= maximumGrams else { return nil }
        return value
    }

    /// A figure that may be zero (a macro, kilocalories), within `range`; nil when invalid.
    static func amount(_ text: String, in range: ClosedRange<Double>) -> Double? {
        let normalized = text.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")
        guard let value = Double(normalized), range.contains(value) else { return nil }
        return value
    }

    /// An optional figure: empty is fine (nil inside), anything typed must be valid.
    static func optionalAmount(_ text: String, in range: ClosedRange<Double>) -> Double?? {
        text.trimmingCharacters(in: .whitespaces).isEmpty ? .some(nil) : amount(text, in: range).map { .some($0) }
    }
}
