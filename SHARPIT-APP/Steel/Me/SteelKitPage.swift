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
    /// The heaviest dumbbell, in half kilos, while its rule is open.
    @State private var heaviest = 0
    @State private var isWeighing = false

    private var kept: Double? { store.athlete.equipment?.maxDumbbellKg }
    /// Where the rule opens. With nothing said, on a weight nobody sells: left untouched it says nothing, so
    /// opened on 20 kg it could not be told 20 kg.
    private var opening: Int { Int(((kept ?? 10.5) * 2).rounded()) }

    var body: some View {
        SteelLeaf(small: String(localized: "Tes sports et ton matériel")) {
            SteelSentence(String(localized: "Tu fais quoi ?"), size: 26).padding(.top, SharpitSpacing.sm)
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
        VStack(alignment: .leading, spacing: 0) {
            EquipmentChoiceRow(item: item, isOwned: owned.contains(item.id)) { keep(venue: venue, owned: owned.symmetricDifference([item.id])) }
                .toggleStyle(.steel)
            if item.id == "strength_dumbbells", owned.contains(item.id) { weight.padding(.bottom, SharpitSpacing.md) }
        }
        .overlay(alignment: .bottom) { CliniqueDivider() }
    }

    /// « Le plus lourd : 21 kg »: past it the plan adds repetitions, never kilos.
    private var weight: some View {
        SteelWordFlow {
            SteelSentence(String(localized: "Ton haltère le plus lourd :"), size: 16)
            GlassWord(isWeighing ? "\(SteelRuleScale(range: 2...160, unit: .halfKilogram).words(heaviest)) kg" : kept.map { "\(SteelBodyWords.number($0, digits: 1)) kg" } ?? String(localized: "à préciser"), size: 16) {
                heaviest = opening
                isWeighing = true
            }
            .steelRule(String(localized: "Le poids de ton haltère le plus lourd"), value: $heaviest, in: 2...160, unit: .halfKilogram, isPresented: $isWeighing)
        }
        // Opened and closed without a move, the rule has said nothing, unless there was nothing yet to keep.
        .onChange(of: isWeighing) { _, isOpen in if !isOpen, heaviest != opening { keep(venue: venue, owned: owned, heaviest: Double(heaviest) / 2) } }
    }

    private func touch(_ sport: String) {
        let next = sports.symmetricDifference([sport])
        // The plan stands on an endurance sport, or on strength alone.
        withAnimation(.smooth) { refused = !PracticedSportCatalog.isPlannable(next) }
        guard !refused else { return }
        store.set { $0.setPracticedSports(V1AthletePracticedSports(version: 1, sports: PracticedSportCatalog.ordered(next))) }
    }

    private func keep(venue: V1AthleteEquipment.StrengthVenue, owned: Set<String>, heaviest: Double? = nil) {
        let kilograms = heaviest ?? kept
        store.set { $0.setEquipment(V1AthleteEquipment(version: 1, strengthVenue: venue.rawValue, owned: owned.sorted(), maxDumbbellKg: kilograms)) }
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
