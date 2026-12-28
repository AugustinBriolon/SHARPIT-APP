import SwiftUI

/// How the journal words an amount.
nonisolated enum JournalAmountFormat {
    static func milligrams(_ mg: Int) -> String { "\(mg) mg" }

    /// « 25 cl » under a litre, « 1,25 L » above.
    static func volume(_ millilitres: Int, locale: Locale = .current) -> String {
        guard millilitres >= 1_000 else { return "\(millilitres / 10) cl" }
        return (Double(millilitres) / 1_000).formatted(.number.precision(.fractionLength(0...2)).locale(locale)) + " L"
    }
}
