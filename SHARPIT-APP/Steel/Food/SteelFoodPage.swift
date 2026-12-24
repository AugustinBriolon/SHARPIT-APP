import SwiftUI

/// The day's fuel: what is left to eat, its three parts, the meals, and the days behind.
struct SteelFoodPage: View {
    let store: SteelFoodStore
    /// The athlete's diets, kept with the journal's preferences.
    let journal: JournalStore
    let open: SteelOpener
    var start: Leaf?

    enum Leaf: Hashable, Identifiable {
        case meal(FoodLogMeal)
        case add(FoodLogMeal)
        case scan(FoodLogMeal)
        case photo(FoodLogMeal, PhotoSource)
        case tell(FoodLogMeal, String)
        case goal, diet

        /// Something to read; the others are filled in.
        var isRead: Bool { if case .meal = self { true } else { false } }

        var id: Self { self }
    }

    @State private var leaf: Leaf?
    /// The page asked for opens once: coming back here must not open it again.
    @State private var hasStarted = false
    @State private var isPickingDay = false
    @State private var isAskingPro = false
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(ProStore.self) private var pro: ProStore?

    var body: some View {
        SteelLeaf(small: TrainingDayId.displayName(store.dayId), openCoach: { open(.discuss(CoachDiscussContext(target: .nutrition(trainingDayId: store.dayId), label: String(localized: "Ta nutrition du jour")))) }) {
            sentence.steelHead(choices).padding(.top, 8)
                .steelPopover(isPresented: $isPickingDay) { days }
            if let goal = store.goal {
                SteelTrack(parts: SteelMacros.Kind.allCases.map { .init(amount: store.eaten[$0] * $0.kcalPerGram, color: $0.ink.color) }, total: max(goal, store.eaten.kcal), height: 34).padding(.top, 22)
            }
            macros.padding(.top, 22)
            ways.padding(.top, 30)
            meals.padding(.top, 22)
            reading.padding(.top, 34)
            behind.padding(.top, 34)
        }
        .steelPush(item: $leaf.only(\.isRead)) { page($0) }
        .steelSheet(item: $leaf.only { !$0.isRead }) { page($0) }
        .sheet(isPresented: $isAskingPro) { if let pro { SteelProPage(store: pro) } }
        .task {
            await store.load()
            if let start, !hasStarted { (leaf, hasStarted) = (start, true) }
            await store.allowance.load()
        }
    }

    @ViewBuilder
    private func page(_ leaf: Leaf) -> some View {
        switch leaf {
        case .meal(let meal): SteelMealPage(store: store, meal: meal)
        case .add(let meal): SteelAddFoodPage(store: store, meal: meal)
        case .scan(let meal): SteelScanPage(store: store, meal: meal)
        case .photo(let meal, let source): SteelTellPage(store: store, meal: meal, source: source)
        case .tell(let meal, let words): SteelTellPage(store: store, meal: meal, words: words)
        case .goal: SteelFoodGoalPage(store: store)
        case .diet: SteelDietPage(journal: journal)
        }
    }

    private func source(_ leaf: Leaf) -> Leaf {
        switch leaf {
        case .photo(let meal, _), .tell(let meal, _): .add(meal)
        default: leaf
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
        if store.log.phase == .loading, !store.log.hasEntries, store.day == nil {
            if let failure = store.failure {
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
        let yesterday = TrainingDayId.previous(TrainingDayId.today())
        return [
            store.isToday ? yesterday.map { day in SteelChoice(title: String(localized: "Voir hier"), symbol: "arrow.uturn.backward") { Task { await store.show(day: day) } } }
                : SteelChoice(title: String(localized: "Revenir à aujourd’hui"), symbol: "arrow.uturn.forward") { Task { await store.show(day: TrainingDayId.today()) } },
            SteelChoice(title: String(localized: "Un autre jour"), symbol: "calendar") { isPickingDay = true },
            SteelChoice(title: String(localized: "Copier la veille"), symbol: "doc.on.doc") { Task { await store.log.copyFromPreviousDay(nil) } },
            SteelChoice(title: String(localized: "Mon objectif"), symbol: "target") { leaf = .goal },
            SteelChoice(title: String(localized: "Ce que je mange"), effect: store.day?.diet.isEmpty == false ? store.day?.diet.joined(separator: ", ") : nil, symbol: "leaf") { leaf = .diet },
        ].compactMap(\.self)
    }

    private var days: some View {
        DatePicker("Jour", selection: Binding(get: { TrainingDayId.date(store.dayId) ?? .now }, set: { day in
            isPickingDay = false
            Task { await store.show(day: TrainingDayId.today(now: day)) }
        }), in: ...Date.now, displayedComponents: .date)
            .datePickerStyle(.graphical).labelsHidden().padding(12)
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
                        }
                        .frame(height: 20)
                    }
                    HStack(alignment: .firstTextBaseline, spacing: 3) {
                        Text("\(Int(value.rounded()))").font(SteelType.font(16, weight: .medium)).contentTransition(.numericText())
                        Text(aim.map { "/ \(Int($0.rounded())) g" } ?? "g").font(SteelType.font(13, relativeTo: .subheadline)).foregroundStyle(SharpitColor.slate)
                    }
                    .fixedSize()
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
            SteelFoodWay(name: String(localized: "Raconter"), symbol: "text.bubble.fill") { leaf = .tell(next, "") }
        }
        .padding(.horizontal, -8)
    }

    // MARK: - Meals

    private var meals: some View {
        VStack(spacing: 0) {
            ForEach(store.log.sections) { section in
                let isEmpty = section.entries.isEmpty, isSkipped = store.log.isSkipped(section.meal)
                Button { leaf = isEmpty && !isSkipped ? .add(section.meal) : .meal(section.meal) } label: {
                    SteelItem(name: SteelFoodWords.meal(section.meal), note: isSkipped ? String(localized: "sauté") : isEmpty ? String(localized: "rien de noté") : NutritionReadout.mealLine(section.entries.map(\.name)), mark: SteelEngraving(mark: .letters(NutritionReadout.mealEmoji(section.meal.rawValue)))) {
                        if !isEmpty { SteelEnergy(kcal: section.kcal) } else if !isSkipped { Image(systemName: "plus").font(.system(size: 15, weight: .semibold)).opacity(0.6) }
                    }
                    .lineLimit(2)
                }
                .buttonStyle(.plain)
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
            }
            .accessibilityElement(children: .combine)
            .accessibilityValue(String(localized: "\(days.filter { $0.calories != nil }.count) jours notés sur \(days.count)"))
        }
    }
}
