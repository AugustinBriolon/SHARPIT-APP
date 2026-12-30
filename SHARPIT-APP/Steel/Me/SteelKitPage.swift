import SwiftUI

/// The sports practised, where strength is done, and what the athlete owns for them.
struct SteelKitPage: View {
    let store: SteelMeStore

    private var sports: Set<String> { Set(store.athlete.practicedSports?.sports ?? []) }
    private var owned: Set<String> { Set(store.athlete.equipment?.owned ?? []) }
    private var venue: V1AthleteEquipment.StrengthVenue {
        store.athlete.equipment?.strengthVenue.flatMap(V1AthleteEquipment.StrengthVenue.init(rawValue:)) ?? .bodyweight
    }

    @State private var refused = false

    var body: some View {
        SteelLeaf(small: String(localized: "Tes sports et ton matériel")) {
            SteelSentence(String(localized: "Tu fais quoi ?"), size: 30).padding(.top, SharpitSpacing.sm)
            SteelSportGrid(chosen: sports, touch: touch).padding(.top, SharpitSpacing.lg).disabled(!store.isRead)
            if refused { Text("Garde au moins un sport d'endurance : SharpIt construit tes plans dessus.").steelProse().padding(.top, SharpitSpacing.md) }
            if sports.contains("strength") {
                SteelAsk(lead: String(localized: "Tu te renforces"), word: Self.words(venue) + ".", choices: [V1AthleteEquipment.StrengthVenue.both, .home, .gym, .bodyweight].map { place in
                    SteelChoice(title: Self.words(place).capitalizedStart, isChosen: place == venue) { keep(venue: place, owned: owned) }
                })
                .padding(.top, SharpitSpacing.xl)
            }
            VStack(alignment: .leading, spacing: 0) {
                ForEach(PracticedSportCatalog.equipmentSports(for: sports)) { sport in
                    let items = EquipmentCatalog.items(for: sport, venue: venue)
                    if !items.isEmpty {
                        SteelHead(title: sport.label).padding(.top, SharpitSpacing.lg).padding(.bottom, 4)
                        ForEach(items, content: tool)
                    }
                }
            }
            .disabled(!store.isRead)
        }
        .task { if !store.isRead { await store.profile.load() } }
    }

    /// The shipped line, with its drawing and what the thing changes for the plan.
    private func tool(_ item: EquipmentCatalogItem) -> some View {
        EquipmentChoiceRow(item: item, isOwned: owned.contains(item.id)) { keep(venue: venue, owned: owned.symmetricDifference([item.id])) }
            .toggleStyle(.steel)
            .overlay(alignment: .bottom) { CliniqueDivider() }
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
}
