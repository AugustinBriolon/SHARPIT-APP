import Foundation

/// A usual portion of a journal amount: what it is, what it adds.
struct JournalAmountPortion: Identifiable {
    let id: String
    let label: String
    let symbol: String
    let delta: Int
}

/// The usual cups and glasses of a journal amount, added in one touch.
struct JournalAmount {
    let portions: [JournalAmountPortion]
    let portionLabel: (JournalAmountPortion) -> String

    static let caffeine = JournalAmount(
        portions: [
            .init(id: "tea", label: String(localized: "Thé"), symbol: "🍵", delta: 40),
            .init(id: "espresso", label: String(localized: "Expresso"), symbol: "☕️", delta: 60),
            .init(id: "energy", label: String(localized: "Énergie"), symbol: "🥤", delta: 80),
            .init(id: "filter", label: String(localized: "Filtre"), symbol: "🫗", delta: 100),
            .init(id: "double", label: String(localized: "Double expresso"), symbol: "⚡️", delta: 120),
        ],
        portionLabel: { "+ \(JournalAmountFormat.milligrams($0.delta))" }
    )

    static let hydration = JournalAmount(
        portions: [
            .init(id: "glass", label: String(localized: "Verre d'eau"), symbol: "🥛", delta: 250),
            .init(id: "mug", label: String(localized: "Grande tasse"), symbol: "☕️", delta: 350),
            .init(id: "small_bottle", label: String(localized: "Petite bouteille"), symbol: "🧴", delta: 500),
            .init(id: "flask", label: String(localized: "Gourde sport"), symbol: "🚰", delta: 750),
            .init(id: "liter", label: String(localized: "Bouteille 1 L"), symbol: "💧", delta: 1000),
        ],
        portionLabel: { "+ \(JournalAmountFormat.volume($0.delta))" }
    )
}
