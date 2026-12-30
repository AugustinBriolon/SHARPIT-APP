import SwiftUI

/// « Ton souffle ? normal »: the condition the athlete declared, asked about after a session. The three
/// answers open from the word, and a sign to act on says who to see.
struct SteelHealthAsked: View {
    let asked: V1HealthCheckIn
    let answer: (V1HealthCheckIn.Answer) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            SteelItem(name: asked.question, mark: SteelEngraving(mark: .symbol(HealthGroundCatalog.entry(asked.key)?.symbolName ?? "heart"), ink: .rose, isLit: true)) {
                GlassMenu(asked.said?.label.lowercasedFirst ?? String(localized: "comment ?"), size: 16, choices: asked.answers.map { option in
                    SteelChoice(title: option.label, effect: option.detail, isChosen: option.id == asked.answered) { answer(option) }
                })
                // The menu keeps the label it opened from while it closes: a new word is a new one.
                .id(asked.answered)
            }
            if let advice = asked.advice {
                Text(advice).font(SteelType.label).lineSpacing(2).fixedSize(horizontal: false, vertical: true).padding(.bottom, 8).transition(.opacity)
            }
        }
    }
}
