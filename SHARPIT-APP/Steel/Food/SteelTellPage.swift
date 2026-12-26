import SwiftUI

/// A meal described or photographed, told food by food as it is read, understood dish by dish, checked, then added whole.
struct SteelTellPage: View {
    let store: SteelFoodStore
    var onAdded: (String) -> Void = { _ in }

    private enum Phase { case telling, reading, understood }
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
            switch phase {
            case .telling: telling
            case .reading:
                SteelSentence(photo == nil ? String(localized: "J’analyse ton repas") : String(localized: "Je regarde ton assiette"), size: 26).padding(.top, 8)
                if photo == nil { Text(said).font(SteelType.label).lineSpacing(2).foregroundStyle(SharpitColor.slate).lineLimit(3).padding(.top, 10) }
                picture.padding(.top, 20)
                foundFoods.padding(.top, 22)
            case .understood: understood
            }
        } action: {
            switch phase {
            case .telling:
                Button("Analyser") { analyse() }.buttonStyle(.steelTempered).disabled(photo == nil && (said.count < 3 || !isPro))
            case .reading:
                SteelSoftButton(String(localized: "Arrêter"), symbol: "stop.fill") { stop() }.frame(maxWidth: .infinity)
            case .understood:
                Button("Ajouter \(SteelFoodWords.kcal(total.kcal)) kcal") { add() }.buttonStyle(.steelTempered).disabled(ready.isEmpty)
            }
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
    }

    // MARK: - Telling

    @ViewBuilder
    private var telling: some View {
        SteelSentence(source == nil ? String(localized: "Décris ce que tu as mangé.") : String(localized: "Montre-moi ton assiette."), size: 26).padding(.top, 8)
        picture.padding(.top, 20)
        if isPro {
            HStack(alignment: .top, spacing: 8) {
                TextField("Ton repas", text: $words, prompt: Text(photo == nil ? "Un filet de dorade, une salade de lentilles, un bout de gouda" : "Une précision ? La moitié, sans sauce").foregroundStyle(SteelColor.prompt), axis: .vertical)
                    .font(SteelType.font(20)).lineLimit(3...10).focused($isWriting)
                Button { if dictation.isListening { dictation.stop() } else { Task { await dictation.start(typed: words) { words = $0 } } } } label: {
                    Image(systemName: dictation.isListening ? "stop.fill" : "mic").font(.system(size: 18, weight: .medium)).frame(width: 44, height: 44).contentShape(.circle)
                }
                .buttonStyle(.plain).glassEffect(.regular.interactive(), in: .circle)
                .accessibilityLabel(dictation.isListening ? "Arrêter la dictée" : "Dicter")
            }
            .padding(.top, 18)
            .onAppear { if source == nil { isWriting = true } }
        } else if source == nil {
            SteelWordFlow {
                SteelSentence(String(localized: "Décrire un repas, c’est avec"), size: 22)
                GlassWord("SharpIt Pro.", size: 22) { isAskingPro = true }
            }
            .padding(.top, 18)
        }
        if let failure { Text(failure).font(SteelType.label).foregroundStyle(SharpitColor.slate).fixedSize(horizontal: false, vertical: true).padding(.top, 16) }
        if let quota = store.allowance.quota {
            if store.allowance.isSpent(), quota.isFree {
                VStack(alignment: .leading, spacing: 8) {
                    Text(MealPhotoAllowanceReadout.capMessage(quota)).font(SteelType.label).lineSpacing(2).foregroundStyle(SharpitColor.slate).fixedSize(horizontal: false, vertical: true)
                    GlassWord("SharpIt Pro", size: 17) { isAskingPro = true }
                }
                .padding(.top, 16)
            } else {
                HStack(spacing: 10) {
                    SteelSoftButton(photo == nil ? String(localized: "Prendre une photo") : String(localized: "Une autre photo"), symbol: "camera") { request = .camera }
                    SteelSoftButton(String(localized: "Mes photos"), symbol: "photo") { request = .library }
                }
                .padding(.top, 20)
                if let left = MealPhotoAllowanceReadout.remainingLine(quota) { Text(left).font(SteelType.caption).foregroundStyle(SharpitColor.slate).padding(.top, 10) }
            }
        }
    }

    @ViewBuilder
    private var picture: some View {
        if let image = photo.flatMap(UIImage.init(data:)) {
            Image(uiImage: image).resizable().scaledToFill().frame(maxWidth: .infinity).frame(height: 220).clipShape(.rect(cornerRadius: 28)).accessibilityLabel("Ta photo")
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

    /// Each food takes its place as soon as it is read, over the ones still on their way.
    private var foundFoods: some View {
        let found = current?.found ?? []
        return VStack(spacing: 4) {
            ForEach(Array(found.enumerated()), id: \.offset) { _, food in
                SteelFoodRow(name: food.name, note: "\(Int(food.grams)) g") { EmptyView() }
                    .onAppear { SteelFoodSigns.shared.learn(food.emoji, for: food.name) }
                    .transition(.opacity.combined(with: .offset(y: 12)))
            }
            SteelFoodWait(count: found.isEmpty ? 3 : 1).accessibilityLabel("Analyse en cours")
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
        isWriting = false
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
        // Already read while it was written: no wait to show.
        if read.first == nil, read.last == nil { withAnimation(.smooth) { phase = .reading } }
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
        for food in read.asDishes.flatMap(\.items) { SteelFoodSigns.shared.learn(food.emoji, for: food.name) }
        return read.asDishes.map { DescribedDish(from: $0, fallbackName: words.isEmpty ? DescribedMealTotal.photoMealName : words, isPhotoEstimate: photo != nil) }
    }

    private func follow(_ read: SteelMealRead) async {
        do {
            let estimate = described(try await read.firstMeal(), in: read.words)
            guard !Task.isCancelled else { return }
            shown = read
            withAnimation(.smooth) { (dishes, reading, phase, isChecking) = (estimate, [], .understood, read.last == nil) }
            // Its failure leaves the meal on its estimate: only the chain's menu was missed.
            let last = try? await read.lastMeal()
            guard !Task.isCancelled else { return }
            if let last {
                store.allowance.update(last.photoQuota)
                let final = described(last, in: read.words)
                withAnimation(.smooth) {
                    dishes = DescribedDish.corrected(dishes, estimate: estimate, by: final)
                    reading = photo == nil ? [] : last.reading?.sentences ?? []
                }
            }
            withAnimation(.smooth) { isChecking = false }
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
        .padding(.top, 8)
        SteelWordFlow {
            SteelSentence(String(localized: "C’était"), size: 22)
            GlassMenu(SteelFoodWords.within(meal), size: 22, choices: FoodLogMeal.allCases.map { option in
                SteelChoice(title: SteelFoodWords.meal(option), isChosen: option == meal) {
                    withAnimation(.snappy) { meal = option }
                    time.follow(meal: option, trainingDayId: store.dayId)
                }
            })
            SteelSentence(String(localized: "à"), size: 22)
            GlassWord(FoodEatenTime.clock(time.minute), size: 22) { isPickingTime = true }
                .accessibilityLabel("Heure")
                .accessibilityValue(FoodEatenTime.clock(time.minute))
                .steelPopover(isPresented: $isPickingTime) { SteelClockPanel(time: $time) }
        }
        .padding(.top, 10)
        picture.padding(.top, 16)
        SteelMacroTrack(macros: SteelMacros(total)).padding(.top, 20)
        if let failure { Text(failure).font(SteelType.label).foregroundStyle(SharpitColor.slate).padding(.top, 14) }
        ForEach($dishes) { $dish in
            VStack(alignment: .leading, spacing: 4) {
                if dishes.count > 1 || dish.lines.count > 1 {
                    SteelDishHead(title: dish.name, choices: [
                        SteelChoice(title: String(localized: "Retirer ce plat"), isDestructive: true) { removeDish(dish.id) },
                    ])
                }
                ForEach($dish.lines) { $line in row($line, in: dish.id) }
            }
            .padding(.top, 22)
        }
        // Read against today and this hour: moved elsewhere, its sentences are no longer true.
        ForEach(MealPhotoReadingRule.applies(trainingDayId: store.dayId, eatenMinute: time.sent) ? reading : [], id: \.self) { Text($0).font(SteelType.label).lineSpacing(2).foregroundStyle(SharpitColor.slate).fixedSize(horizontal: false, vertical: true).padding(.top, 10) }
        Text(isChecking ? String(localized: "Je vérifie la carte de l’enseigne…") : DescribedMealTotal.sourcesCaption).font(SteelType.caption).foregroundStyle(SharpitColor.slate).padding(.top, 22)
    }

    private func row(_ line: Binding<DescribedFoodLine>, in dish: DescribedDish.ID) -> some View {
        let food = line.wrappedValue
        // Two touches on one line: the picture changes the emoji, the rest of it the weight.
        return HStack(spacing: 14) {
            SteelDishButton(name: food.name, side: 44)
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
        .steelPopover(isPresented: Binding(get: { weighing == food.id }, set: { if !$0, weighing == food.id { weighing = nil } }), width: 330, edge: nil) {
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
