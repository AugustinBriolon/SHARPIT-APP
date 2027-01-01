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
                links.padding(.top, SharpitSpacing.xl)
            }
        }
    }

    // MARK: - The page

    private var families: [SteelStickerFamily] { SteelStickerFamily.all(night: store.priorNightTrackables, day: store.dayTrackables, own: store.visibleCustomItems) }

    private func notebook(_ day: JournalDayRead, isShown: Bool) -> some View {
        let all = families.flatMap(\.stickers), stuck = all.filter { day.entry.state(of: $0.id) == .yes }
        return VStack(spacing: 0) {
            SteelNotebook(day: day.entry.trainingDayId, stickers: stuck, takeAway: isShown ? { store.set(factorId: $0, to: .unset) } : nil)
            if all.isEmpty {
                SteelSentence(String(localized: "Choisis ce que tu veux suivre."), size: 26).padding(.top, SharpitSpacing.xl)
            } else if !day.entry.hasAnyAnswer {
                SteelSentence(String(localized: "Ta page est vide."), size: 26).padding(.top, SharpitSpacing.xl)
                Text("Touche un autocollant, il vient s’y coller.").font(SteelType.font(16)).foregroundStyle(SharpitColor.slate).multilineTextAlignment(.center).padding(.top, SharpitSpacing.xxs)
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
                    .steelPopover(isPresented: shown(.water, isShown), width: 330) { panel(.hydration, name: String(localized: "Ce que tu as bu"), in: 0...120, unit: .fiftyMillilitres) { store.setHydration($0 * 50) } step: { $0 / 50 } }
                    .frame(maxWidth: .infinity)
            }
            if store.prefs.isEnabled("metric_caffeine") {
                SteelAmountRound(name: String(localized: "Café"), emoji: "☕️", value: coffee > 0 ? "\(coffee) mg" : nil, level: Double(coffee) / 400 * 0.9, drink: [Color(red: 0.56, green: 0.37, blue: 0.22), Color(red: 0.33, green: 0.19, blue: 0.09)]) { ask(.coffee, at: coffee / 10) }
                    .steelPopover(isPresented: shown(.coffee, isShown), width: 330) {
                        VStack(spacing: 0) {
                            panel(.caffeine, name: String(localized: "Ta caféine en milligrammes"), in: 0...100, unit: .tens) { store.setCaffeine($0 * 10) } step: { $0 / 10 }
                            lastCoffee
                        }
                    }
                    .frame(maxWidth: .infinity)
            }
            if store.prefs.isEnabled("metric_driving") {
                SteelAmountRound(name: String(localized: "Volant"), emoji: "🚗", value: entry.drivingMinutes.map { $0 == 0 ? String(localized: "aucun") : SteelWords.duration($0) }) { ask(.driving, at: (entry.drivingMinutes ?? 0) / 15) }
                    .steelRule(String(localized: "Ton temps au volant"), value: $value, in: 0...64, unit: .quarterHours, isPresented: shown(.driving, isShown))
                    .frame(maxWidth: .infinity)
            }
            if store.prefs.isEnabled("metric_mood") {
                // The morning holds it, with what else was said then: told here alone, the coach never heard it.
                SteelAmountRound(name: String(localized: "Humeur"), emoji: Self.face(day.moodLabel), value: day.moodLabel) { open(.morning(entry.trainingDayId)) }
                    .frame(maxWidth: .infinity)
            }
        }
        .frame(maxWidth: 400).frame(maxWidth: .infinity)
        .onChange(of: amount) { before, _ in if isShown, before == .driving { store.setDriving(value * 15) } }
    }

    private static func face(_ mood: String?) -> String {
        WellnessScore.allCases.first { WellnessDimension.mood.label(for: $0) == mood }.map(WellnessDimension.mood.emoji) ?? "🙂"
    }

    private func ask(_ asked: Amount, at place: Int) { (value, amount) = (place, asked) }
    /// A page beside the one shown must not open the same panel.
    private func shown(_ asked: Amount, _ isShown: Bool) -> Binding<Bool> { Binding(get: { isShown && amount == asked }, set: { if !$0, amount == asked { amount = nil } }) }

    /// The rule, and the usual glasses or cups to add in one touch.
    private func panel(
        _ usual: JournalAmount, name: String, in range: ClosedRange<Int>, unit: SteelRuleScale.Unit, keep: @escaping (Int) -> Void, step: @escaping (Int) -> Int
    ) -> some View {
        SteelAmountPanel(name: name, value: $value, scale: SteelRuleScale(range: range, unit: unit), portions: usual.portions.map { ($0.label, usual.portionLabel($0), step($0.delta)) }, keep: keep)
    }

    /// A coffee at ten and one at four do not weigh the same on the night.
    @ViewBuilder
    private var lastCoffee: some View {
        if (store.entry.caffeineMg ?? 0) > 0 {
            HStack {
                Text("Le dernier").font(SteelType.label)
                Spacer()
                DatePicker("Dernier café", selection: Binding(get: {
                    Calendar.current.date(byAdding: .minute, value: store.entry.caffeineMinute ?? 720, to: Calendar.current.startOfDay(for: .now)) ?? .now
                }, set: { store.setCaffeineMinute(FoodEatenTime.minuteOfDay($0)) }), displayedComponents: .hourAndMinute).labelsHidden()
            }
            .padding(.horizontal, 20).padding(.bottom, 16)
        }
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
        let lines = day.checklist.filter { $0.status != .unavailable }
        if !lines.isEmpty {
            SteelPart(title: String(localized: "Compté pour toi")) {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 62), spacing: SharpitSpacing.xs, alignment: .top)], spacing: SharpitSpacing.md) { ForEach(lines) { SteelSeal(line: $0) } }.padding(.top, SharpitSpacing.sm)
            }
        }
    }

    private var links: some View {
        VStack(spacing: 0) {
            if effects != nil {
                Button { leaf = .effects } label: { SteelItem(String(localized: "Ce que ça change"), note: String(localized: "sur ton sommeil et ta récupération"), opens: true) }
            }
            Button { leaf = .signals } label: { SteelItem(String(localized: "Choisir mes autocollants"), opens: true) }
        }
        .buttonStyle(.sharpitPressable)
    }
}

/// An amount: slid on the rule, or added a glass at a time.
private struct SteelAmountPanel: View {
    let name: String
    @Binding var value: Int
    let scale: SteelRuleScale
    let portions: [(name: String, amount: String, step: Int)]
    let keep: (Int) -> Void
    /// The portion just added, for its sign to answer.
    @State private var added: String?
    @State private var adds = 0

    var body: some View {
        VStack(spacing: 6) {
            Text(verbatim: scale.words(value)).font(SteelType.font(34, weight: .semibold, relativeTo: .largeTitle)).tracking(-0.8).monospacedDigit()
                .contentTransition(.numericText(value: Double(value))).padding(.top, SharpitSpacing.md).accessibilityHidden(true)
            SteelRule(name: name, value: $value, scale: scale)
            ForEach(portions, id: \.name) { portion in
                Button {
                    added = portion.name
                    adds += 1
                    withAnimation(SharpitMotion.gated(.spring(duration: 0.6, bounce: 0.18))) { value = scale.clamped(value + portion.step) }
                } label: {
                    HStack {
                        Text(portion.name)
                        Spacer()
                        Text(portion.amount).foregroundStyle(SharpitColor.slate)
                        Image(systemName: "plus.circle.fill").font(.system(size: 22)).foregroundStyle(SteelInk.sky.color)
                            .symbolEffect(.bounce, value: added == portion.name ? adds : 0)
                    }
                    .font(SteelType.label).frame(minHeight: SharpitSpacing.minimumTouchTarget).contentShape(.rect)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 20)
        }
        .padding(.bottom, 14)
        .onChange(of: value) { _, value in keep(value) }
    }
}
