import SwiftUI

/// Choosing exercises: the athlete's own first, then the whole catalog, as figures. A touch ticks one,
/// a finger held on it opens its page.
struct SteelPickerPage: View {
    /// Names already in the session, by `StrengthExerciseKey`.
    let taken: Set<String>
    /// One exercise takes another's place: a single tick.
    var isReplacing = false
    let tokenProvider: () async throws -> String
    let add: ([ExercisePick]) -> Void

    @State private var query = ""
    @State private var zone: Zone?
    @State private var asking: Question?
    @State private var ticked: [ExercisePick] = []
    @State private var shown = Results()
    @State private var looked: ExercisePick?
    @FocusState private var isSearching: Bool
    @Namespace private var doors
    @Environment(\.dismiss) private var dismiss

    private enum Question { case zone, own }

    private struct Results {
        var own: [ExercisePick] = []
        var all: [ExercisePick] = []
        var creatable: String?
    }

    var body: some View {
        SteelLeaf(small: isReplacing ? String(localized: "Un autre exercice à la place") : String(localized: "Ajouter à ta séance"), back: String(localized: "La séance")) {
            field.padding(.top, 14)
            SteelAsk(
                lead: String(localized: "Pour"), word: (zone?.name.lowercasedFirst ?? String(localized: "tout le corps")) + ".", choices: zones,
                isOpen: Binding(get: { asking == .zone }, set: { asking = $0 ? .zone : nil }), width: 240
            )
            .padding(.top, 16)
            .zIndex(3)
            VStack(alignment: .leading, spacing: 0) {
                creating
                if !shown.own.isEmpty {
                    SteelHead(title: String(localized: "Les tiens")).padding(.top, 18)
                    grid(shown.own)
                }
                if !shown.all.isEmpty {
                    SteelHead(title: shown.own.isEmpty ? String(localized: "Tous") : String(localized: "Tous les autres")).padding(.top, 26)
                    grid(shown.all)
                }
                if shown.own.isEmpty, shown.all.isEmpty { Text("Aucun exercice à ce nom.").font(SteelType.label).opacity(0.82).padding(.top, 26) }
            }
        } action: {
            Button(title) {
                add(ticked)
                dismiss()
            }
            .buttonStyle(.steelTempered)
            .disabled(ticked.isEmpty)
        }
        .onChange(of: query, initial: true) { read() }
        .onChange(of: zone) { read() }
        .task {
            await StrengthLibraryStore.shared.load(tokenProvider: tokenProvider)
            read()
        }
        .fullScreenCover(item: $looked) { pick in
            SteelExercisePage(name: pick.name, catalogId: pick.catalogId, back: String(localized: "Le choix"), tokenProvider: tokenProvider)
                .navigationTransition(.zoom(sourceID: pick.name, in: doors))
        }
    }

    private var title: String {
        if isReplacing { return String(localized: "Le prendre") }
        return ticked.count > 1 ? String(localized: "Ajouter \(ticked.count)") : String(localized: "Ajouter")
    }

    private var field: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass").font(.system(size: 17, weight: .medium)).accessibilityHidden(true)
            TextField("Cherche parmi \(ExerciseMediaCatalog.browse.count) exercices", text: $query)
                .font(SteelType.label).focused($isSearching).autocorrectionDisabled().submitLabel(.search)
            if !query.isEmpty {
                Button { query = "" } label: { Image(systemName: "xmark").font(.system(size: 14, weight: .semibold)).frame(width: 40, height: 40).contentShape(.circle) }
                    .buttonStyle(.plain).accessibilityLabel("Effacer")
            }
        }
        .padding(.leading, 20)
        .padding(.trailing, query.isEmpty ? 20 : 8)
        .frame(minHeight: 56)
        .contentShape(.capsule)
        .onTapGesture { isSearching = true }
        .glassEffect(.regular.interactive(), in: .capsule)
    }

    // MARK: - Figures

    private func grid(_ picks: [ExercisePick]) -> some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4, alignment: .top), count: 3), spacing: 14) {
            ForEach(picks, id: \.self) { pick in
                let isTicked = ticked.contains(pick), isTaken = taken.contains(StrengthExerciseKey.of(pick.name))
                VStack(spacing: 2) {
                    SteelStill(name: pick.name, catalogId: pick.catalogId, size: 112)
                    HStack(alignment: .firstTextBaseline, spacing: 5) {
                        if isTicked { Image(systemName: "checkmark").font(.system(size: 12, weight: .bold)) }
                        Text(pick.name).font(SteelType.font(14, weight: isTicked ? .medium : .regular, relativeTo: .subheadline)).lineLimit(2).multilineTextAlignment(.center)
                    }
                    if isTaken { Text("déjà là").font(SteelType.caption).opacity(0.76) }
                }
                .frame(maxWidth: .infinity)
                .opacity(isTaken ? 0.45 : 1)
                .contentShape(.rect)
                .matchedTransitionSource(id: pick.name, in: doors)
                .onTapGesture { if !isTaken { tick(pick) } }
                .onLongPressGesture(minimumDuration: 0.35) { looked = pick }
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(isTicked ? [.isButton, .isSelected] : .isButton)
                .accessibilityAction { if !isTaken { tick(pick) } }
                .accessibilityAction(named: Text("Voir l’exercice")) { looked = pick }
            }
        }
        .padding(.horizontal, -8)
        .padding(.top, 8)
    }

    private func tick(_ pick: ExercisePick) {
        withAnimation(.snappy(duration: 0.2)) {
            if let at = ticked.firstIndex(of: pick) { ticked.remove(at: at) } else if isReplacing { ticked = [pick] } else { ticked.append(pick) }
        }
    }

    // MARK: - One's own

    /// A name neither the athlete nor the catalog knows becomes an exercise, once it is said what it works.
    @ViewBuilder
    private var creating: some View {
        if let name = shown.creatable {
            SteelSoftButton(String(localized: "Créer « \(name) »"), symbol: "plus") {
                isSearching = false
                withAnimation(.snappy) { asking = .own }
            }
            .steelChoices(ExercisePickerReadout.zones.map { zone in
                SteelChoice(title: zone) {
                    withAnimation(.snappy) { asking = nil }
                    let pick = ExercisePick(name: name, note: ExercisePickerReadout.zoneNote(zone))
                    query = ""
                    if !ticked.contains(pick) { tick(pick) }
                }
            }, isOpen: Binding(get: { asking == .own }, set: { asking = $0 ? .own : nil }), width: 260, from: 0.3)
            .padding(.top, 18)
            .zIndex(2)
        }
        ForEach(ticked.filter { pick in pick.catalogId == nil && pick.history == nil }, id: \.self) { pick in
            SteelItem(name: pick.name, note: pick.note) {
                Button { tick(pick) } label: { Image(systemName: "checkmark").font(.system(size: 15, weight: .bold)).frame(width: 44, height: 44) }.buttonStyle(.plain)
                    .accessibilityLabel("Retirer \(pick.name)")
            }
            .padding(.top, 8)
        }
    }

    // MARK: - Reading

    private func read() {
        let found = ExercisePickerReadout.results(query: query, library: StrengthLibraryStore.shared.exercises)
        let own = found.own.map { ExercisePick(name: $0.name, catalogId: $0.catalogId, history: $0) }
        let ownIds = Set(own.compactMap { ExerciseMediaCatalog.resolveCatalogId(catalogId: $0.catalogId, name: $0.name) })
        let entries = found.isBrowsing ? ExercisePickerReadout.browseSections.flatMap(\.entries) : found.catalog
        let all = entries.filter { !ownIds.contains($0.id) }.map { ExercisePick(name: $0.name, catalogId: $0.id) }
        func fits(_ pick: ExercisePick) -> Bool {
            guard let zone else { return true }
            return SteelMuscles.work(name: pick.name, catalogId: pick.catalogId).target.map(zone.muscles.contains) ?? false
        }
        // What the server keeps under two spellings has one name here: a grid needs each only once.
        var seen = Set<String>()
        shown = Results(own: own.filter { fits($0) && seen.insert($0.name).inserted }, all: all.filter { fits($0) && seen.insert($0.name).inserted }, creatable: found.creatable)
    }

    private var zones: [SteelChoice] {
        func choice(_ title: String, _ value: Zone?) -> SteelChoice {
            SteelChoice(title: title, isChosen: zone == value) { withAnimation(.snappy) { zone = value; asking = nil } }
        }
        return [choice(String(localized: "Tout le corps"), nil)] + Zone.allCases.map { choice($0.name, $0) }
    }

    private enum Zone: CaseIterable {
        case legs, back, chest, shoulders, arms, belly

        var name: String {
            switch self {
            case .legs: String(localized: "Les jambes")
            case .back: String(localized: "Le dos")
            case .chest: String(localized: "La poitrine")
            case .shoulders: String(localized: "Les épaules")
            case .arms: String(localized: "Les bras")
            case .belly: String(localized: "Le ventre")
            }
        }

        var muscles: Set<Muscle> {
            switch self {
            case .legs: [.quads, .hamstrings, .glutes, .calves, .adductors, .abductors]
            case .back: [.lats, .upperBack, .spine, .traps, .levator]
            case .chest: [.pectorals, .serratus]
            case .shoulders: [.delts]
            case .arms: [.biceps, .triceps, .forearms]
            case .belly: [.abs]
            }
        }
    }
}

extension ExercisePick: Identifiable {
    var id: String { name }
}
