import SwiftUI

/// What the athlete shows of their body: one plate of steel, sent as a picture or as words.
struct SteelSharePage: View {
    let store: SteelBodyStore
    let back: String

    @State private var picked: SanteShareCard?
    @State private var picture: Image?
    @Environment(\.displayScale) private var displayScale

    var body: some View {
        let cards = store.overview.map(SanteShareCard.available) ?? []
        let card = picked ?? cards.first
        SteelLeaf(small: String(localized: "Partager"), back: back) {
            if let overview = store.overview, let card {
                SteelAsk(lead: String(localized: "Montrer"), word: Self.name(card) + ".", choices: cards.map { option in
                    SteelChoice(title: Self.name(option).capitalizedFirst, isChosen: option == card) { withAnimation(.smooth) { picked = option } }
                })
                .padding(.top, 8)
                SteelShareCard(reading: SanteShareReadout.reading(card, overview), facts: Self.facts(overview))
                    .clipShape(.rect(cornerRadius: 34))
                    // As it is sent, whatever the phone's own look.
                    .environment(\.colorScheme, .light)
                    .shadow(color: .black.opacity(0.3), radius: 18, y: 10)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 24)
                    .accessibilityElement(children: .combine)
                ShareLink(item: SanteReadout.shareText(overview)) { SteelSoftLabel(title: String(localized: "En texte")) }
                    .buttonStyle(.plain).glassEffect(.regular.interactive(), in: .capsule)
                    .frame(maxWidth: .infinity).padding(.top, 28)
            } else {
                SteelSentence(String(localized: "Rien à montrer pour l’instant."), size: 26).padding(.top, 8)
            }
        } action: {
            if let picture, let card {
                ShareLink(item: picture, preview: SharePreview(card.title, image: picture)) { Text("Envoyer") }.buttonStyle(.steelCold)
            } else {
                Spacer(minLength: 0)
            }
        }
        .task(id: card) { if let overview = store.overview, let card { draw(card, overview) } }
    }

    private static func facts(_ overview: V1HealthOverview) -> [(name: String, value: String)] {
        [V1HealthMarker.Key.restingHr, .vo2max, .sleep].compactMap { key in
            overview.marker(key).map { (key == .restingHr ? String(localized: "pouls") : key == .sleep ? String(localized: "sommeil") : "VO₂max", SanteReadout.value($0).text) }
        }
    }

    private static func name(_ card: SanteShareCard) -> String {
        switch card {
        case .summary: String(localized: "mon bilan")
        case .age: String(localized: "mon âge du corps")
        case .vo2max: String(localized: "mon souffle")
        }
    }

    private func draw(_ card: SanteShareCard, _ overview: V1HealthOverview) {
        let renderer = ImageRenderer(content: SteelShareCard(reading: SanteShareReadout.reading(card, overview), facts: Self.facts(overview)).clipShape(.rect(cornerRadius: 34)).environment(\.colorScheme, .light))
        renderer.scale = max(3, displayScale)
        picture = renderer.uiImage.map(Image.init(uiImage:))
    }
}

/// The plate itself: the knot, one figure, what it means, three facts.
struct SteelShareCard: View {
    let reading: SanteShareReadout.Reading
    let facts: [(name: String, value: String)]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SteelKnot(size: 44, isStill: true)
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(reading.value).font(SteelType.font(84)).tracking(-4.4)
                Text(reading.unit).font(SteelType.font(20))
            }
            .lineLimit(1).minimumScaleFactor(0.5).padding(.top, 30)
            Text(reading.title).font(SteelType.font(19))
            if let note = reading.note { Text(note).font(SteelType.note).opacity(0.78).padding(.top, 2) }
            Spacer(minLength: 16)
            HStack(alignment: .top, spacing: 12) {
                ForEach(Array(facts.enumerated()), id: \.offset) { SteelFact(value: $1.value, name: $1.name) }
            }
        }
        .padding(26)
        .frame(width: 330, height: 440, alignment: .topLeading)
        .background { SteelPlate() }
        .foregroundStyle(.primary)
        .dynamicTypeSize(.large)
    }
}
