import SwiftData
import SwiftUI

struct PracticedSportItem: Identifiable, Sendable {
    let id: String
    let label: String
    let subtitle: String
    let symbolName: String

    var image: Image { Image(sharpitSymbol: symbolName) }
}

enum PracticedSportCatalog {
    static let endurance: [PracticedSportItem] = [
        PracticedSportItem(id: "run", label: String(localized: "Course à pied"), subtitle: String(localized: "Route, trail et piste"), symbolName: "figure.run"),
        PracticedSportItem(id: "bike", label: String(localized: "Cyclisme / Vélo"), subtitle: String(localized: "Route, gravel et home-trainer"), symbolName: "bicycle"),
        PracticedSportItem(id: "swim", label: String(localized: "Natation"), subtitle: String(localized: "Bassin et eau libre"), symbolName: "figure.pool.swim"),
        PracticedSportItem(id: "triathlon", label: String(localized: "Triathlon"), subtitle: String(localized: "Enchaînements multi-disciplines"), symbolName: SharpitCustomSymbol.triathlon)
    ]

    static let complementary: [PracticedSportItem] = [
        PracticedSportItem(id: "strength", label: String(localized: "Musculation"), subtitle: String(localized: "Force, PPG et gainage"), symbolName: "figure.strengthtraining.traditional"),
        PracticedSportItem(id: "mobility", label: String(localized: "Mobilité"), subtitle: String(localized: "Amplitude articulaire"), symbolName: "figure.yoga"),
        PracticedSportItem(id: "stretching", label: String(localized: "Étirements"), subtitle: String(localized: "Souplesse et récupération"), symbolName: "figure.cooldown"),
        PracticedSportItem(id: "hike", label: String(localized: "Randonnée"), subtitle: String(localized: "Une sortie longue et facile le week-end"), symbolName: "figure.hiking")
    ]

    /// Catalog order — the order the web stores (`uniqueOrdered` in `practiced-sports/catalog.ts`).
    static let all: [PracticedSportItem] = endurance + complementary

    static func hasEnduranceSport(_ sports: some Collection<String>) -> Bool {
        endurance.contains { sports.contains($0.id) }
    }

    /// What a plan can be built on: an endurance sport, or strength alone (SHARPIT ADR-086).
    /// Mobility or stretching alone is not a programme.
    static func isPlannable(_ sports: some Collection<String>) -> Bool {
        hasEnduranceSport(sports) || sports.contains("strength")
    }

    /// Strength without endurance: no race, no thresholds.
    static func isStrengthOnly(_ sports: some Collection<String>) -> Bool {
        !hasEnduranceSport(sports) && sports.contains("strength")
    }

    /// Known ids only, deduplicated, in catalog order.
    static func ordered(_ sports: some Collection<String>) -> [String] {
        all.map(\.id).filter { sports.contains($0) }
    }

    /// The inventory tabs a selection opens — triathlon counts for its three legs, stretching
    /// shares the mobility kit. Nothing selected shows every tab rather than none.
    static func equipmentSports(for sports: Set<String>) -> [EquipmentSport] {
        guard !sports.isEmpty else { return EquipmentSport.allCases }
        return EquipmentSport.allCases.filter { sport in
            switch sport {
            case .run: sports.contains("run") || sports.contains("triathlon")
            case .bike: sports.contains("bike") || sports.contains("triathlon")
            case .swim: sports.contains("swim") || sports.contains("triathlon")
            case .strength: sports.contains("strength")
            case .mobility: sports.contains("mobility") || sports.contains("stretching")
            }
        }
    }
}

/// One piece of equipment as a line: its drawing, what it is, what it changes for the coach, and
/// a switch that says whether it is owned.
struct EquipmentChoiceRow: View {
    let item: EquipmentCatalogItem
    let isOwned: Bool
    let onToggle: () -> Void

    var body: some View {
        EquipmentLine(title: item.label, detail: item.impact, isOn: isOwned, onChange: { _ in onToggle() }) {
            EquipmentTile(imageName: item.imageName, symbol: item.symbolName)
        }
    }
}

/// A line of the kit: a tile, a name, what it changes, and the system's switch (the athlete's
/// call, 2026-11-24, over the words « Oui » / « Non »).
private struct EquipmentLine<Tile: View>: View {
    let title: String
    let detail: String
    let isOn: Bool
    let onChange: (Bool) -> Void
    @ViewBuilder let tile: Tile

    var body: some View {
        Toggle(isOn: Binding(get: { isOn }, set: { value in SharpitMotion.run(SharpitMotion.selection) { onChange(value) } })) {
            HStack(alignment: .center, spacing: SharpitSpacing.sm) {
                tile
                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                        .font(SharpitTypography.system(size: 16, weight: .regular, relativeTo: .callout))
                        .foregroundStyle(SharpitColor.foreground)
                    Text(detail)
                        .font(SharpitTypography.meta)
                        .foregroundStyle(SharpitColor.slate)
                        .fixedSize(horizontal: false, vertical: true)
                        .multilineTextAlignment(.leading)
                }
            }
        }
        .padding(.vertical, 14)
    }
}

/// A line's tile: the item's drawing, or a glyph on the neutral tile where there is none.
private struct EquipmentTile: View {
    var imageName: String?
    let symbol: String

    @ScaledMetric(relativeTo: .callout) private var side: CGFloat = 60
    @Environment(\.colorScheme) private var colorScheme
    private static let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)

    var body: some View {
        Group {
            if let drawing = imageName.flatMap(UIImage.init(named:)) {
                Image(uiImage: drawing)
                    .resizable()
                    .scaledToFill()
                    // The drawings are opaque, on white: the tile is their paper in both appearances,
                    // softened in the dark so it does not glow (HIG, Dark Mode).
                    .background(Color.white)
                    .colorMultiply(colorScheme == .dark ? Color(white: 0.82) : .white)
            } else {
                Image(systemName: symbol)
                    .font(.system(size: 22, weight: .regular))
                    .foregroundStyle(SharpitColor.foreground)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(SharpitColor.tile)
            }
        }
        .frame(width: side, height: side)
        .clipShape(Self.shape)
        .overlay { Self.shape.strokeBorder(SharpitColor.divider, lineWidth: 1) }
        .accessibilityHidden(true)
    }
}
