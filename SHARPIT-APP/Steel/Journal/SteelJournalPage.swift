import SwiftUI

nonisolated enum SteelJournalWords {
    /// « 1,5 l », « 75 cl ».
    static func litres(_ millilitres: Int) -> String {
        millilitres < 1_000 ? "\(millilitres / 10) cl" : (Double(millilitres) / 1_000).formatted(.number.precision(.fractionLength(0...2)).locale(AppLanguage.locale)) + " l"
    }

}

/// The day as a page of a notebook, the stickers it is told with, and what the watch counted (mock-up chosen by the athlete,
/// 2027-01-01, `docs/adr/0127`).
struct SteelJournalPage: View {
    let store: JournalStore
    let effects: JournalAnalysesStore?
    var marker: DataDaysMarker?
    let open: SteelOpener

    private enum Leaf: Hashable, Identifiable { case effects, signals

        var id: Self { self }
    }

    private enum Amount: Hashable { case water, coffee, driving }

    @State private var leaf: Leaf?
    @State private var amount: Amount?
    @State private var value = 0
    /// When the last panel was closed.
    @State private var closed: Date?
    /// What one touch said no to, for a second to take back.
    @State private var refused: (day: String, ids: [String])?

    var body: some View {
        SteelDayLeaf(
            day: store.trainingDayId, marker: marker, width: .wide, refresh: { await store.load() }, sky: .azure,
            select: { day in if let date = TrainingDayId.date(day) { Task { await store.selectDate(date) } } }
        ) { page($0) }
        .steelPush(item: $leaf) { leaf in
            switch leaf {
            case .effects: if let effects { SteelEffectsPage(store: effects) }
            case .signals: SteelSignalsPage(store: store)
            }
        }
        .task { await store.load() }
        // What was turned a second ago must not wait for a page that is gone.
        .onDisappear { Task { await store.flushPendingSave() } }
    }

    /// The day shown, or one beside it while a finger turns the page: its answers as last read.
    @ViewBuilder
    private func page(_ dayId: String) -> some View {
        let isShown = dayId == store.trainingDayId
        let day = isShown ? store.openDay : TrainingDayId.date(dayId).flatMap(store.knownDay(on:)) ?? JournalDayRead(entry: V1DayJournalEntry(trainingDayId: dayId))
        switch store.phase {
        case .failed(let message) where !store.hasReadPrefs:
            SteelWordFlow {
                SteelSentence(String(localized: "Je n’arrive pas à le lire,"), size: 26)
                GlassWord(String(localized: "réessayer ?")) { Task { await store.load() } }
            }
            .padding(.top, SharpitSpacing.xs)
            Text(message).font(SteelType.note).foregroundStyle(SharpitColor.slate).padding(.top, SharpitSpacing.xs)
        case .loading where !store.hasReadPrefs:
            SteelSentence(String(localized: "Je lis ta journée"), size: 26).padding(.top, SharpitSpacing.xs)
        default:
            SteelSides(lift: SharpitSpacing.xs) {
                notebook(day, isShown: isShown).steelHead(choices).padding(.top, SharpitSpacing.lg)
                amounts(day, isShown: isShown).padding(.top, SharpitSpacing.xl)
                if let failure = store.saveFailure { Text(failure).font(SteelType.note).foregroundStyle(SharpitColor.slate).frame(maxWidth: .infinity).padding(.top, SharpitSpacing.md) }
            } trailing: {
                sheets(day)
                counted(day)
            }
        }
    }

    // MARK: - The page

    private var families: [SteelStickerFamily] { SteelStickerFamily.all(night: store.priorNightTrackables, day: store.dayTrackables, own: store.visibleCustomItems) }

    private func notebook(_ day: JournalDayRead, isShown: Bool) -> some View {
        let all = families.flatMap(\.stickers)
        let morning = store.prefs.isEnabled("metric_mood") ? SteelMorningAnswers(checkin: day.checkin, moodLabel: day.moodLabel).map(SteelSticker.init) : nil
        let stuck = [morning].compactMap(\.self) + all.filter { day.entry.state(of: $0.id) == .yes }
        return VStack(spacing: 0) {
            SteelNotebook(day: day.entry.trainingDayId, stickers: stuck, invites: !all.isEmpty, fixed: [SteelSticker.morning], takeAway: isShown ? { store.set(factorId: $0, to: .unset) } : nil)
            if all.isEmpty {
                SteelSentence(String(localized: "Choisis ce que tu veux suivre."), size: 26).padding(.top, SharpitSpacing.xl)
            }
        }
        .frame(maxWidth: .infinity)
        // One held passes over what follows.
        .zIndex(1)
    }

    // MARK: - The amounts

    @ViewBuilder
    private func amounts(_ day: JournalDayRead, isShown: Bool) -> some View {
        let entry = day.entry, water = entry.hydrationMl ?? 0, coffee = entry.caffeineMg ?? 0
        HStack(alignment: .top, spacing: 0) {
            if store.prefs.isEnabled("metric_hydration") {
                // Two litres fill it.
                SteelAmountRound(name: String(localized: "Eau"), emoji: "💧", value: water > 0 ? SteelJournalWords.litres(water) : nil, level: Double(water) / 2_000 * 0.9, drink: [SteelInk.sky.color.mix(with: .white, by: 0.3), SteelInk.sky.color]) { ask(.water, at: water / 50) }
                    .steelPopover(isPresented: shown(.water, isShown), width: 330) { panel(.hydration, name: String(localized: "Ce que tu as bu"), to: 6_000, mark: 50, unit: .fiftyMillilitres, words: SteelJournalWords.litres, keep: store.setHydration) }
                    .frame(maxWidth: .infinity)
            }
            if store.prefs.isEnabled("metric_caffeine") {
                SteelAmountRound(name: String(localized: "Café"), emoji: "☕️", value: coffee > 0 ? "\(coffee) mg" : nil, level: Double(coffee) / 400 * 0.9, drink: [Color(red: 0.56, green: 0.37, blue: 0.22), Color(red: 0.33, green: 0.19, blue: 0.09)]) { ask(.coffee, at: coffee / 10) }
                    .steelPopover(isPresented: shown(.coffee, isShown), width: 330) {
                        VStack(spacing: 0) {
                            panel(.caffeine, name: String(localized: "Ta caféine en milligrammes"), to: 1_000, mark: 10, unit: .tens, words: { "\($0) mg" }, keep: store.setCaffeine)
                            lastCoffee
                        }
                    }
                    .frame(maxWidth: .infinity)
            }
            if store.prefs.isEnabled("metric_driving") {
                SteelAmountRound(name: String(localized: "Volant"), emoji: "🚗", value: entry.drivingMinutes.map { $0 == 0 ? String(localized: "aucun") : SteelWords.duration($0) }) { ask(.driving, at: (entry.drivingMinutes ?? 0) / 15) }
                    .steelPopover(isPresented: shown(.driving, isShown), width: 330) { panel(.driving, name: String(localized: "Ton temps au volant"), to: 960, mark: 15, unit: .quarterHours, words: { $0 == 0 ? "0 h" : SteelWords.duration($0) }, keep: store.setDriving) }
                    .frame(maxWidth: .infinity)
            }
            if store.prefs.isEnabled("metric_mood") {
                // The morning holds it, with what else was said then: told here alone, the coach never heard it.
                SteelAmountRound(name: String(localized: "Humeur"), emoji: "🙂", face: SteelMorningAnswers(checkin: day.checkin, moodLabel: day.moodLabel), value: day.moodLabel) { open(.morning(entry.trainingDayId)) }
                    .frame(maxWidth: .infinity)
            }
        }
        .frame(maxWidth: 400).frame(maxWidth: .infinity)
    }

    /// Asked for while another panel was still closing, one never opened (the athlete's recording, 2027-01-01): it waits for it.
    private func ask(_ asked: Amount, at place: Int) {
        Task {
            if let closed, case let wait = 0.5 - Date.now.timeIntervalSince(closed), wait > 0 { try? await Task.sleep(for: .seconds(wait)) }
            (value, amount) = (place, asked)
        }
    }
    /// A page beside the one shown must not open the same panel.
    private func shown(_ asked: Amount, _ isShown: Bool) -> Binding<Bool> { Binding(get: { isShown && amount == asked }, set: {
        guard !$0, amount == asked else { return }
        (amount, closed) = (nil, .now)
    }) }

    private func panel(_ usual: JournalAmount, name: String, to most: Int, mark: Int, unit: SteelRuleScale.Unit, words: @escaping (Int) -> String, keep: @escaping (Int) -> Void) -> some View {
        SteelAmountPanel(name: name, value: $value, scale: SteelRuleScale(range: 0...(most / mark), unit: unit), usual: usual, mark: mark, words: words, keep: keep)
    }

    /// A coffee at ten and one at four do not weigh the same on the night.
    private var lastCoffee: some View {
        let hasCoffee = (store.entry.caffeineMg ?? 0) > 0
        return HStack {
            Text("Le dernier").font(SteelType.label)
            Spacer()
            DatePicker("Dernier café", selection: Binding(get: {
                Calendar.current.date(byAdding: .minute, value: store.entry.caffeineMinute ?? 720, to: Calendar.current.startOfDay(for: .now)) ?? .now
            }, set: { store.setCaffeineMinute(FoodEatenTime.minuteOfDay($0)) }), displayedComponents: .hourAndMinute).labelsHidden()
        }
        .padding(.horizontal, 20).padding(.bottom, 16)
        // Its room is always kept: the panel must not grow under the finger.
        .opacity(hasCoffee ? 1 : 0.3).disabled(!hasCoffee)
    }

    private var choices: [SteelChoice] {
        (effects == nil ? [] : [SteelChoice(title: String(localized: "Ce que ça change"), symbol: "chart.xyaxis.line") { leaf = .effects }])
            + [SteelChoice(title: String(localized: "Choisir mes autocollants"), symbol: "checklist") { leaf = .signals }]
    }

    // MARK: - The sheets

    @ViewBuilder
    private func sheets(_ day: JournalDayRead) -> some View {
        let families = families, entry = day.entry, all = families.flatMap(\.stickers)
        ForEach(families) { family in
            SteelStickerSheet(family: family, together: together(family, entry), state: { entry.state(of: $0) }) { id, state in
                refused = nil
                store.set(factorId: id, to: state)
            }
        }
        let left = all.filter { entry.state(of: $0.id) == .unset }, isRefused = refused?.day == entry.trainingDayId
        if isRefused || (!left.isEmpty && left.count < all.count) {
            // Every other one was answered by hand, a dozen « no » a day (the athlete's own journal).
            SteelSoftButton(isRefused ? String(localized: "Annuler") : String(localized: "Le reste, c’est non")) {
                withAnimation(SharpitMotion.gated(.smooth(duration: 0.3))) {
                    if let refused, isRefused {
                        for id in refused.ids { store.set(factorId: id, to: .unset) }
                        self.refused = nil
                    } else {
                        for sticker in left { store.set(factorId: sticker.id, to: .no) }
                        refused = (entry.trainingDayId, left.map(\.id))
                    }
                }
            }
            .frame(maxWidth: .infinity).padding(.top, SharpitSpacing.xl)
        }
    }

    /// What is taken on the same days, while none of it is answered.
    private func together(_ family: SteelStickerFamily, _ entry: V1DayJournalEntry) -> [SteelSticker] {
        guard family.kind == .supplements, let ids = SteelStickerFamily.together(family.stickers.map(\.id), in: store.keptAnswers), ids.allSatisfy({ entry.state(of: $0) == .unset }) else { return [] }
        return family.stickers.filter { ids.contains($0.id) }
    }

    @ViewBuilder
    private func counted(_ day: JournalDayRead) -> some View {
        // What the watch said nothing of has nothing to show.
        let lines = day.checklist.filter(SteelSeal.holds)
        if !lines.isEmpty {
            SteelPart(title: String(localized: "Compté pour toi")) {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 62), spacing: SharpitSpacing.xs, alignment: .top)], spacing: SharpitSpacing.md) { ForEach(lines) { SteelSeal(line: $0) } }.padding(.top, SharpitSpacing.sm)
            }
        }
    }
}

/// An amount: slid on the rule, or added a glass at a time. Short, so that it always fits whole beside its round.
private struct SteelAmountPanel: View {
    let name: String
    @Binding var value: Int
    let scale: SteelRuleScale
    let usual: JournalAmount
    /// What a mark of the rule is worth, in the amount's own unit.
    let mark: Int
    let words: (Int) -> String
    let keep: (Int) -> Void
    /// The portion just added, for its picture to answer.
    @State private var added: String?
    @State private var adds = 0

    /// The same picture each time: it grows with what it adds.
    private var isSame: Bool { Set(usual.portions.map(\.symbol)).count == 1 }

    var body: some View {
        VStack(spacing: 6) {
            Text(words(value * mark)).font(SteelType.font(34, weight: .semibold, relativeTo: .largeTitle)).tracking(-0.8).monospacedDigit()
                .contentTransition(.numericText(value: Double(value))).padding(.top, SharpitSpacing.md).accessibilityHidden(true)
            SteelRule(name: name, value: $value, scale: scale)
            HStack(alignment: .top, spacing: 0) {
                ForEach(Array(usual.portions.enumerated()), id: \.element.id) { index, portion in
                    Button {
                        added = portion.id
                        adds += 1
                        withAnimation(SharpitMotion.gated(.spring(duration: 0.6, bounce: 0.18))) { value = scale.clamped(value + portion.delta / mark) }
                    } label: {
                        VStack(spacing: 4) {
                            if !portion.symbol.isEmpty {
                                Text(portion.symbol).font(.system(size: isSame ? 14 + 4 * CGFloat(index) : 26)).lineLimit(1).minimumScaleFactor(0.5).frame(maxWidth: 46).frame(height: 34, alignment: .bottom).keyframeAnimator(initialValue: 1.0, trigger: added == portion.id ? adds : 0) { $0.scaleEffect($1) } keyframes: { _ in
                                    SpringKeyframe(1.3, duration: 0.12)
                                    SpringKeyframe(1, duration: 0.3)
                                }
                            }
                            Text(usual.portionLabel(portion)).font(SteelType.fixed(portion.symbol.isEmpty ? 16 : 12, weight: portion.symbol.isEmpty ? .medium : .regular)).foregroundStyle(portion.symbol.isEmpty ? Color.primary : SharpitColor.slate).lineLimit(1).fixedSize()
                        }
                        .frame(maxWidth: .infinity, minHeight: SharpitSpacing.minimumTouchTarget).contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(portion.label).accessibilityValue(usual.portionLabel(portion))
                }
            }
            .padding(.horizontal, 10)
        }
        .padding(.bottom, 14)
        .onChange(of: value) { _, value in keep(value * mark) }
    }
}
