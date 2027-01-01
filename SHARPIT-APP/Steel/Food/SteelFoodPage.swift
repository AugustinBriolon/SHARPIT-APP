import SwiftUI

/// The day's meals on a plate, as large as their energy, then meal by meal, what they hold, and the weeks behind (mock-up
/// chosen by the athlete, 2027-01-01, `docs/adr/0126`).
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
        case goal, diet, coach

        /// Something to read; the others are filled in.
        var isRead: Bool {
            switch self {
            case .meal, .imported, .coach: true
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
            refresh: { await store.load() }, sky: .flame, select: { day in Task { await store.show(day: day) } }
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
        case .coach: SteelFoodReadingPage(store: store)
        }
    }
}

/// One day of meals.
private struct SteelFoodDay: View {
    typealias Leaf = SteelFoodPage.Leaf

    let store: SteelFoodStore
    @Binding var leaf: Leaf?
    @Binding var isAskingPro: Bool
    /// The day found empty: its usual foods stay under the plate while it fills, or a second touch would miss them.
    @State private var foundEmpty: String?
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let served = store.served, isEmpty = served.isEmpty && !store.lacksDay && store.eaten.kcal == 0, usualFirst = isEmpty || foundEmpty == store.dayId
        SteelSides(lift: SharpitSpacing.xs) {
            plate(served).steelHead(choices).padding(.top, SharpitSpacing.sm)
            ways.padding(.top, SharpitSpacing.lg)
            if usualFirst { usual }
        } trailing: {
            SteelPart(title: String(localized: "Tes repas")) { meals.padding(.top, SharpitSpacing.xs) }
            if !isEmpty {
                inside
                reading
                if !usualFirst { usual }
            }
            weeks
        }
        .onChange(of: isEmpty, initial: true) { _, isEmpty in if isEmpty { foundEmpty = store.dayId } }
    }

    /// The meal of the hour, or the first one nothing is written in on a day gone by.
    private var next: FoodLogMeal {
        store.isToday ? .suggested(at: .now) : store.log.sections.first { $0.entries.isEmpty }?.meal ?? .snacks
    }

    // MARK: - The plate

    private func plate(_ served: [SteelServing.Food]) -> some View {
        let eaten = store.eaten.kcal
        return VStack(spacing: 0) {
            SteelPlateView(foods: served, goal: store.goal ?? 2_400, side: 300).padding(.bottom, SharpitSpacing.md)
            if store.lacksDay {
                if let failure = store.failure ?? store.log.failure {
                    SteelWordFlow {
                        SteelSentence(String(localized: "Je n’arrive pas à lire ta journée,"), size: 26)
                        GlassWord(String(localized: "réessayer ?")) { Task { await store.load() } }
                    }
                    words(failure)
                } else {
                    SteelSentence(String(localized: "Je lis ta journée"), size: 26)
                }
            } else if eaten == 0 {
                SteelSentence(String(localized: "Ton assiette est vide."), size: 26)
                words(String(localized: "Un seul repas suffit, une photo aussi. Rien n’oblige à tout noter."))
            } else {
                VStack(spacing: 2) {
                    Text(SteelFoodWords.kcal(eaten)).font(SteelType.fixed(72, weight: .semibold)).tracking(-3).monospacedDigit().contentTransition(.numericText(value: eaten))
                    Text("kcal notées").font(SteelType.font(16)).foregroundStyle(SharpitColor.slate)
                }
                .accessibilityElement(children: .combine)
                words(store.isToday ? SteelFoodWords.room(eaten: eaten, goal: store.goal, trained: store.trained) : String(localized: "On en oublie souvent un peu : prends-le comme un minimum."))
                if store.goal == nil { GlassWord(String(localized: "Fixer un objectif"), size: 16) { leaf = .goal }.padding(.top, SharpitSpacing.sm) }
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func words(_ text: String) -> some View {
        Text(text).font(SteelType.font(16)).foregroundStyle(SharpitColor.slate).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true).frame(maxWidth: 320).padding(.top, SharpitSpacing.xs)
    }

    private var choices: [SteelChoice] {
        [
            SteelChoice(title: String(localized: "Copier la veille"), symbol: "doc.on.doc") { Task { await store.log.copyFromPreviousDay(nil) } },
            SteelChoice(title: String(localized: "Mon objectif"), symbol: "target") { leaf = .goal },
            SteelChoice(title: String(localized: "Ce que je mange"), effect: store.day?.diet.isEmpty == false ? store.day?.diet.joined(separator: ", ") : nil, symbol: "leaf") { leaf = .diet },
        ]
    }

    // MARK: - What it holds

    private var inside: some View {
        SteelPart(title: String(localized: "Ce qu’il y a dedans")) {
            ForEach(SteelMacros.Kind.allCases, id: \.self) { kind in
                let value = store.eaten[kind], aim = store.aim(kind)
                VStack(spacing: SharpitSpacing.xs) {
                    SteelBeside(alignment: .firstTextBaseline, spacing: 7) {
                        HStack(spacing: 7) {
                            Circle().fill(kind.ink.color).frame(width: 9, height: 9)
                            Text(kind.name.capitalizedFirst).font(SteelType.font(16, weight: .medium))
                            Text(kind.role).font(SteelType.caption).foregroundStyle(SharpitColor.slate).lineLimit(1).minimumScaleFactor(0.8)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        HStack(alignment: .firstTextBaseline, spacing: 3) {
                            Text("\(Int(value.rounded()))").font(SteelType.font(16, weight: .semibold)).contentTransition(.numericText())
                            Text(aim.map { "/ \(Int($0.rounded())) g" } ?? "g").font(SteelType.note).foregroundStyle(SharpitColor.slate)
                        }
                        .fixedSize()
                    }
                    GeometryReader { proxy in
                        Capsule().fill(SharpitColor.slate.opacity(0.18))
                        Capsule().fill(kind.ink.color).frame(width: proxy.size.width * min(1, aim.map { $0 > 0 ? value / $0 : 0 } ?? 0)).shadow(color: kind.ink.color.opacity(0.4), radius: 4, y: 1).animation(.smooth, value: value)
                    }
                    .frame(height: 7).geometryGroup()
                }
                .padding(.top, SharpitSpacing.md)
                .redacted(reason: store.lacksDay ? .placeholder : [])
                .accessibilityElement(children: .combine)
            }
        }
    }

    // MARK: - The usual ones

    @ViewBuilder
    private var usual: some View {
        let foods = store.log.usual
        if !foods.isEmpty {
            SteelPart(title: String(localized: "Remettre"), trailing: SteelFoodWords.within(next)) {
                SteelWordFlow(gap: 9) {
                    ForEach(foods, id: \.product.id) { food in
                        SteelUsualFood(food: food) { store.add(food.product, grams: food.lastGrams, to: next) }
                    }
                }
                .padding(.top, SharpitSpacing.sm)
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
                        row(meal.label, line(marked, meal.entries.map(\.name)), foods: SteelServing.foods(of: meal), kcal: meal.calories, lines: marked == nil ? 2 : 3)
                    }
                    .buttonStyle(.sharpitPressable)
                }
            }
        }
    }

    /// A meal on its own plate, an empty one while nothing is written in it.
    private func row(_ name: String, _ note: String, foods: [SteelServing.Food], kcal: Double, lines: Int, isSkipped: Bool = false, lacksNote: Bool = false) -> some View {
        HStack(spacing: 14) {
            if !typeSize.isAccessibilitySize {
                SteelPlateView(foods: foods, goal: (store.goal ?? 2_400) * 0.4, side: 58, isSmall: true).overlay {
                    if foods.isEmpty { Image(systemName: isSkipped ? "forward.end" : "plus").font(.system(size: 15, weight: .medium)).foregroundStyle(SharpitColor.slate).accessibilityHidden(true) }
                }
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(name).font(SteelType.font(16, weight: .medium))
                Text(note).font(SteelType.caption).foregroundStyle(SharpitColor.slate).lineLimit(typeSize.isAccessibilitySize ? nil : lines).redacted(reason: lacksNote ? .placeholder : []).accessibilityHidden(lacksNote)
            }
            .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
            if !foods.isEmpty {
                SteelEnergy(kcal: kcal)
                SteelPoint()
            }
        }
        .padding(.vertical, 12)
        .contentShape(.rect)
        .overlay(alignment: .bottom) { SharpitColor.divider.frame(height: 1) }
        .accessibilityElement(children: .combine)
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
                    row(
                        SteelFoodWords.meal(section.meal), isSkipped ? String(localized: "sauté") : isEmpty ? String(localized: "rien de noté") : line(marked, section.entries.map(\.name)),
                        foods: section.entries.map(SteelServing.Food.init), kcal: section.kcal, lines: marked == nil ? 2 : 3, isSkipped: isSkipped, lacksNote: store.lacksMeals && !isSkipped
                    )
                }
                .buttonStyle(.sharpitPressable)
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
            // What he writes runs to several lines: here its first words, as a line of the page, the whole on its own.
            Button { leaf = .coach } label: {
                HStack(spacing: 14) {
                    if !typeSize.isAccessibilitySize { SteelKnot(size: 34, isStill: true).frame(width: 58, height: 58) }
                    VStack(alignment: .leading, spacing: 2) {
                        Text("L’avis de ton coach").font(SteelType.font(16, weight: .medium))
                        Text(read.verdict.headline).font(SteelType.caption).foregroundStyle(SharpitColor.slate).lineLimit(typeSize.isAccessibilitySize ? nil : 2)
                    }
                    .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
                    SteelPoint()
                }
                .contentShape(.rect)
                .accessibilityElement(children: .combine)
            }
            .buttonStyle(.sharpitPressable)
            .padding(.top, SharpitSpacing.xl)
        case .proRequired where store.log.hasEntries:
            SteelWordFlow {
                SteelSentence(String(localized: "Ton coach lit ta journée avec"), size: 19)
                GlassWord("SharpIt Pro.", size: 19) { isAskingPro = true }
            }
            .padding(.top, SharpitSpacing.xl)
        case .awaitingDayEnd: Text("Ton coach lira ta journée ce soir.").font(SteelType.label).foregroundStyle(SharpitColor.slate).padding(.top, SharpitSpacing.xl)
        default: EmptyView()
        }
    }

    // MARK: - Behind

    @ViewBuilder
    private var weeks: some View {
        let days = store.weeks, logged = days.filter { $0.kcal != nil }.count
        if logged > 0 {
            SteelPart(title: days.count > 20 ? String(localized: "Tes cinq semaines") : String(localized: "Tes deux semaines"), trailing: logged == 1 ? String(localized: "1 jour noté") : String(localized: "\(logged) jours notés")) {
                SteelFoodWeeks(days: days, goal: store.goal ?? 2_400, shown: TrainingDayId.date(store.dayId)).frame(maxWidth: .infinity).padding(.top, SharpitSpacing.sm)
                if let full = store.day?.fullDays { SteelFigured(value: "\(SteelFoodWords.kcal((full.calories / 10).rounded() * 10)) kcal", word: String(localized: "une journée complète")).padding(.top, SharpitSpacing.xs) }
            }
        }
    }
}

/// What the coach makes of the day: his verdict, what to do about it, and what he saw.
private struct SteelFoodReadingPage: View {
    let store: SteelFoodStore

    var body: some View {
        SteelLeaf(small: String(localized: "L’avis de ton coach"), sky: .flame) {
            if case .ready(let read) = store.day?.coachReading {
                SteelSentence(read.verdict.headline, size: 26).padding(.top, SharpitSpacing.xs)
                SteelPart(title: String(localized: "À faire")) { words(read.action.text) }
                // Two findings may bear on the same subject.
                ForEach(Array(read.findings.enumerated()), id: \.offset) { _, finding in
                    SteelPart(title: NutritionReadout.jobLabel(finding.job)) { words(finding.text) }
                }
            }
        }
    }

    private func words(_ text: String) -> some View {
        Text(text).font(SteelType.font(16)).lineSpacing(2).foregroundStyle(SharpitColor.slate).fixedSize(horizontal: false, vertical: true).padding(.top, SharpitSpacing.xxs)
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
