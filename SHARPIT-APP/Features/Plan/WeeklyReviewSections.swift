import Foundation

/// The coach's weekly review split into what the screen shows at a glance: what went well, what
/// to watch, next week — and the two narrative paragraphs, kept for the full reading. Read from
/// the markdown's fixed headings (the web's `weekly-review.ts` prompt); a review written before
/// the split keeps its combined list as `mixed`.
nonisolated struct WeeklyReviewSections: Equatable, Sendable {
    var wins: [String] = []
    var watch: [String] = []
    /// A review from before « Ce qui a bien marché » and « À surveiller » were separate.
    var mixed: [String] = []
    /// « Focus semaine prochaine »: the quality to aim for, in the coach's words.
    var nextWeek: [String] = []
    /// « Une action »: the one thing to do first.
    var actions: [String] = []
    var narrative: [(title: String, text: String)] = []

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.wins == rhs.wins && lhs.watch == rhs.watch && lhs.mixed == rhs.mixed
            && lhs.nextWeek == rhs.nextWeek && lhs.actions == rhs.actions && lhs.narrative.map(\.title) == rhs.narrative.map(\.title)
            && lhs.narrative.map(\.text) == rhs.narrative.map(\.text)
    }

    init(markdown: String) {
        var heading = ""
        for block in SharpitMarkdown.blocks(from: markdown) {
            switch block {
            case .heading(_, let text):
                heading = text
            case .bulleted(let items), .numbered(let items):
                append(items.map(Self.plain), under: heading)
            case .paragraph(let text):
                if Self.isNextWeek(heading) {
                    nextWeek.append(Self.plain(text))
                    continue
                }
                let title = heading.isEmpty ? String(localized: "Bilan") : heading
                if let index = narrative.firstIndex(where: { $0.title == title }) {
                    narrative[index].text += "\n\n" + text
                } else {
                    narrative.append((title, text))
                }
            default:
                break
            }
        }
    }

    private mutating func append(_ items: [String], under heading: String) {
        let key = heading.lowercased()
        // The coach writes these headings in the athlete's language (French or English).
        if key.contains("bien marché") || key.contains("went well") {
            wins += items
        } else if key.contains("surveiller") || key.contains("watch") {
            watch += items
        } else if Self.isNextWeek(heading) {
            nextWeek += items
        } else if key.contains("action") {
            actions += items
        } else {
            mixed += items
        }
    }

    private static func isNextWeek(_ heading: String) -> Bool {
        let key = heading.lowercased()
        return key.contains("semaine prochaine") || key.contains("next week")
    }

    /// Markdown emphasis off: the lists are read as plain facts on coloured cards.
    private static func plain(_ text: String) -> String {
        text.replacingOccurrences(of: "**", with: "").trimmingCharacters(in: .whitespaces)
    }
}
