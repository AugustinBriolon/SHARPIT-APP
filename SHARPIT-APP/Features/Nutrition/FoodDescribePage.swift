import SwiftUI

/// A meal told in words or photographed → its dishes, each estimated on its own with editable
/// grams (Pro). A dish of several foods is logged as one named meal (SHARPIT ADR-134); a dish of
/// one food as that food. A photo is sent once to be read and kept nowhere (`docs/adr/0079`).
struct FoodDescribePage: View {
    let trainingDayId: String
    let meal: FoodLogMeal
    let client: any FoodLogServing
    let tokenProvider: () async throws -> String
    /// The dishes to log, each with the name its foods are grouped under.
    let onAdd: ([DescribedDishDrafts]) -> Void
    /// The Debug screen demo has no Pro store to ask.
    var isProOverride: Bool?
    /// The meal photos left, refreshed from each answer; nil where no photo can arrive.
    var allowance: MealPhotoAllowance?

    @Environment(ProStore.self) private var pro: ProStore?
    @Environment(\.dismiss) private var dismiss
    @State private var description = ""
    /// The photo the page was opened on: still being made small, or ready to send.
    @Binding private var arrivingPhoto: MealPhotoArrival
    /// The meal's photo, as it is sent (`CoachPhoto.prepared`). Held by this page only.
    @State private var photo: Data?
    /// A page opened on a photo sends it once, on its own.
    @State private var hasSentInitialPhoto = false
    /// The server's answer to the photo is final (no meal seen, the day's cap): sending it again
    /// is not offered (`FoodDescribeFlow.failedPhotoStep`).
    @State private var photoRefused = false
    @State private var dishes: [DescribedDish] = []
    @State private var phase: Phase = .compose
    @State private var failure: String?
    @State private var selectedMeal: FoodLogMeal
    /// The food whose grams are being set.
    @State private var editing: DescribedFoodLine.ID?
    /// When the meal was eaten: every food of every dish goes out at that time.
    @State private var eatenTime: FoodEatenTime
    /// The dishes read have come onto the page (`.revealed`).
    @State private var hasArrived = false
    /// Pro, on a photo: the coach's computed sentences on the meal against the day.
    @State private var reading: [String] = []
    /// The server refused as Pro-only (words below Pro, or a server older than the free photos).
    @State private var proRefused = false
    /// A Free athlete's week of photos is spent (a 429 that arrived anyway).
    @State private var spentQuota: V1MealPhotoQuota?
    @State private var dictation = CoachDictation()

    init(
        trainingDayId: String,
        meal: FoodLogMeal,
        client: any FoodLogServing,
        tokenProvider: @escaping () async throws -> String,
        isProOverride: Bool? = nil,
        allowance: MealPhotoAllowance? = nil,
        initialDescription: String = "",
        arrivingPhoto: Binding<MealPhotoArrival> = .constant(.none),
        initialRead: V1DescribedFoodList? = nil,
        onAdd: @escaping ([DescribedDishDrafts]) -> Void
    ) {
        // A meal already read (the coach's card, SHARPIT-WEBAPP ADR-219) opens on its review.
        if let initialRead {
            _dishes = State(initialValue: initialRead.asDishes.map { DescribedDish(from: $0, fallbackName: DescribedMealTotal.photoMealName, isPhotoEstimate: true) })
            _reading = State(initialValue: initialRead.reading?.sentences ?? [])
            _phase = State(initialValue: .review)
            _hasSentInitialPhoto = State(initialValue: true)
            _hasArrived = State(initialValue: true)
        }
        self.isProOverride = isProOverride
        self.allowance = allowance
        _description = State(initialValue: initialDescription)
        _arrivingPhoto = arrivingPhoto
        self.trainingDayId = trainingDayId
        self.meal = meal
        self.client = client
        self.tokenProvider = tokenProvider
        self.onAdd = onAdd
        _selectedMeal = State(initialValue: meal)
        _eatenTime = State(initialValue: FoodEatenTime.initial(meal: meal, trainingDayId: trainingDayId))
    }

    private enum Phase {
        case compose
        case loading
        case review
    }

    private var isPro: Bool { isProOverride ?? (pro?.isPro == true) }
    private var words: String { description.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var canGenerate: Bool { (words.count >= 3 || photo != nil) && phase != .loading }
    /// The photo is on its way to the page, not sent yet.
    private var awaitsPhoto: Bool { !hasSentInitialPhoto && arrivingPhoto != .none }
    /// Words are Pro; a photo alone is read for everyone within the allowance (`docs/adr/0080`).
    private var showsProTeaser: Bool { !isPro && (proRefused || (photo == nil && !awaitsPhoto)) }
    /// The photo is being made small or read: the review stands in its place, redacted.
    private var isReadingPhoto: Bool { awaitsPhoto || (phase == .loading && photo != nil) }
    /// The photo could not be read: it stays on the page with the reason.
    private var photoFailed: Bool { phase == .compose && photo != nil && failure != nil }
    private var failedPhotoStep: FoodDescribeFlow.FailedPhotoStep {
        FoodDescribeFlow.failedPhotoStep(isPro: isPro, refused: photoRefused)
    }

    private var readyDishes: [DescribedDishDrafts] {
        dishes.compactMap {
            guard var dish = $0.drafts(trainingDayId: trainingDayId, meal: selectedMeal) else { return nil }
            for index in dish.drafts.indices { dish.drafts[index].eatenMinute = eatenTime.sent }
            return dish
        }
    }

    var body: some View {
        Group {
            if let spentQuota {
                MealPhotoCapTeaser(quota: spentQuota)
            } else if showsProTeaser {
                List {
                    Section {
                        SharpitProTeaser(
                            title: String(localized: "Décrire un repas"),
                            message: String(localized: "Décris ce que tu as mangé : SharpIt sépare les plats et estime chacun, à ajuster avant d’ajouter.")
                        )
                        .listRowInsets(EdgeInsets(top: SharpitSpacing.sm, leading: 0, bottom: SharpitSpacing.sm, trailing: 0))
                        .listRowBackground(Color.clear)
                    }
                    .sharpitListRows()
                }
                .sharpitGroupedList()
            } else if phase == .review || isReadingPhoto {
                reviewList
            } else if photoFailed {
                photoFailureList
            } else {
                composeList
            }
        }
        .navigationTitle("Décrire un repas")
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) {
            if spentQuota == nil, !showsProTeaser {
                SharpitBareActions {
                    if phase == .review {
                        SharpitPrimaryButton(title: addTitle) {
                            onAdd(readyDishes)
                        }
                        .disabled(readyDishes.isEmpty)
                    } else if photoFailed, failedPhotoStep == .words {
                        // The same photo can only be refused again: the one way on is words.
                        SharpitPrimaryButton(title: String(localized: "Décrire en mots"), action: describeInWords)
                    } else if photoFailed, failedPhotoStep == .anotherPhoto {
                        // Words are Pro: below it the way on is the search, and its camera.
                        SharpitPrimaryButton(title: String(localized: "Reprendre une photo")) { dismiss() }
                    } else {
                        SharpitPrimaryButton(title: generateTitle) {
                            Task { await generate() }
                        }
                        .disabled(!canGenerate)
                    }
                }
            }
        }
        // The page may open before its photo is made small: it is sent when it arrives.
        .task(id: arrivingPhoto) {
            guard case .ready(let jpeg) = arrivingPhoto, !hasSentInitialPhoto else { return }
            hasSentInitialPhoto = true
            SharpitMotion.run(SharpitMotion.reveal) { photo = jpeg }
            await generate()
        }
        .onChange(of: phase) { _, phase in hasArrived = phase == .review }
        // Pro bought from this page's teaser: what was refused below Pro can be sent again.
        .onChange(of: isPro) { _, isPro in
            guard isPro else { return }
            spentQuota = nil
            proRefused = false
            failure = nil
            photoRefused = false
        }
        .onDisappear { stopDictation() }
    }

    /// Only when the microphone is open: `stop()` also deactivates the app's shared audio session.
    private func stopDictation() {
        if dictation.isListening { dictation.stop() }
    }

    /// The meal goes in whole: « Ajouter au déjeuner », not a count of foods.
    private var addTitle: String { selectedMeal.addTitle }

    private var generateTitle: String {
        if phase == .loading || awaitsPhoto { return String(localized: "Génération…") }
        return photoFailed ? String(localized: "Réessayer") : String(localized: "Générer")
    }

    private var composeList: some View {
        List {
            if photo == nil {
                Section(
                    eyebrow: String(localized: "Ton repas"),
                    footer: String(localized: "Exemple : un œuf mayo en entrée, des lasagnes et une mousse au chocolat. Chaque plat est estimé à part.")
                ) { composeField }
                    .sharpitListRows()
            } else {
                Section(eyebrow: String(localized: "Ton repas")) { composeField }
                    .sharpitListRows()
            }

            if let failure {
                Section { failureLabel(failure) }
                    .sharpitListRows()
            }

            if phase == .loading {
                Section {
                    HStack(spacing: SharpitSpacing.sm) {
                        ProgressView()
                        Text("Estimation des plats…")
                            .foregroundStyle(SharpitColor.slate)
                    }
                }
                .sharpitListRows()
            }
        }
        .sharpitGroupedList()
    }

    /// The words, under the photo they add to when there is one.
    @ViewBuilder
    private var composeField: some View {
        if let photo {
            CoachPhotoThumbnail(jpeg: photo, side: Self.photoSide) {
                // The dictation's row goes with the photo: the microphone must not stay open behind.
                stopDictation()
                SharpitMotion.run(SharpitMotion.reveal) { self.photo = nil }
            }
            // Room for the cross, which stands out of the picture's corner.
            .padding(.top, 14)
            .listRowSeparator(.hidden)
        }
        TextField(
            photo == nil ? String(localized: "Ce midi j’ai mangé…") : String(localized: "Une précision sur ce repas (facultatif)"),
            text: $description,
            axis: .vertical
        )
        .lineLimit(4...10)
        .textInputAutocapitalization(.sentences)
        .sharpitQuantityProse()
        .disabled(phase == .loading)
        .padding(.vertical, 12)
        .sharpitFieldWell()
        .listRowSeparator(.hidden)
        if photo != nil {
            dictationRow.listRowSeparator(.hidden)
            if let failure = dictation.failure { failureLabel(failure) }
        }
    }

    /// « j'ai mangé la moitié », said instead of typed: the coach's dictation, its words landing
    /// in the field as they are heard, a cross to drop them.
    private var dictationRow: some View {
        HStack(spacing: SharpitSpacing.sm) {
            if dictation.isListening {
                Button {
                    let typed = dictation.cancel()
                    SharpitMotion.run(SharpitMotion.selection) { description = typed ?? description }
                } label: {
                    Image(systemName: "xmark")
                        .font(SharpitTypography.label.weight(.semibold))
                        .foregroundStyle(SharpitColor.slate)
                        .frame(width: SharpitSpacing.minimumTouchTarget, height: SharpitSpacing.minimumTouchTarget)
                        .contentShape(.rect)
                }
                .buttonStyle(.sharpitPressable)
                .accessibilityLabel("Annuler la dictée")
                DictationLevelDots(meter: dictation.meter)
                    .frame(maxWidth: .infinity)
                    .frame(height: DictationLevelDots.tallest)
                    .accessibilityHidden(true)
            } else {
                Spacer(minLength: 0)
            }
            Button {
                if dictation.isListening {
                    dictation.stop()
                } else {
                    Task { await dictation.start(typed: description) { description = $0 } }
                }
            } label: {
                Image(systemName: dictation.isListening ? "stop.fill" : "mic")
                    .font(.system(size: 17, weight: .regular))
                    .foregroundStyle(SharpitColor.foreground)
                    .frame(width: SharpitSpacing.minimumTouchTarget, height: SharpitSpacing.minimumTouchTarget)
                    .background(SharpitColor.tile, in: Circle())
            }
            .buttonStyle(.sharpitPressable)
            .disabled(phase == .loading)
            .accessibilityLabel(dictation.isListening ? CoachComposerAction.stopDictation.accessibilityLabel : String(localized: "Dicter une précision"))
        }
        .animation(SharpitMotion.reveal, value: dictation.isListening)
    }

    private func failureLabel(_ failure: String) -> some View {
        Label(failure, systemImage: "exclamationmark.triangle")
            .foregroundStyle(SharpitColor.signalCaution)
    }

    /// A photo the server could not read, or refused: it stays, with the server's sentence. One
    /// that may pass a second time is sent again (« Réessayer », the page's button) or, with Pro,
    /// left for words; one refused for good leaves words as the page's button with Pro and
    /// another photo below it, where words would be a paywall.
    private var photoFailureList: some View {
        List {
            Section {
                if let photo {
                    CoachPhotoThumbnail(jpeg: photo, side: Self.photoSide)
                        .listRowSeparator(.hidden)
                }
                if let failure { failureLabel(failure) }
                if !isPro {
                    // Only a successful read counts (`docs/adr/0080`): said where the count matters.
                    Text("Cette photo ne compte pas dans tes photos de la semaine.")
                        .font(SharpitTypography.meta)
                        .foregroundStyle(SharpitColor.slate)
                }
                if isPro, !photoRefused { Button("Décrire en mots", action: describeInWords) }
            }
            .sharpitListRows()
        }
        .sharpitGroupedList()
    }

    private func describeInWords() {
        SharpitMotion.run(SharpitMotion.reveal) {
            photo = nil
            failure = nil
        }
    }

    private static let photoSide: CGFloat = 96

    /// What the review is drawn over while a photo is read: its own sections, redacted.
    private static let placeholderDishes: [DescribedDish] = [
        DescribedDish(name: "Plat principal", lines: ["Aliment principal", "Accompagnement", "Sauce ou huile"]),
        DescribedDish(name: "Dessert", lines: ["Dessert du repas"]),
    ]

    private var reviewList: some View {
        let isWaiting = isReadingPhoto
        let shown = isWaiting ? Self.placeholderDishes : dishes
        let total = DescribedMealTotal(shown.flatMap(\.lines))
        return List {
            // The meal and the hour are the athlete's: set while the photo is read.
            Section {
                FoodMealPicker(meal: $selectedMeal)
                FoodEatenTimePicker(time: $eatenTime)
            }
            .sharpitListRows()
            .onChange(of: selectedMeal) { _, meal in eatenTime.follow(meal: meal, trainingDayId: trainingDayId) }

            // The meal read as one — its energy and what it is made of — before its dishes.
            Section {
                VStack(alignment: .leading, spacing: SharpitSpacing.sm) {
                    HStack(alignment: .center, spacing: SharpitSpacing.sm) {
                        VStack(alignment: .leading, spacing: SharpitSpacing.sm) {
                            Text(DescribedMealTotal.dishesCaption(shown.count))
                                .font(SharpitTypography.bodyEmphasis)
                                .foregroundStyle(SharpitColor.foreground)
                            HStack(alignment: .firstTextBaseline, spacing: 6) {
                                Text(NutritionReadout.kcal(total.kcal))
                                    .font(SharpitTypography.system(size: 44, weight: .semibold, relativeTo: .largeTitle, digits: true))
                                    .tracking(-1.2)
                                    .foregroundStyle(SharpitColor.foreground)
                                    .contentTransition(.numericText())
                                Text("kcal")
                                    .font(SharpitTypography.system(size: 17, weight: .regular, relativeTo: .body))
                                    .foregroundStyle(SharpitColor.slate)
                            }
                        }
                        .redacted(reason: isWaiting ? .placeholder : [])
                        if let photo {
                            Spacer(minLength: 0)
                            // What the figures are read from, kept beside them to compare.
                            CoachPhotoThumbnail(jpeg: photo, side: Self.photoSide)
                        }
                    }
                    if isWaiting {
                        // The split's own track: its shares are not known yet.
                        Capsule().fill(SharpitColor.tile).frame(height: 8)
                    } else {
                        NutritionMacroSplitBar(protein: total.protein, carbohydrates: total.carbs, fat: total.fat, height: 8)
                    }
                    Text(DescribedMealTotal.macrosCaption(total))
                        .font(SharpitTypography.meta)
                        .monospacedDigit()
                        .foregroundStyle(SharpitColor.slate)
                        .redacted(reason: isWaiting ? .placeholder : [])
                    if photo != nil || isWaiting {
                        Text(isWaiting ? DescribedMealTotal.photoWaitCaption : DescribedMealTotal.photoEstimateCaption)
                            .font(SharpitTypography.meta)
                            .foregroundStyle(SharpitColor.slate)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    if !isWaiting {
                        Text(DescribedMealTotal.sourcesCaption)
                            .font(SharpitTypography.meta)
                            .foregroundStyle(SharpitColor.slate)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    // The allowance as the answer left it: it arrives with the read, never before.
                    if !isWaiting, photo != nil, let line = allowance?.quota.flatMap({ MealPhotoAllowanceReadout.remainingLine($0) }) {
                        Text(line)
                            .font(SharpitTypography.meta)
                            .monospacedDigit()
                            .foregroundStyle(SharpitColor.foreground)
                            .contentTransition(.numericText())
                            .revealed(hasArrived, index: 0)
                    }
                }
                .padding(.vertical, SharpitSpacing.xs)
                .accessibilityElement(children: .combine)
            }
            .sharpitListRows()

            // A re-read that failed: the read it was refining stays, with the reason.
            if !isWaiting, let failure {
                Section { failureLabel(failure) }
                    .sharpitListRows()
            }

            // The server read the meal against today and this hour: moved to another day or far
            // from now, its sentences would no longer be true, so they leave.
            if !isWaiting, !reading.isEmpty,
               MealPhotoReadingRule.applies(trainingDayId: trainingDayId, eatenMinute: eatenTime.sent) {
                Section {
                    MealPhotoCoachReading(sentences: reading)
                        .revealed(hasArrived, index: 0)
                        .listRowSeparator(.hidden)
                }
                .sharpitListRows()
            }

            // One section a dish: its name as it will be logged, its energy, then its foods.
            if isWaiting {
                ForEach(Array(shown.enumerated()), id: \.element.id) { index, dish in
                    Section {
                        dishHeader(.constant(dish), isWaiting: true)
                            .sharpitPlaceholderPulse(index: index)
                        ForEach(dish.lines) {
                            foodLine(.constant($0), isWaiting: true)
                                .sharpitPlaceholderPulse(index: index)
                                .allowsHitTesting(false)
                        }
                    }
                    .sharpitListRows()
                    .redacted(reason: .placeholder)
                }
            } else {
                ForEach($dishes) { $dish in
                    // Each dish a beat after the one above, the stagger capped by the token.
                    let index = dishes.firstIndex { $0.id == dish.id } ?? 0
                    Section {
                        dishHeader($dish, isWaiting: false)
                            .revealed(hasArrived, index: index)
                            .swipeActions {
                                Button("Supprimer", role: .destructive) { dishes.removeAll { $0.id == dish.id } }
                            }
                        ForEach($dish.lines) { $line in
                            foodLine($line, isWaiting: false).revealed(hasArrived, index: index)
                        }
                        .onDelete { removeFoods(at: $0, from: dish.id) }
                    }
                    .sharpitListRows()
                }

                if !isPro || FoodDescribeFlow.offersRefine(hasPhoto: photo != nil, photoSpent: allowance?.isSpent() == true) {
                    Section {
                        if isPro {
                            Button(photo == nil ? String(localized: "Modifier la description") : String(localized: "Préciser")) {
                                SharpitMotion.run(SharpitMotion.reveal) {
                                    phase = .compose
                                    failure = nil
                                    // A photo's read is kept until the new one arrives: a re-read
                                    // that fails returns to it.
                                    if photo == nil { dishes = [] }
                                }
                            }
                        } else {
                            // Refining a read is Pro: one line that opens the paywall, never a wall.
                            MealPhotoProLine().revealed(hasArrived, index: dishes.count)
                        }
                    }
                    .sharpitListRows()
                }
            }
        }
        .sharpitGroupedList()
    }

    private func dishHeader(_ dish: Binding<DescribedDish>, isWaiting: Bool) -> some View {
        let lines = dish.wrappedValue.lines
        return HStack(alignment: .firstTextBaseline, spacing: SharpitSpacing.xs) {
            if isWaiting {
                // A text field is not redacted: the name stands as plain words while it is read.
                Text(dish.wrappedValue.name)
                    .font(SharpitTypography.bodyEmphasis)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                TextField("Nom du plat", text: dish.name, axis: .vertical)
                    .font(SharpitTypography.bodyEmphasis)
                    .foregroundStyle(SharpitColor.foreground)
                    .lineLimit(1...2)
                    .textInputAutocapitalization(.sentences)
                    .accessibilityLabel("Nom du plat")
                if DescribedMealTotal.hasEstimate(lines) {
                    CliniqueStatusPill(String(localized: "À vérifier"), status: .watch)
                }
            }
            Text("\(NutritionReadout.kcal(DescribedMealTotal(lines).kcal)) kcal")
                .font(SharpitTypography.meta)
                .monospacedDigit()
                .foregroundStyle(SharpitColor.slate)
        }
    }

    private func foodLine(_ line: Binding<DescribedFoodLine>, isWaiting: Bool) -> some View {
        let food = line.wrappedValue
        return VStack(alignment: .leading, spacing: SharpitSpacing.xs) {
            Button {
                SharpitMotion.run(SharpitMotion.selection) { editing = editing == food.id ? nil : food.id }
            } label: {
                HStack(alignment: .firstTextBaseline, spacing: SharpitSpacing.sm) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(food.name)
                            .font(SharpitTypography.body)
                            .foregroundStyle(SharpitColor.foreground)
                            .multilineTextAlignment(.leading)
                        if let caption = food.matchCaption {
                            Text(caption)
                                .font(SharpitTypography.meta)
                                .foregroundStyle(SharpitColor.slate)
                        }
                    }
                    Spacer(minLength: SharpitSpacing.xs)
                    Text(food.portionCaption)
                        .font(SharpitTypography.meta)
                        .monospacedDigit()
                        .foregroundStyle(SharpitColor.slate)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            if !isWaiting, editing == food.id {
                FoodNumberRow(title: String(localized: "Portion"), unit: "g", text: line.gramsText)
                Text(food.macrosCaption)
                    .font(SharpitTypography.meta)
                    .foregroundStyle(SharpitColor.slate)
                    .contentTransition(.numericText())
                ForEach(food.alternatives) { alternative in
                    Button {
                        SharpitMotion.run(SharpitMotion.selection) { line.wrappedValue.choose(alternative) }
                    } label: {
                        // Laid as a food is: its name, then where its figures come from.
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Plutôt \(alternative.name)")
                                .font(SharpitTypography.body)
                                .foregroundStyle(SharpitColor.foreground)
                                .multilineTextAlignment(.leading)
                            Text(DescribedFoodLine.alternativeCaption(alternative))
                                .font(SharpitTypography.meta)
                                .monospacedDigit()
                                .foregroundStyle(SharpitColor.slate)
                        }
                        .frame(maxWidth: .infinity, minHeight: SharpitSpacing.minimumTouchTarget, alignment: .leading)
                        .contentShape(.rect)
                    }
                    .buttonStyle(.sharpitPressable)
                }
            }
        }
        .padding(.vertical, 2)
    }

    private func generate() async {
        let photo = photo
        let text = FoodDescribeFlow.sentWords(words, isPro: isPro)
        guard text.count >= 3 || photo != nil else { return }
        // The words go as they are now: nothing heard after this point may change them, and no
        // failure page (which has no dictation row) may leave the microphone open.
        stopDictation()
        SharpitMotion.run(SharpitMotion.reveal) {
            phase = .loading
            failure = nil
            photoRefused = false
        }
        do {
            let token = try await tokenProvider()
            // Only a request that never arrived is sent again: a server failure here is a model
            // that gave up, and each try is another estimate paid for. A photo goes once: a
            // timeout may hide an estimate already paid, and only the athlete asks for another.
            let described = try await SharpitRetry.run(
                attempts: photo == nil ? 2 : 1,
                retryingOn: { ($0 as? SharpitAPIError) == .transport }
            ) {
                try await client.describeMeal(text, photo: photo, token: token)
            }
            // A server that answers the foods flat names no dish: the athlete's words name it,
            // or « Repas photographié » when the photo came alone.
            let fallbackName = text.isEmpty ? DescribedMealTotal.photoMealName : text
            let read = described.asDishes.map { DescribedDish(from: $0, fallbackName: fallbackName, isPhotoEstimate: photo != nil) }
            editing = nil
            SharpitMotion.run(SharpitMotion.reveal) {
                // Only a read that succeeded moves the count: the answer states it.
                allowance?.update(described.photoQuota)
                reading = photo == nil ? [] : described.reading?.sentences ?? []
                dishes = read
                phase = .review
            }
        } catch SharpitAPIError.proRequired {
            SharpitMotion.run(SharpitMotion.reveal) {
                proRefused = true
                phase = .compose
            }
        } catch {
            let cap = (error as? FoodDescribeRefusal)?.photoQuota
            allowance?.update(cap)
            let reason = (error as? LocalizedError)?.errorDescription ?? String(localized: "Impossible de décrire ce repas.")
            SharpitMotion.run(SharpitMotion.reveal) {
                failure = reason
                photoRefused = error is FoodDescribeRefusal
                // Below Pro a spent week is the teaser naming the next day, not an error.
                if let cap, cap.isFree { spentQuota = cap }
                phase = FoodDescribeFlow.keepsReview(hasPhoto: photo != nil, hasRead: !dishes.isEmpty) ? .review : .compose
            }
        }
    }

    /// A dish whose last food is removed goes with it.
    private func removeFoods(at offsets: IndexSet, from dishId: DescribedDish.ID) {
        guard let index = dishes.firstIndex(where: { $0.id == dishId }) else { return }
        dishes[index].lines.remove(atOffsets: offsets)
        if dishes[index].lines.isEmpty { dishes.remove(at: index) }
    }
}

/// The describe page's decisions that hold without a screen (`docs/adr/0080`).
nonisolated enum FoodDescribeFlow {
    /// Words are Pro: below it a photo goes alone, whatever the page was opened on (a Visual
    /// Intelligence seed), or the server refuses the whole request as `pro_required`.
    static func sentWords(_ words: String, isPro: Bool) -> String { isPro ? words : "" }

    enum FailedPhotoStep: Equatable { case retry, words, anotherPhoto }

    /// The page's button under a photo that failed. Words are never offered below Pro: the
    /// button would open a paywall under the name of a free action.
    static func failedPhotoStep(isPro: Bool, refused: Bool) -> FailedPhotoStep {
        guard refused else { return .retry }
        return isPro ? .words : .anotherPhoto
    }

    /// « Préciser » sends the photo again, which the server counts: not offered once the
    /// allowance is spent, or the read on screen would be traded for a refusal.
    static func offersRefine(hasPhoto: Bool, photoSpent: Bool) -> Bool { !(hasPhoto && photoSpent) }

    /// A photo's re-read that fails returns to the read it was refining.
    static func keepsReview(hasPhoto: Bool, hasRead: Bool) -> Bool { hasPhoto && hasRead }
}

/// One dish of a described meal under review: its name, editable, and its foods.
struct DescribedDish: Identifiable, Equatable {
    let id = UUID()
    var name: String
    var lines: [DescribedFoodLine]

    init(from dish: V1DescribedDish, fallbackName: String = "", isPhotoEstimate: Bool = false) {
        name = DescribedMealTotal.name(dish.name.isEmpty ? fallbackName : dish.name) ?? ""
        lines = dish.items.map { DescribedFoodLine(from: $0, isPhotoEstimate: isPhotoEstimate) }
    }

    /// A dish of named foods without figures: what the review is drawn over, redacted, while a
    /// photo is read.
    init(name: String, lines: [String]) {
        self.name = name
        self.lines = lines.map {
            DescribedFoodLine(from: V1DescribedFood(
                name: $0, grams: 100, kcal: 100, protein: 10, carbs: 10, fat: 10,
                per100g: .init(kcal: 100, protein: 10, carbs: 10, fat: 10)
            ))
        }
    }

    /// The dishes on screen once the last word on them has come: a chain's menu corrects the food it
    /// was searched for, unless the athlete has touched that food since `estimate` was shown.
    static func corrected(_ shown: [DescribedDish], estimate: [DescribedDish], by final: [DescribedDish]) -> [DescribedDish] {
        let pairs = zip(estimate, final).flatMap { zip($0.lines, $1.lines) }.filter { !$0.saysTheSame(as: $1) }
        return shown.map { dish in
            var dish = dish
            dish.lines = dish.lines.map { line in pairs.first { $0.0 == line }?.1 ?? line }
            return dish
        }
    }

    /// The dish ready to log; nil when none of its foods has a weight.
    func drafts(trainingDayId: String, meal: FoodLogMeal) -> DescribedDishDrafts? {
        let drafts = lines.compactMap { $0.draft(trainingDayId: trainingDayId, meal: meal) }
        return drafts.isEmpty ? nil : DescribedDishDrafts(name: DescribedMealTotal.name(name), drafts: drafts)
    }
}

/// A dish as it is logged: its foods, and the name they are grouped under (nil: on their own).
struct DescribedDishDrafts: Equatable {
    var name: String?
    var drafts: [FoodLogDraft]
}

/// Editable review row: name + grams; macros from per-100 g. Logs a product when matched.
struct DescribedFoodLine: Identifiable, Equatable {
    let id: UUID
    var name: String
    var gramsText: String
    var per100g: V1DescribedFoodPer100g
    var product: V1FoodProduct?
    var match: String?
    /// Where the figures come from; nil from a server older than `docs/adr/0080`.
    var source: DescribedFoodSource?
    /// Pro, on a photo: the read is unsure of this food (`medium` or `low`).
    private(set) var isUnsure = false
    /// Pro, on a photo read unsure: the other foods it could be, offered under the portion.
    private(set) var alternatives: [Alternative] = []
    /// The weight read off a photo, as it was first shown: a guess until the athlete sets it.
    private(set) var photoGramsText: String?

    /// Another food this one could be. Choosing it swaps the per-100 g values and keeps the grams.
    struct Alternative: Identifiable, Equatable {
        let id = UUID()
        var name: String
        var per100g: V1DescribedFoodPer100g
        var source: DescribedFoodSource?
        var product: V1FoodProduct?
        var match: String?
    }

    /// `isPhotoEstimate`: the weight was read off a picture — rounded to 5 g, a finer figure
    /// would claim a precision a photo does not have.
    init(from food: V1DescribedFood, isPhotoEstimate: Bool = false) {
        id = UUID()
        name = food.name
        gramsText = String(Int(isPhotoEstimate ? Self.photoGrams(food.grams) : food.grams.rounded()))
        photoGramsText = isPhotoEstimate ? gramsText : nil
        per100g = food.per100g
        product = food.product
        match = food.match
        source = food.source.flatMap(DescribedFoodSource.init(rawValue:))
        isUnsure = food.confidence == "low" || food.confidence == "medium"
        if isUnsure {
            alternatives = (food.alternatives ?? []).prefix(2).map {
                Alternative(name: $0.name, per100g: $0.per100g, source: $0.source.flatMap(DescribedFoodSource.init(rawValue:)))
            }
        }
    }

    /// The athlete says it was this other food: its values replace the read's, the grams stay,
    /// and the food read first takes its place among the choices, so the tap can be undone.
    /// A choice is the athlete's check: the food no longer reads « à vérifier ».
    mutating func choose(_ alternative: Alternative) {
        guard let index = alternatives.firstIndex(where: { $0.id == alternative.id }) else { return }
        alternatives[index] = Alternative(name: name, per100g: per100g, source: source, product: product, match: match)
        name = alternative.name
        per100g = alternative.per100g
        source = alternative.source
        product = alternative.product
        match = alternative.match
        isUnsure = false
    }

    /// The dish's « À vérifier »: an unsure read, an estimate, or — from an older server — a
    /// food no table knows.
    var needsCheck: Bool {
        if isUnsure { return true }
        if let source { return source == .estimate }
        return product == nil
    }

    func saysTheSame(as other: DescribedFoodLine) -> Bool {
        name == other.name && gramsText == other.gramsText && per100g == other.per100g && source == other.source && match == other.match
    }

    var gramsValue: Double? {
        FoodLogForm.grams(gramsText)
    }

    /// A weight guessed from a photo, to the nearest 5 g and never under 5 g.
    static func photoGrams(_ grams: Double) -> Double {
        guard grams.isFinite else { return 5 }
        return max(5, (grams / 5).rounded() * 5)
    }

    /// Still the photo's guess: the athlete has not set the weight.
    var isPhotoEstimate: Bool { photoGramsText == gramsText }

    /// The food's second line: where its figures come from, and that it is to check when the
    /// read is unsure.
    var matchCaption: String? {
        guard let caption = sourceCaption else { return nil }
        return isUnsure ? String(localized: "\(caption) · à vérifier") : caption
    }

    /// The `match` wording first — it names the catalogue and a chain's country — then `source`
    /// where `match` says nothing (an estimate, an alternative chosen).
    private var sourceCaption: String? {
        switch match {
        case "eaten": return String(localized: "Déjà mangé")
        case "own": return String(localized: "Tes aliments")
        case "generic": return String(localized: "Table Ciqual")
        case "product": return String(localized: "Open Food Facts")
        case "menu":
            let country = product?.country.flatMap { Locale.current.localizedString(forRegionCode: $0) }
            return country.map { String(localized: "Donnée de l’enseigne · \($0)") }
                ?? String(localized: "Donnée de l’enseigne")
        default:
            if let source { return source.label }
            return product == nil ? String(localized: "Estimation (sans note)") : nil
        }
    }

    /// « Table Ciqual · 130 kcal/100 g », what a choice would bring.
    static func alternativeCaption(_ alternative: Alternative) -> String {
        let energy = String(localized: "\(NutritionReadout.kcal(alternative.per100g.kcal)) kcal/100 g")
        return alternative.source.map { "\($0.label) · \(energy)" } ?? energy
    }

    /// « 200 g · 620 kcal », the food on one line.
    var portionCaption: String {
        guard let grams = gramsValue else { return String(localized: "Indique un poids") }
        let weight = isPhotoEstimate ? "≈ \(FoodPortion.gramsLabel(grams))" : FoodPortion.gramsLabel(grams)
        return "\(weight) · \(NutritionReadout.kcal(per100g.kcal * grams / 100)) kcal"
    }

    var macrosCaption: String {
        guard let grams = gramsValue else { return String(localized: "Indique un poids") }
        let factor = grams / 100
        let kcal = Int((per100g.kcal * factor).rounded())
        let p = Int((per100g.protein * factor).rounded())
        let c = Int((per100g.carbs * factor).rounded())
        let f = Int((per100g.fat * factor).rounded())
        return String(localized: "\(kcal) kcal · P \(p) g · G \(c) g · L \(f) g")
    }

    func draft(trainingDayId: String, meal: FoodLogMeal) -> FoodLogDraft? {
        guard let grams = gramsValue, grams > 0 else { return nil }
        if let product {
            return FoodLogDraft(
                trainingDayId: trainingDayId,
                meal: meal,
                grams: grams,
                source: .product(product)
            )
        }
        let factor = grams / 100
        return FoodLogDraft(
            trainingDayId: trainingDayId,
            meal: meal,
            grams: grams,
            source: .quick(FoodQuickAdd(
                name: name,
                kcal: (per100g.kcal * factor).rounded(),
                protein: ((per100g.protein * factor) * 10).rounded() / 10,
                carbs: ((per100g.carbs * factor) * 10).rounded() / 10,
                fat: ((per100g.fat * factor) * 10).rounded() / 10
            ))
        )
    }
}

/// A described meal as one: its foods' energy and macros at the grams set, a food without a
/// weight counting for nothing.
struct DescribedMealTotal: Equatable {
    var kcal = 0.0
    var protein = 0.0
    var carbs = 0.0
    var fat = 0.0

    init(_ lines: [DescribedFoodLine]) {
        for line in lines {
            guard let grams = line.gramsValue else { continue }
            let factor = grams / 100
            kcal += line.per100g.kcal * factor
            protein += line.per100g.protein * factor
            carbs += line.per100g.carbs * factor
            fat += line.per100g.fat * factor
        }
    }

    /// A food no table knows: its figures are the model's guess.
    static func hasEstimate(_ lines: [DescribedFoodLine]) -> Bool {
        lines.contains(where: \.needsCheck)
    }

    /// The name a meal is logged under: trimmed, capitalised, 80 characters at most (the
    /// server's limit); nil when nothing is left, and the foods then stand on their own.
    static func name(_ text: String) -> String? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let first = trimmed.first else { return nil }
        return String((first.uppercased() + trimmed.dropFirst()).prefix(80))
    }

    /// The name of a meal photographed without a word, when the server names no dish.
    static var photoMealName: String { String(localized: "Repas photographié") }
    static var photoWaitCaption: String { String(localized: "Lecture de ta photo…") }
    static var photoEstimateCaption: String { String(localized: "Estimé d'après la photo — corrige les quantités si besoin") }
    /// Reliability as a fact of the screen, never a claim against another app.
    static var sourcesCaption: String { String(localized: "Chaque chiffre a sa source. Rien n'est enregistré sans toi.") }

    static func dishesCaption(_ count: Int) -> String {
        count == 1 ? String(localized: "1 plat") : String(localized: "\(count) plats")
    }

    static func foodsCaption(_ count: Int) -> String {
        count == 1 ? String(localized: "1 aliment") : String(localized: "\(count) aliments")
    }

    static func macrosCaption(_ total: DescribedMealTotal) -> String {
        String(localized: "Glucides \(NutritionReadout.grams(total.carbs)) · Protéines \(NutritionReadout.grams(total.protein)) · Lipides \(NutritionReadout.grams(total.fat))")
    }
}
