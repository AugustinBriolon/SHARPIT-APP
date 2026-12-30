import SwiftUI

/// The day's fuel: what is left to eat, its three parts, the meals, and the days behind.
struct SteelFoodPage: View {
    let store: SteelFoodStore
    /// The athlete's diets, kept with the journal's preferences.
    let journal: JournalStore
    var marker: DataDaysMarker?
    let open: SteelOpener
    var start: Leaf?

    enum Leaf: Hashable, Identifiable {
        case meal(FoodLogMeal)
        case imported(V1NutritionMeal)
        case add(FoodLogMeal)
        case scan(FoodLogMeal)
        case photo(FoodLogMeal, PhotoSource)
        case tell(FoodLogMeal, String)
        case goal, diet

        /// Something to read; the others are filled in.
        var isRead: Bool {
            switch self {
            case .meal, .imported: true
            default: false
            }
        }

        var id: Self { self }
    }

    @State private var leaf: Leaf?
    /// The page asked for opens once: coming back here must not open it again.
    @State private var hasStarted = false
    @State private var isAskingPro = false
    @Environment(ProStore.self) private var pro: ProStore?

    var body: some View {
        SteelDayLeaf(
            day: store.dayId, marker: marker, width: .wide,
            openCoach: { open(.discuss(CoachDiscussContext(target: .nutrition(trainingDayId: store.dayId), label: String(localized: "Ta nutrition du jour")))) },
            refresh: { await store.load() }, select: { day in Task { await store.show(day: day) } }
        ) { day in SteelFoodDay(store: store.on(day), leaf: $leaf, isAskingPro: $isAskingPro) }
        .steelPush(item: $leaf.only(\.isRead)) { page($0) }
        .steelSheet(item: $leaf.only { !$0.isRead }) { page($0) }
        .sheet(isPresented: $isAskingPro) { if let pro { SteelProPage(store: pro) } }
        .task {
            async let read: Void = store.load()
            if let start, !hasStarted {
                hasStarted = true
                // The page has come in: a sheet asked for during its push is lost. The meals are read meanwhile.
                try? await Task.sleep(for: .milliseconds(400))
                leaf = start
            }
            await read
            await store.allowance.load()
            await store.loadBeside()
        }
    }

    @ViewBuilder
    private func page(_ leaf: Leaf) -> some View {
        switch leaf {
        case .meal(let meal): SteelMealPage(store: store, meal: meal)
        case .imported(let meal): SteelImportedMealPage(meal: meal, flags: store.flags(in: meal))
        case .add(let meal): SteelAddFoodPage(store: store, meal: meal)
        case .scan(let meal): SteelScanPage(store: store, meal: meal)
        case .photo(let meal, let source): SteelTellPage(store: store, meal: meal, source: source)
        case .tell(let meal, let words): SteelTellPage(store: store, meal: meal, words: words)
        case .goal: SteelFoodGoalPage(store: store)
        case .diet: SteelDietPage(journal: journal)
        }
    }
}

/// One day of meals.
private struct SteelFoodDay: View {
    typealias Leaf = SteelFoodPage.Leaf

    let store: SteelFoodStore
    @Binding var leaf: Leaf?
    @Binding var isAskingPro: Bool
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        SteelSides(lift: 14) {
            sentence.steelHead(choices).padding(.top, SharpitSpacing.xs)
            if let goal = store.goal {
                SteelTrack(parts: SteelMacros.Kind.allCases.map { .init(amount: store.eaten[$0] * $0.kcalPerGram, color: $0.ink.color) }, total: max(goal, store.eaten.kcal), height: 34).padding(.top, SharpitSpacing.lg)
            }
            macros.padding(.top, SharpitSpacing.lg)
            ways.padding(.top, SharpitSpacing.xl)
        } trailing: {
            meals.padding(.top, SharpitSpacing.lg)
            reading.padding(.top, SharpitSpacing.xl)
            behind.padding(.top, SharpitSpacing.xl)
        }
    }

    /// The meal of the hour, or the first one nothing is written in on a day gone by.
    private var next: FoodLogMeal {
        store.isToday ? .suggested(at: .now) : store.log.sections.first { $0.entries.isEmpty }?.meal ?? .snacks
    }

    // MARK: - What is left

    @ViewBuilder
    private var sentence: some View {
        let eaten = store.eaten.kcal
        if store.lacksDay {
            if let failure = store.failure ?? store.log.failure {
                VStack(alignment: .leading, spacing: 6) {
                    SteelWordFlow {
                        SteelSentence(String(localized: "Je n’arrive pas à lire ta journée,"), size: 26)
                        GlassWord(String(localized: "réessayer ?")) { Task { await store.load() } }
                    }
                    Text(failure).font(SteelType.note).foregroundStyle(SharpitColor.slate)
                }
            } else {
                SteelSentence(String(localized: "Je lis ta journée"), size: 26)
            }
        } else if let goal = store.goal {
            let left = goal - eaten
            SteelWhy(
                lead: left >= 0 ? store.isToday ? String(localized: "Mange encore") : String(localized: "Il manquait") : String(localized: "Au-delà de"),
                word: "\(SteelFoodWords.kcal(abs(left))) kcal.", reasons: reasons(eaten: eaten, goal: goal)
            )
        } else {
            SteelWordFlow {
                SteelSentence(eaten > 0 ? String(localized: "\(SteelFoodWords.kcal(eaten)) kcal, sur") : String(localized: "Combien dois-tu manger ?"), size: 26)
                GlassWord(eaten > 0 ? String(localized: "quel objectif ?") : String(localized: "Fixe-le.")) { leaf = .goal }
            }
        }
    }

    private func reasons(eaten: Double, goal: Double) -> [(name: String, detail: String)] {
        [
            (String(localized: "\(SteelFoodWords.kcal(eaten)) sur \(SteelFoodWords.kcal(goal))"), String(localized: "Mangées, sur ton objectif du jour")),
            store.trained > 0 ? (String(localized: "+ \(SteelFoodWords.kcal(store.trained)) d’entraînement"), String(localized: "Déjà comptées dans l’objectif")) : nil,
        ].compactMap(\.self)
    }

    private var choices: [SteelChoice] {
        [
            SteelChoice(title: String(localized: "Copier la veille"), symbol: "doc.on.doc") { Task { await store.log.copyFromPreviousDay(nil) } },
            SteelChoice(title: String(localized: "Mon objectif"), symbol: "target") { leaf = .goal },
            SteelChoice(title: String(localized: "Ce que je mange"), effect: store.day?.diet.isEmpty == false ? store.day?.diet.joined(separator: ", ") : nil, symbol: "leaf") { leaf = .diet },
        ]
    }

    // MARK: - Three parts

    private var macros: some View {
        VStack(spacing: 14) {
            ForEach(SteelMacros.Kind.allCases, id: \.self) { kind in
                let value = store.eaten[kind], aim = store.aim(kind)
                HStack(spacing: 14) {
                    Text(kind.name.capitalizedFirst).font(SteelType.label).fixedSize().frame(minWidth: 84, alignment: .leading)
                    // At the largest sizes the words take the whole line.
                    if typeSize.isAccessibilitySize { Spacer(minLength: 0) } else {
                        GeometryReader { proxy in
                            ZStack(alignment: .leading) {
                                Capsule().fill(SharpitColor.foreground.opacity(0.18)).frame(height: 3)
                                Capsule().fill(kind.ink.color).frame(width: proxy.size.width * min(1, aim.map { $0 > 0 ? value / $0 : 0 } ?? 0), height: 5)
                            }
                            .frame(maxHeight: .infinity)
                            .animation(.smooth, value: value)
                            .geometryGroup()
                        }
                        .frame(height: 20)
                    }
                    HStack(alignment: .firstTextBaseline, spacing: 3) {
                        Text("\(Int(value.rounded()))").font(SteelType.font(16, weight: .medium)).contentTransition(.numericText())
                        Text(aim.map { "/ \(Int($0.rounded())) g" } ?? "g").font(SteelType.font(13, relativeTo: .subheadline)).foregroundStyle(SharpitColor.slate)
                    }
                    .fixedSize()
                    .redacted(reason: store.lacksDay ? .placeholder : [])
                    .accessibilityHidden(store.lacksDay)
                }
                .accessibilityElement(children: .combine)
            }
        }
    }

    private var ways: some View {
        HStack(alignment: .top, spacing: 0) {
            SteelFoodWay(name: String(localized: "Ajouter"), symbol: "plus") { leaf = .add(next) }
            SteelFoodWay(name: String(localized: "Photo"), symbol: "camera.fill", choices: [
                SteelChoice(title: String(localized: "Prendre une photo"), symbol: "camera") { leaf = .photo(next, .camera) },
                SteelChoice(title: String(localized: "Choisir dans mes photos"), symbol: "photo.on.rectangle") { leaf = .photo(next, .library) },
            ])
            if BarcodeScannerView.isSupported {
                SteelFoodWay(name: String(localized: "Scanner"), symbol: "barcode.viewfinder") { leaf = .scan(next) }
            }
            SteelFoodWay(name: String(localized: "Décrire"), symbol: "text.bubble.fill") { leaf = .tell(next, "") }
        }
        .padding(.horizontal, -8)
    }

    // MARK: - Meals

    @ViewBuilder
    private var meals: some View {
        let imported = store.imported
        if imported.isEmpty { logged } else {
            VStack(spacing: 0) {
                ForEach(imported, id: \.name) { meal in
                    let marked = SteelFoodStore.flagLine(store.flags(in: meal))
                    Button { leaf = .imported(meal) } label: {
                        SteelItem(name: meal.label, note: line(marked, meal.entries.map(\.name)), mark: SteelEngraving(mark: .letters(NutritionReadout.mealEmoji(meal.name)))) {
                            SteelEnergy(kcal: meal.calories)
                        }
                        .lineLimit(marked == nil ? 2 : 3)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    /// What the coach marked comes before the foods, whose own line may be cut.
    private func line(_ marked: String?, _ foods: [String]) -> String {
        let foods = NutritionReadout.mealLine(foods)
        return marked.map { "\($0)\n\(foods)" } ?? foods
    }

    private var logged: some View {
        VStack(spacing: 0) {
            ForEach(store.log.sections) { section in
                let isEmpty = section.entries.isEmpty, isSkipped = store.log.isSkipped(section.meal)
                let marked = SteelFoodStore.flagLine(store.flags(in: section.meal))
                Button { leaf = isEmpty && !isSkipped ? .add(section.meal) : .meal(section.meal) } label: {
                    SteelItem(name: SteelFoodWords.meal(section.meal), note: isSkipped ? String(localized: "sauté") : isEmpty ? String(localized: "rien de noté") : line(marked, section.entries.map(\.name)), mark: SteelEngraving(mark: .letters(NutritionReadout.mealEmoji(section.meal.rawValue))), lacksNote: store.lacksMeals && !isSkipped) {
                        if !isEmpty { SteelEnergy(kcal: section.kcal) } else if !isSkipped { Image(systemName: "plus").font(.system(size: 15, weight: .semibold)).opacity(0.6) }
                    }
                    .lineLimit(marked == nil ? 2 : 3)
                }
                .buttonStyle(.plain)
                .contextMenu {
                    SteelHeldChoices(choices: isEmpty ? store.emptyMealChoices(section.meal) : [
                        SteelChoice(title: String(localized: "Ajouter un aliment"), symbol: "plus") { leaf = .add(section.meal) }, store.copyChoice(section.meal),
                    ])
                }
            }
        }
    }

    // MARK: - The coach's reading

    @ViewBuilder
    private var reading: some View {
        switch store.day?.coachReading {
        case .ready(let read):
            VStack(alignment: .leading, spacing: 6) {
                SteelWhy(lead: "", word: read.verdict.headline, reasons: read.findings.map { (NutritionReadout.jobLabel($0.job), $0.text) }, size: 22)
                Text(read.action.text).font(SteelType.label).lineSpacing(2).foregroundStyle(SharpitColor.slate).fixedSize(horizontal: false, vertical: true)
            }
        case .proRequired where store.log.hasEntries:
            SteelWordFlow {
                SteelSentence(String(localized: "Ton coach lit ta journée avec"), size: 22)
                GlassWord("SharpIt Pro.", size: 22) { isAskingPro = true }
            }
        case .awaitingDayEnd: Text("Ton coach lira ta journée ce soir.").font(SteelType.label).foregroundStyle(SharpitColor.slate)
        default: EmptyView()
        }
    }

    // MARK: - Behind

    @ViewBuilder
    private var behind: some View {
        let days = store.history
        if days.contains(where: { $0.calories != nil }), let first = days.first, let last = days.last {
            VStack(alignment: .leading, spacing: 14) {
                SteelHead(title: String(localized: "Tes deux semaines"), trailing: store.goal.map { String(localized: "objectif \(SteelFoodWords.kcal($0))") })
                SteelBars(values: days.map(\.calories), names: days.map { _ in "" }, ink: .flame, shown: days.count - 1, aim: store.goal, height: 92)
                SteelEnds(from: SteelBodyWords.shortDay(TrainingDayId.date(first.date) ?? .now), to: SteelBodyWords.shortDay(TrainingDayId.date(last.date) ?? .now)).padding(.top, -26)
                if let regularity = SteelFoodStore.regularity(days) { Text(regularity).font(SteelType.note).foregroundStyle(SharpitColor.slate) }
            }
            .accessibilityElement(children: .combine)
            .accessibilityValue(String(localized: "\(days.filter { $0.calories != nil }.count) jours notés sur \(days.count)"))
        }
    }
}

/// A meal noted in another app: its foods, read and not changed here.
private struct SteelImportedMealPage: View {
    let meal: V1NutritionMeal
    let flags: [NutritionEntryFlag]

    var body: some View {
        SteelLeaf(small: meal.label) {
            SteelSentence("\(SteelFoodWords.kcal(meal.calories)) kcal.", size: 26).padding(.top, SharpitSpacing.xs)
            SteelMacroTrack(macros: SteelMacros(kcal: meal.calories, carbs: meal.carbs, protein: meal.protein, fat: meal.fat)).padding(.top, SharpitSpacing.lg)
            VStack(spacing: 4) {
                ForEach(Array(meal.entries.enumerated()), id: \.offset) { _, entry in
                    let macros = SteelMacros(kcal: entry.calories, carbs: entry.carbs, protein: entry.protein, fat: entry.fat)
                    let parts = SteelMacros.Kind.allCases.map { "\(SteelFoodWords.whole(macros[$0])) \($0.of)" }
                    let flag = flags.first { $0.matches(meal: meal, entry: entry.name) }
                    SteelFoodRow(entry.name, note: (parts + [flag?.label.lowercasedFirst].compactMap(\.self)).joined(separator: ", "), kcal: entry.calories)
                        .accessibilityElement(children: .combine)
                }
            }
            .padding(.top, SharpitSpacing.lg)
        }
    }
}
