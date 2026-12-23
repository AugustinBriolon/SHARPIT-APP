import SwiftUI

/// The sports practised, where strength is done, and what the athlete owns for them.
struct SteelKitPage: View {
    let store: SteelMeStore
    let back: String

    private var sports: Set<String> { Set(store.athlete.practicedSports?.sports ?? []) }
    private var owned: Set<String> { Set(store.athlete.equipment?.owned ?? []) }
    private var venue: V1AthleteEquipment.StrengthVenue {
        store.athlete.equipment?.strengthVenue.flatMap(V1AthleteEquipment.StrengthVenue.init(rawValue:)) ?? .bodyweight
    }

    @State private var refused = false

    var body: some View {
        SteelLeaf(small: String(localized: "Tes sports et ton matériel"), back: back) {
            SteelSentence(String(localized: "Tu fais quoi ?"), size: 30).padding(.top, 10)
            SteelSportGrid(chosen: sports, touch: touch).padding(.top, 22).disabled(!store.isRead)
            if refused { Text("Garde au moins un sport d'endurance : SharpIt construit tes plans dessus.").steelProse().padding(.top, 14) }
            if sports.contains("strength") {
                SteelAsk(lead: String(localized: "Tu te renforces"), word: Self.words(venue) + ".", choices: [V1AthleteEquipment.StrengthVenue.both, .home, .gym, .bodyweight].map { place in
                    SteelChoice(title: Self.words(place).capitalizedStart, isChosen: place == venue) { keep(venue: place, owned: owned) }
                })
                .padding(.top, 34)
            }
            VStack(alignment: .leading, spacing: 0) {
                ForEach(PracticedSportCatalog.equipmentSports(for: sports)) { sport in
                    let items = EquipmentCatalog.items(for: sport, venue: venue)
                    if !items.isEmpty {
                        SteelHead(title: sport.label).padding(.top, 26).padding(.bottom, 4)
                        ForEach(items) { item in tool(item, ink: Self.ink(sport)) }
                    }
                }
            }
            .disabled(!store.isRead)
        }
        .task { if !store.isRead { await store.profile.load() } }
    }

    private func tool(_ item: EquipmentCatalogItem, ink: SteelInk) -> some View {
        let isOn = owned.contains(item.id)
        return Toggle(isOn: Binding(get: { isOn }, set: { on in keep(venue: venue, owned: on ? owned.union([item.id]) : owned.subtracting([item.id])) })) {
            HStack(spacing: 14) {
                SteelToolMark(id: item.id, ink: ink, isOn: isOn).frame(width: 60, height: 60)
                Text(item.label).font(SteelType.row).tracking(-0.4).fixedSize(horizontal: false, vertical: true)
            }
        }
        .toggleStyle(.steel)
        .frame(minHeight: 66)
        .accessibilityHint(item.impact)
    }

    private func touch(_ sport: String) {
        let next = sports.symmetricDifference([sport])
        // The plan stands on an endurance sport, or on strength alone.
        withAnimation(.smooth) { refused = !PracticedSportCatalog.isPlannable(next) }
        guard !refused else { return }
        store.set { $0.setPracticedSports(V1AthletePracticedSports(version: 1, sports: PracticedSportCatalog.ordered(next))) }
    }

    private func keep(venue: V1AthleteEquipment.StrengthVenue, owned: Set<String>) {
        store.set { $0.setEquipment(V1AthleteEquipment(version: 1, strengthVenue: venue.rawValue, owned: owned.sorted())) }
    }

    private static func words(_ venue: V1AthleteEquipment.StrengthVenue) -> String {
        switch venue {
        case .both: String(localized: "partout")
        case .home: String(localized: "à la maison")
        case .gym: String(localized: "en salle")
        case .bodyweight: String(localized: "sans matériel")
        }
    }

    private static func ink(_ sport: EquipmentSport) -> SteelInk {
        switch sport {
        case .run: .copper
        case .bike: .gold
        case .swim: .azure
        case .strength: .plum
        case .mobility: .moss
        }
    }
}

/// A piece of equipment cut in the steel, its accent lit once owned.
struct SteelToolMark: View {
    let id: String
    let ink: SteelInk
    let isOn: Bool

    var body: some View {
        ZStack {
            SteelEngraving(mark: .drawing(ImageResource(name: "Tools/\(id)-cut", bundle: .main)), size: 56)
            SteelEngraving(mark: .drawing(ImageResource(name: "Tools/\(id)-accent", bundle: .main)), ink: ink, isLit: isOn, size: 56)
        }
    }
}
