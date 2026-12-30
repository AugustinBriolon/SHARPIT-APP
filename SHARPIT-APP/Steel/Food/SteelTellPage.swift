import SwiftUI

/// A meal described or photographed, told food by food as it is read, understood dish by dish, checked, then added whole.
struct SteelTellPage: View {
    let store: SteelFoodStore
    var onAdded: (String) -> Void = { _ in }

    private enum Phase: Int { case telling, reading, understood }
    /// How long the button stays deaf once it has changed.
    private static let breath: Duration = .milliseconds(500)
    /// How long the athlete stops writing before the meal is read ahead of them.
    private static let rest: Duration = .milliseconds(400)
    private static let wordsWorthReading = 5

    @State private var meal: FoodLogMeal
    @State private var time: FoodEatenTime
    @State private var words: String
    @State private var photo: Data?
    /// Asked once the page is there: the camera opens over it.
    @State private var request: PhotoSource?
    @State private var phase = Phase.telling
    @State private var dishes: [DescribedDish] = []
    /// The read under way, begun ahead of the tap when the athlete rested from writing.
    @State private var current: SteelMealRead?
    /// The read on screen.
    @State private var shown: SteelMealRead?
    @State private var readsAheadLeft = 6
    /// The foods last recognised in what is being written: they stay while the next read is on its way.
    @State private var glimpsed: [V1ReadFood] = []
    /// The words that read was made from: rewritten, it no longer speaks of what is on screen.
    @State private var glimpsedWords = ""
    /// Which picture each line has, from the read on: a line taken away leaves the others theirs.
    @State private var places: [DescribedFoodLine.ID: Int] = [:]
    @State private var turned = ContinuousClock.now
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// The hour, asked out of its word.
    @State private var isPickingTime = false
    /// The meal is on screen, a chain's own menu still being looked up.
    @State private var isChecking = false
    @State private var job: Task<Void, Never>?
    @State private var reading: [String] = []
    @State private var failure: String?
    @State private var isRefused = false
    @State private var weighing: DescribedFoodLine.ID?
    @State private var grams = 100
    @State private var isAskingPro = false
    @State private var dictation = CoachDictation()
    @FocusState private var isWriting: Bool
    private let source: PhotoSource?
    @Environment(ProStore.self) private var pro: ProStore?
    @Environment(\.dismiss) private var dismiss

    init(store: SteelFoodStore, meal: FoodLogMeal, source: PhotoSource? = nil, words: String = "", onAdded: @escaping (String) -> Void = { _ in }) {
        (self.store, self.source, self.onAdded) = (store, source, onAdded)
        _meal = State(initialValue: meal)
        _time = State(initialValue: .initial(meal: meal, trainingDayId: store.dayId))
        _words = State(initialValue: words)
    }

    private var isPro: Bool { store.isPro ?? pro?.isPro ?? false }
    private var said: String { words.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var total: DescribedMealTotal { DescribedMealTotal(dishes.flatMap(\.lines)) }

    var body: some View {
        SteelLeaf(small: SteelFoodWords.meal(meal)) {
            VStack(alignment: .leading, spacing: 0) {
                switch phase {
                case .telling: VStack(alignment: .leading, spacing: 0) { telling }.transition(.steelTurn)
                case .reading: VStack(alignment: .leading, spacing: 0) { underWay }.transition(.steelTurn)
                case .understood: VStack(alignment: .leading, spacing: 0) { understood }.transition(.steelTurn)
                }
            }
            .overlayPreferenceValue(SteelSpots.self) { spots in pictures(at: spots) }
        } action: {
            // One button all along, under the same thumb: only what it does changes.
            Button { act() } label: { Text(actionTitle).contentTransition(.numericText()).id(phase).transition(.steelTurn) }
                .buttonStyle(phase == .reading ? .steelCold : .steelTempered)
                .disabled(!canAct)
                .animation(.snappy, value: actionTitle)
        }
        .photoPicking($request) { image in Task { await take(image) } }
        .sheet(isPresented: $isAskingPro) { if let pro { SteelProPage(store: pro) } }
        .task {
            guard let source, photo == nil, dishes.isEmpty else { return }
            // A Free athlete's week of photos is known before a camera opens for nothing.
            await store.allowance.load()
            if !store.allowance.isSpent() { request = source }
        }
        .onDisappear {
            if dictation.isListening { dictation.stop() }
            job?.cancel()
            current?.cancel()
        }
        .task(id: said) { await readAhead() }
        .onChange(of: phase) { turned = .now }
        .onChange(of: current?.found) { _, found in
            if let found, !found.isEmpty { (glimpsed, glimpsedWords) = (found, current?.words ?? "") }
        }
        .onChange(of: said) { _, said in if !said.hasPrefix(glimpsedWords) { (glimpsed, glimpsedWords) = ([], "") } }
    }

    // MARK: - The button

    private var actionTitle: String {
        switch phase {
        case .telling: String(localized: "Analyser")
        case .reading: String(localized: "Arrêter")
        case .understood: String(localized: "Ajouter \(SteelFoodWords.kcal(total.kcal)) kcal")
        }
    }

    private var canAct: Bool {
        switch phase {
        case .telling: photo != nil || (said.count >= 3 && isPro)
        case .reading: true
        case .understood: !ready.isEmpty
        }
    }

    private func act() {
        // A second touch meant for what the button did a moment ago must not add a meal nobody has read.
        guard turned.duration(to: .now) > Self.breath else { return }
        switch phase {
        case .telling: analyse()
        case .reading: stop()
        case .understood: add()
        }
    }

    // MARK: - The pictures

    /// Drawn once, over the pages: a food's picture goes whole from the words to its line while the words
    /// around it change. Each page only keeps its place.
    private func pictures(at spots: [SteelSpot: Anchor<CGRect>]) -> some View {
        GeometryReader { page in
            ForEach(names, id: \.place) { food in
                if let spot = spots[SteelSpot(page: phase.rawValue, place: food.place)] {
                    let frame = page[spot]
                    SteelDish(food.name)
                        // Another picture turns in the same tile; the tile itself stays.
                        .modifier(SteelBloom(isStill: reduceMotion, order: phase == .telling ? food.place : 0))
                        .position(x: frame.midX, y: frame.midY)
                        .transition(.opacity)
                }
            }
        }
        .allowsHitTesting(false)
        .animation(reduceMotion ? nil : .smooth(duration: 0.45), value: phase)
        .animation(reduceMotion ? nil : .spring(duration: 0.4, bounce: 0.3), value: glimpses)
    }

    /// The pictures of what is being written: the ones the iPhone knows, with the words themselves, until the read
    /// ahead has found more.
    private var glimpses: [String] {
        guard photo == nil else { return [] }
        let known = SteelMealGlimpse.names(in: said).filter { SteelFoodSigns.shared.sign($0) != SteelFoodWords.plate }
        return glimpsed.count > known.count ? glimpsed.map(\.name) : known
    }

    private var names: [(place: Int, name: String)] {
        switch phase {
        case .telling: glimpses.enumerated().map { ($0.offset, $0.element) }
        case .reading: (current?.found ?? []).enumerated().map { ($0.offset, $0.element.name) }
        case .understood: dishes.flatMap(\.lines).compactMap { line in places[line.id].map { ($0, line.name) } }
        }
    }

    private func spot(_ place: Int, on page: Phase) -> some View {
        Color.clear.frame(width: 44, height: 44).anchorPreference(key: SteelSpots.self, value: .bounds) { [SteelSpot(page: page.rawValue, place: place): $0] }
    }

    // MARK: - Telling

    @ViewBuilder
    private var telling: some View {
        SteelSentence(source == nil ? String(localized: "Décris ce que tu as mangé.") : String(localized: "Montre-moi ton assiette."), size: 26).padding(.top, SharpitSpacing.xs)
        picture.padding(.top, SharpitSpacing.lg)
        if isPro {
            HStack(alignment: .top, spacing: 8) {
                TextField("Ton repas", text: $words, prompt: Text(photo == nil ? "Un filet de dorade, une salade de lentilles, un bout de gouda" : "Une précision ? La moitié, sans sauce").foregroundStyle(SteelColor.prompt), axis: .vertical)
                    .font(SteelType.font(19)).lineLimit(3...10).focused($isWriting)
                Button { if dictation.isListening { dictation.stop() } else { Task { await dictation.start(typed: words) { words = $0 } } } } label: {
                    Image(systemName: dictation.isListening ? "stop.fill" : "mic").font(.system(size: 18, weight: .medium)).frame(width: 44, height: 44).contentShape(.circle)
                }
                .buttonStyle(.plain).glassEffect(.regular.interactive(), in: .circle)
                .accessibilityLabel(dictation.isListening ? "Arrêter la dictée" : "Dicter")
            }
            .padding(.top, SharpitSpacing.md)
            .onAppear { if source == nil { isWriting = true } }
        } else if source == nil {
            SteelWordFlow {
                SteelSentence(String(localized: "Décrire un repas, c’est avec"), size: 19)
                GlassWord("SharpIt Pro.", size: 19) { isAskingPro = true }
            }
            .padding(.top, SharpitSpacing.md)
        }
        if let failure { Text(failure).font(SteelType.label).foregroundStyle(SharpitColor.slate).fixedSize(horizontal: false, vertical: true).padding(.top, SharpitSpacing.md) }
        if let quota = store.allowance.quota {
            if store.allowance.isSpent(), quota.isFree {
                VStack(alignment: .leading, spacing: 8) {
                    Text(MealPhotoAllowanceReadout.capMessage(quota)).font(SteelType.label).lineSpacing(2).foregroundStyle(SharpitColor.slate).fixedSize(horizontal: false, vertical: true)
                    GlassWord("SharpIt Pro", size: 16) { isAskingPro = true }
                }
                .padding(.top, SharpitSpacing.md)
            } else {
                HStack(spacing: 10) {
                    SteelSoftButton(photo == nil ? String(localized: "Photo") : String(localized: "Une autre photo"), symbol: "camera") { request = .camera }
                    SteelSoftButton(String(localized: "Mes photos"), symbol: "photo") { request = .library }
                }
                .padding(.top, SharpitSpacing.lg)
                if let left = MealPhotoAllowanceReadout.remainingLine(quota) { Text(left).font(SteelType.caption).foregroundStyle(SharpitColor.slate).padding(.top, SharpitSpacing.sm) }
            }
        }
        // Last on the page: nothing moves when the first one comes.
        if !glimpses.isEmpty {
            SteelWordFlow(gap: 8) {
                ForEach(glimpses.indices, id: \.self) { spot($0, on: .telling) }
            }
            .padding(.top, SharpitSpacing.lg)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Déjà reconnus : \(glimpses.formatted(.list(type: .and)))")
        }
    }

    @ViewBuilder
    private var picture: some View {
        if let image = photo.flatMap(UIImage.init(data:)) {
            Image(uiImage: image).resizable().scaledToFill().frame(maxWidth: .infinity).frame(height: 220).clipShape(.rect(cornerRadius: SharpitRadius.large)).accessibilityLabel("Ta photo")
        }
    }

    private func take(_ image: UIImage?) async {
        guard let image else { return }
        let small = await Task.detached { CoachPhoto.prepared(image, longEdge: CoachPhoto.mealLongEdge) }.value
        guard let small else {
            failure = String(localized: "Cette photo n’a pas pu être lue.")
            return
        }
        (photo, isRefused) = (small, false)
        analyse()
    }

    // MARK: - Reading

    @ViewBuilder
    private var underWay: some View {
        SteelSentence(photo == nil ? String(localized: "J’analyse ton repas") : String(localized: "Je regarde ton assiette"), size: 26).padding(.top, SharpitSpacing.xs)
        if photo == nil { Text(said).font(SteelType.label).lineSpacing(2).foregroundStyle(SharpitColor.slate).lineLimit(3).padding(.top, SharpitSpacing.sm) }
        picture.padding(.top, SharpitSpacing.lg)
        foundFoods.padding(.top, SharpitSpacing.lg)
    }

    /// Each food takes its place as soon as it is read, over the ones still on their way.
    private var foundFoods: some View {
        let found = current?.found ?? []
        return VStack(spacing: 4) {
            ForEach(Array(found.enumerated()), id: \.offset) { index, food in
                HStack(spacing: 14) {
                    spot(index, on: .reading)
                    SteelFoodRow(name: food.name, note: "\(Int(food.grams)) g", showsDish: false) { EmptyView() }
                }
                .transition(reduceMotion ? .opacity : .opacity.combined(with: .offset(y: 12)))
            }
            // A food takes a waiting line's place: the list does not fold and open again.
            SteelFoodWait(count: max(1, 3 - found.count), hasPlus: false).accessibilityLabel("Analyse en cours")
        }
        .animation(.smooth, value: found)
    }

    /// Reads the meal while the athlete rests from writing, so it is there when they ask for it.
    private func readAhead() async {
        guard phase == .telling, photo == nil, isPro, said.count >= Self.wordsWorthReading, current?.words != said else { return }
        current?.cancel()
        try? await Task.sleep(for: Self.rest)
        guard !Task.isCancelled, phase == .telling, photo == nil, readsAheadLeft > 0 else { return }
        readsAheadLeft -= 1
        current = SteelMealRead(words: said, photo: nil, ahead: true, log: store.log)
    }

    private func analyse() {
        guard phase != .reading else { return }
        if dictation.isListening { dictation.stop() }
        // The keyboard goes with the page, not before it.
        defer { isWriting = false }
        job?.cancel()
        let words = FoodDescribeFlow.sentWords(said, isPro: isPro)
        let read: SteelMealRead
        if let current, current.words == words, current.photo == photo, !current.hasFailed, !isSpent(current) {
            read = current
        } else {
            current?.cancel()
            read = SteelMealRead(words: words, photo: photo, ahead: false, log: store.log)
            current = read
        }
        failure = nil
        // Already read while it was written: shown by the touch itself, before the keyboard has left.
        if let first = read.first {
            let estimate = present(first, of: read)
            job = Task { await correct(estimate, with: read) }
            return
        }
        withAnimation(.smooth) { phase = .reading }
        job = Task { await follow(read) }
    }

    /// Already shown once: the same words sent again ask for another read.
    private func isSpent(_ read: SteelMealRead) -> Bool { shown === read }

    private func stop() {
        job?.cancel()
        current?.cancel()
        current = nil
        withAnimation(.smooth) { phase = dishes.isEmpty ? .telling : .understood }
    }

    private func described(_ read: V1DescribedFoodList, in words: String) -> [DescribedDish] {
        read.asDishes.map { DescribedDish(from: $0, fallbackName: words.isEmpty ? DescribedMealTotal.photoMealName : words, isPhotoEstimate: photo != nil) }
    }

    private func present(_ meal: V1DescribedFoodList, of read: SteelMealRead) -> [DescribedDish] {
        let estimate = described(meal, in: read.words)
        shown = read
        places = Dictionary(uniqueKeysWithValues: estimate.flatMap(\.lines).enumerated().map { ($0.element.id, $0.offset) })
        withAnimation(.smooth) { (dishes, reading, phase, isChecking) = (estimate, [], .understood, read.last == nil) }
        return estimate
    }

    /// The last word on the meal. Its failure leaves the estimate: only the chain's menu was missed.
    private func correct(_ estimate: [DescribedDish], with read: SteelMealRead) async {
        let last = try? await read.lastMeal()
        guard !Task.isCancelled else { return }
        if let last {
            store.allowance.update(last.photoQuota)
            let final = described(last, in: read.words)
            let corrected = DescribedDish.corrected(dishes, estimate: estimate, by: final)
            for (old, new) in zip(dishes.flatMap(\.lines), corrected.flatMap(\.lines)) { places[new.id] = places[old.id] }
            withAnimation(.smooth) {
                dishes = corrected
                reading = photo == nil ? [] : last.reading?.sentences ?? []
            }
        }
        withAnimation(.smooth) { isChecking = false }
    }

    private func follow(_ read: SteelMealRead) async {
        do {
            let first = try await read.firstMeal()
            guard !Task.isCancelled else { return }
            await correct(present(first, of: read), with: read)
        } catch where Task.isCancelled {
            // Stopped by the athlete, who is already back on their words.
        } catch SharpitAPIError.proRequired {
            phase = .telling
            isAskingPro = true
        } catch {
            store.allowance.update((error as? FoodDescribeRefusal)?.photoQuota)
            isRefused = error is FoodDescribeRefusal
            withAnimation(.smooth) {
                failure = (error as? LocalizedError)?.errorDescription ?? String(localized: "Impossible de lire ce repas.")
                phase = dishes.isEmpty ? .telling : .understood
            }
        }
    }

    // MARK: - Understood

    @ViewBuilder
    private var understood: some View {
        let count = dishes.reduce(0) { $0 + $1.lines.count }
        SteelAsk(lead: String(localized: "J’ai compris"), word: count == 1 ? String(localized: "1 aliment.") : String(localized: "\(count) aliments."), choices: [
            SteelChoice(title: String(localized: "J’ai oublié quelque chose"), effect: said.isEmpty ? nil : String(said.prefix(60)), symbol: "plus.bubble") { withAnimation(.smooth) { phase = .telling } },
            SteelChoice(title: String(localized: "Recommencer"), symbol: "arrow.counterclockwise") { withAnimation(.smooth) { (phase, dishes, words, photo) = (.telling, [], "", nil) } },
        ])
        .padding(.top, SharpitSpacing.xs)
        SteelWordFlow {
            SteelSentence(String(localized: "C’était"), size: 19)
            GlassMenu(SteelFoodWords.within(meal), size: 19, choices: FoodLogMeal.allCases.map { option in
                SteelChoice(title: SteelFoodWords.meal(option), isChosen: option == meal) {
                    withAnimation(.snappy) { meal = option }
                    time.follow(meal: option, trainingDayId: store.dayId)
                }
            })
            SteelSentence(String(localized: "à"), size: 19)
            GlassWord(FoodEatenTime.clock(time.minute), size: 19) { isPickingTime = true }
                .accessibilityLabel("Heure")
                .accessibilityValue(FoodEatenTime.clock(time.minute))
                .steelPopover(isPresented: $isPickingTime) { SteelClockPanel(time: $time) }
        }
        .padding(.top, SharpitSpacing.sm)
        picture.padding(.top, SharpitSpacing.md)
        SteelMacroTrack(macros: SteelMacros(total)).padding(.top, SharpitSpacing.lg)
        if let failure { Text(failure).font(SteelType.label).foregroundStyle(SharpitColor.slate).padding(.top, SharpitSpacing.md) }
        ForEach($dishes) { $dish in
            VStack(alignment: .leading, spacing: 4) {
                // A dish of one food is that food: its name is not said twice.
                if dish.lines.count > 1 {
                    SteelDishHead(title: dish.name, choices: [
                        SteelChoice(title: String(localized: "Retirer ce plat"), isDestructive: true) { removeDish(dish.id) },
                    ])
                }
                ForEach($dish.lines) { $line in row($line, in: dish.id) }
            }
            .padding(.top, followsALoneFood(dish) ? 4 : 22)
        }
        // Read against today and this hour: moved elsewhere, its sentences are no longer true.
        ForEach(MealPhotoReadingRule.applies(trainingDayId: store.dayId, eatenMinute: time.sent) ? reading : [], id: \.self) { Text($0).font(SteelType.label).lineSpacing(2).foregroundStyle(SharpitColor.slate).fixedSize(horizontal: false, vertical: true).padding(.top, SharpitSpacing.sm) }
        Text(isChecking ? String(localized: "Je vérifie la carte de l’enseigne…") : DescribedMealTotal.sourcesCaption).font(SteelType.caption).foregroundStyle(SharpitColor.slate).padding(.top, SharpitSpacing.lg)
    }

    /// Foods that are each a dish of their own stand together, as one list.
    private func followsALoneFood(_ dish: DescribedDish) -> Bool {
        guard dish.lines.count == 1, let index = dishes.firstIndex(where: { $0.id == dish.id }), index > 0 else { return false }
        return dishes[index - 1].lines.count == 1
    }

    private func row(_ line: Binding<DescribedFoodLine>, in dish: DescribedDish.ID) -> some View {
        let food = line.wrappedValue
        // Two touches on one line: the picture changes the emoji, the rest of it the weight.
        return HStack(spacing: 14) {
            SteelDishButton(name: food.name, side: 44, isDrawn: false)
                .background { if let place = places[food.id] { spot(place, on: .understood) } }
            weight(food, line, in: dish)
        }
    }

    private func weight(_ food: DescribedFoodLine, _ line: Binding<DescribedFoodLine>, in dish: DescribedDish.ID) -> some View {
        Button {
            grams = Int((food.gramsValue ?? 100).rounded())
            weighing = food.id
        } label: {
            SteelFoodRow(food.name, note: "\(weighing == food.id ? "\(grams)" : food.gramsText) g", kcal: food.per100g.kcal * (food.gramsValue ?? 0) / 100, isToCheck: food.needsCheck, showsDish: false)
        }
        .buttonStyle(.plain)
        .steelPopover(isPresented: Binding(get: { weighing == food.id }, set: { if !$0, weighing == food.id { weighing = nil } }), width: 330) {
            VStack(alignment: .leading, spacing: 0) {
                SteelGramsPanel(grams: $grams)
                ForEach(food.alternatives) { other in
                    Button("Plutôt \(other.name)") {
                        line.wrappedValue.choose(other)
                        weighing = nil
                    }
                    .font(SteelType.label).buttonStyle(.plain).frame(maxWidth: .infinity, minHeight: 44)
                }
                Button(role: .destructive) {
                    weighing = nil
                    withAnimation(.smooth) { remove(food.id, from: dish) }
                } label: {
                    SharpitDeleteLabel(title: String(localized: "Retirer")).font(SteelType.label).frame(maxWidth: .infinity, minHeight: 44).contentShape(.rect)
                }
                .buttonStyle(.plain)
            }
            .padding(.bottom, 8)
            .onChange(of: grams) { _, value in line.wrappedValue.gramsText = "\(value)" }
        }
    }

    private func removeDish(_ id: DescribedDish.ID) { withAnimation(.smooth) { dishes.removeAll { $0.id == id } } }

    private func remove(_ line: DescribedFoodLine.ID, from dish: DescribedDish.ID) {
        guard let index = dishes.firstIndex(where: { $0.id == dish }) else { return }
        dishes[index].lines.removeAll { $0.id == line }
        if dishes[index].lines.isEmpty { dishes.remove(at: index) }
    }

    private var ready: [DescribedDishDrafts] {
        dishes.compactMap { $0.drafts(trainingDayId: store.dayId, meal: meal) }.map { dish in
            var dish = dish
            for index in dish.drafts.indices { dish.drafts[index].eatenMinute = time.sent }
            return dish
        }
    }

    /// One request a dish, in the order told: each is stored whole or not at all.
    private func add() {
        let dishes = ready
        Task { for dish in dishes { await store.log.add(dish.drafts, groupLabel: dish.name) } }
        dishes.compactMap(\.name).forEach(onAdded)
        dismiss()
    }
}

/// Grows where it stands. Not a scale transition: over `position`, that one grows from the middle of the page.
/// It leaps out of the words above, a beat after the one before when several come at once.
private struct SteelBloom: ViewModifier {
    let isStill: Bool
    let order: Int
    @State private var isOpen = false

    func body(content: Content) -> some View {
        content
            .scaleEffect(isOpen || isStill ? 1 : 0.2)
            .rotationEffect(.degrees(isOpen || isStill ? 0 : -24))
            .offset(y: isOpen || isStill ? 0 : -26)
            .onAppear { withAnimation(.spring(duration: 0.45, bounce: 0.42).delay(0.04 * Double(min(order, 5)))) { isOpen = true } }
    }
}

/// Where a page of the read keeps a food's picture.
private nonisolated struct SteelSpot: Hashable {
    let page: Int
    let place: Int
}

private nonisolated struct SteelSpots: PreferenceKey {
    static let defaultValue: [SteelSpot: Anchor<CGRect>] = [:]
    static func reduce(value: inout [SteelSpot: Anchor<CGRect>], nextValue: () -> [SteelSpot: Anchor<CGRect>]) { value.merge(nextValue()) { $1 } }
}
