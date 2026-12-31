import SwiftUI

/// What an exercise is done with, as its name says and its picture draws: never the catalog's word,
/// which called a dumbbell squat a barbell one (docs/adr/0114).
struct ExerciseKit: Equatable {
    struct Item: Identifiable, Equatable {
        /// The id of « Ton matériel » when the athlete can own it: its drawing is that page's.
        let id: String
        let label: String
        let symbol: String

        var imageName: String { "Equipment/\(id)" }
    }

    let items: [Item]

    /// « Haltères et banc », « Aucun matériel »; `inside` a sentence, « haltères et banc ».
    func words(inside: Bool = false) -> String {
        guard !items.isEmpty else { return inside ? String(localized: "aucun matériel") : String(localized: "Aucun matériel") }
        return items.enumerated().map { index, item in
            // « TRX » is a name: it keeps its capitals.
            item.label.prefix(2).allSatisfy(\.isUppercase) || (index == 0 && !inside) ? item.label : item.label.lowercasedFirst
        }
        .formatted(.list(type: .and))
    }

    /// Nil when neither the name nor a picture says anything: « no gear » would be a guess.
    init?(name: String, catalogId: String? = nil) {
        let folded = ExerciseMediaCatalog.normalize(name)
        let key = ExerciseMotionLibrary.key(catalogId: catalogId, name: name)
        let motion = key.flatMap { ExerciseMotionLibrary.file.motions[$0] }
        var items: [Item] = []
        if let motion, let key {
            let kinds = Set(motion.props.map(\.kind))
            // The seat of a machine is part of it, not a bench to bring.
            let isMachine = !kinds.isDisjoint(with: [.levers, .footplate]) || kinds.isSuperset(of: [.cable, .block])
            items = motion.props.filter { !(isMachine && $0.kind == .bench) }.compactMap { Self.item($0, of: ExerciseHowToLibrary.baseMotion(key), named: folded) }
        }
        // Said and not drawn: the clamshell's band.
        let stated = ExerciseGear.stated(in: folded)
        guard motion != nil || stated != nil else { return nil }
        if let said = stated.flatMap(Self.item) { items.append(said) }
        if folded.split(separator: " ").contains(where: { $0.hasPrefix("leste") }) { items.append(Self.owned("strength_weighted_vest")) }
        var seen = Set<String>()
        self.items = items.filter { seen.insert($0.id).inserted }
    }

    private static func owned(_ id: String, _ label: String? = nil) -> Item {
        Item(id: id, label: label ?? EquipmentCatalog.item(id)?.label ?? id, symbol: "dumbbell")
    }

    /// Nil for what only sets the scene: a mat, a post the band is tied to.
    private static func item(_ prop: ExerciseProp, of movement: String, named name: String) -> Item? {
        switch prop.kind {
        case .mat, .pole: nil
        case .dumbbells: owned("strength_dumbbells", String(localized: "Haltères"))
        case .barbell, .barbellOnBack, .barbellOnHips: owned("strength_barbell", String(localized: "Barre et disques"))
        case .kettlebell: Item(id: "kettlebell", label: "Kettlebell", symbol: "dumbbell")
        case .rings: item(name.contains("trx") || name.contains("sangle") ? .straps : .rings)
        case .pullUpBar: owned("strength_pullup_bar", movement == "inverted-row" ? String(localized: "Barre basse") : nil)
        case .dipBars: owned("strength_dip_bars")
        case .band: owned("strength_bands", String(localized: "Élastique"))
        case .cable: Item(id: "cable", label: String(localized: "Poulie"), symbol: "dumbbell")
        case .footplate, .levers: Item(id: "machine", label: String(localized: "Machine de salle"), symbol: "dumbbell")
        case .ball: Item(id: "ball", label: String(localized: "Swiss ball"), symbol: "circle")
        case .medicineBall: Item(id: "medicine-ball", label: String(localized: "Médecine-ball"), symbol: "circle.fill")
        case .wheel: Item(id: "wheel", label: String(localized: "Roue abdominale"), symbol: "circle.circle")
        case .skippingRope: Item(id: "rope", label: String(localized: "Corde à sauter"), symbol: "figure.jumprope")
        case .hammer: Item(id: "hammer", label: String(localized: "Masse"), symbol: "hammer")
        case .bench: support(movement) ?? owned("strength_bench")
        case .block: support(movement)
        }
    }

    /// A seat, a step or a wall any home has: asking for a bench there would be wrong.
    private static func support(_ movement: String) -> Item? {
        switch movement {
        case _ where movement.hasPrefix("wall-") || movement.hasSuffix("-wall") || movement == "calf-stretch":
            Item(id: "wall", label: String(localized: "Un mur"), symbol: "square.split.2x1")
        case _ where movement.hasPrefix("step-up"):
            Item(id: "step", label: String(localized: "Une marche ou une caisse"), symbol: "stairs")
        case "nordic-hamstring":
            Item(id: "anchor", label: String(localized: "Un appui pour bloquer les pieds"), symbol: "sofa")
        case _ where ["bulgarian-split-squat", "copenhagen-plank", "seated-calf-raise", "seated-hip-abduction", "bench-dip"].contains(where: movement.hasPrefix):
            Item(id: "seat", label: String(localized: "Un banc ou une chaise"), symbol: "chair")
        default: nil
        }
    }

    private static func item(_ gear: ExerciseGear) -> Item? {
        switch gear {
        case .rings: owned("strength_rings", String(localized: "Anneaux"))
        case .straps: owned("strength_trx")
        case .dumbbell: owned("strength_dumbbells", String(localized: "Haltères"))
        case .barbell: owned("strength_barbell", String(localized: "Barre et disques"))
        case .band: owned("strength_bands", String(localized: "Élastique"))
        case .kettlebell: Item(id: "kettlebell", label: "Kettlebell", symbol: "dumbbell")
        case .cable: Item(id: "cable", label: String(localized: "Poulie"), symbol: "dumbbell")
        case .bodyweight: nil
        }
    }
}

/// « Matériel »: a line for each thing to have at hand, with the drawing of « Ton matériel ».
struct ExerciseKitLines: View {
    let kit: ExerciseKit

    var body: some View {
        VStack(alignment: .leading, spacing: SharpitSpacing.sm) {
            if kit.items.isEmpty { line(kit.words(), tile: EquipmentTile(symbol: "figure.stand")) }
            ForEach(kit.items) { line($0.label, tile: EquipmentTile(imageName: $0.imageName, symbol: $0.symbol)) }
        }
    }

    private func line(_ label: String, tile: EquipmentTile) -> some View {
        HStack(spacing: SharpitSpacing.sm) {
            tile
            Text(label)
                .font(SharpitTypography.system(size: 16, weight: .regular, relativeTo: .callout))
                .foregroundStyle(SharpitColor.foreground)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }
}
