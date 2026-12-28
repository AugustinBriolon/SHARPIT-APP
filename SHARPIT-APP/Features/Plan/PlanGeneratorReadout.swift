import SwiftUI

enum PlanGeneratorReadout {
    /// What the teaser says: a spent free week names the day the next one opens.
    static func proMessage(freeWeekNextAt: Date?, locale: Locale = AppLanguage.locale) -> String {
        guard let freeWeekNextAt else {
            return String(localized: "Le coach écrit ta semaine et la réajuste quand ta forme change. Tes séances déjà au plan restent à toi.")
        }
        let day = freeWeekNextAt.formatted(.dateTime.day().month(.wide).locale(locale))
        return String(localized: "Ta semaine offerte du mois est utilisée, la prochaine s'ouvre le \(day). Avec Pro, le coach écrit chaque semaine et la réajuste quand ta forme change.")
    }

    static var asks: [String] {
        [
            String(localized: "Plus léger"),
            String(localized: "Séances courtes"),
            String(localized: "Week-end libre"),
            String(localized: "Sans course à pied"),
        ]
    }

    private static func parts(_ focus: String) -> [String] {
        focus.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }

    static func holds(_ ask: String, in focus: String) -> Bool {
        parts(focus).contains { $0.localizedCaseInsensitiveCompare(ask) == .orderedSame }
    }

    /// Adds the ask to what is typed, or takes it back out; the athlete's own words stay.
    static func toggling(_ ask: String, in focus: String) -> String {
        guard holds(ask, in: focus) else { return (parts(focus) + [ask]).joined(separator: ", ") }
        return parts(focus).filter { $0.localizedCaseInsensitiveCompare(ask) != .orderedSame }.joined(separator: ", ")
    }

    /// How far ahead the coach writes, as the choice reads.
    static func span(_ days: Int) -> String {
        switch days {
        case 7: String(localized: "1 semaine")
        case 14: String(localized: "2 semaines")
        default: String(localized: "\(days) jours")
        }
    }
}
