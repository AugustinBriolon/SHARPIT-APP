import SwiftUI

nonisolated enum SteelJournalWords {
    /// « 1,5 l », « 75 cl ».
    static func litres(_ millilitres: Int) -> String {
        millilitres < 1_000 ? "\(millilitres / 10) cl" : (Double(millilitres) / 1_000).formatted(.number.precision(.fractionLength(0...2)).locale(AppLanguage.locale)) + " l"
    }

    /// Coffee is counted in milligrams, and said so: an espresso is not a filter.
    static func caffeine(_ milligrams: Int) -> String { milligrams == 0 ? String(localized: "aucun café") : String(localized: "\(milligrams) mg de caféine") }

    /// How a day's figure counts against the best of its kind, for the length of a bar: « −52′ », « +8 ».
    static func size(_ delta: String) -> Double {
        Double(delta.replacingOccurrences(of: ",", with: ".").filter { $0.isNumber || $0 == "." }) ?? 0
    }
}

/// The day told in a sentence, then what repeats, one switch a line.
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
    @State private var isTimingCoffee = false

    var body: some View {
        SteelDayLeaf(
            day: store.trainingDayId, marker: marker, refresh: { await store.load() },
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
            story(day).steelHead(choices).padding(.top, SharpitSpacing.xs)
            signals(String(localized: "La nuit dernière"), store.priorNightTrackables, custom: [], day: day).padding(.top, SharpitSpacing.xl)
            signals(dayId == TrainingDayId.today() ? String(localized: "Aujourd’hui") : String(localized: "Ce jour-là"), store.dayTrackables, custom: store.visibleCustomItems, day: day).padding(.top, SharpitSpacing.lg)
            counted(day).padding(.top, SharpitSpacing.lg)
            if let failure = store.saveFailure { Text(failure).font(SteelType.note).foregroundStyle(SharpitColor.slate).padding(.top, SharpitSpacing.md) }
            HStack(spacing: 10) {
                if effects != nil { SteelSoftButton(String(localized: "Ce que ça change")) { leaf = .effects } }
                SteelSoftButton(String(localized: "Choisir")) { leaf = .signals }
            }
            .padding(.top, SharpitSpacing.lg)
        }
    }

    // MARK: - The story

    @ViewBuilder
    private func story(_ day: JournalDayRead) -> some View {
        let isDriving = store.prefs.isEnabled("metric_driving"), hasWater = store.prefs.isEnabled("metric_hydration"), hasCoffee = store.prefs.isEnabled("metric_caffeine"), hasMood = store.prefs.isEnabled("metric_mood")
        if !isDriving, !hasWater, !hasCoffee, !hasMood {
            SteelSentence(store.hasNothingToShow ? String(localized: "Choisis ce que tu veux suivre.") : String(localized: "Ta journée"), size: 26)
        } else {
            // One thing told a line.
            VStack(alignment: .leading, spacing: 8) {
                if hasWater {
                    SteelWordFlow {
                        SteelSentence(String(localized: "Tu as bu"), size: 26)
                        GlassWord((day.entry.hydrationMl ?? 0) == 0 ? String(localized: "combien d’eau ?") : String(localized: "\(SteelJournalWords.litres(day.entry.hydrationMl ?? 0)) d’eau") + (hasCoffee ? "" : "."), sign: SteelSignals.sign("metric_hydration")) { ask(.water, at: (day.entry.hydrationMl ?? 0) / 50) }
                            .steelPopover(isPresented: shown(.water), width: 330) { panel(.hydration, name: String(localized: "Ce que tu as bu"), in: 0...120, unit: .fiftyMillilitres) { store.setHydration($0 * 50) } step: { $0 / 50 } }
                    }
                }
                if hasCoffee {
                    SteelWordFlow {
                        SteelSentence(hasWater ? String(localized: "et") : String(localized: "Tu as bu"), size: 26)
                        GlassWord(SteelJournalWords.caffeine(day.entry.caffeineMg ?? 0) + ".", sign: SteelSignals.sign("metric_caffeine")) { ask(.coffee, at: (day.entry.caffeineMg ?? 0) / 10) }
                            .steelPopover(isPresented: shown(.coffee), width: 330) {
                                VStack(spacing: 0) {
                                    panel(.caffeine, name: String(localized: "Ta caféine en milligrammes"), in: 0...100, unit: .tens) { store.setCaffeine($0 * 10) } step: { $0 / 10 }
                                    lastCoffee
                                }
                            }
                    }
                }
                if isDriving {
                    SteelWordFlow {
                        SteelSentence(String(localized: "Tu as conduit"), size: 26)
                        GlassWord((day.entry.drivingMinutes.map { $0 == 0 ? String(localized: "pas du tout") : SteelWords.duration($0) } ?? String(localized: "combien ?")) + (day.entry.drivingMinutes == nil ? "" : "."), sign: SteelSignals.sign("metric_driving")) { ask(.driving, at: (day.entry.drivingMinutes ?? 0) / 15) }
                            .steelRule(String(localized: "Ton temps au volant"), value: $value, in: 0...64, unit: .quarterHours, isPresented: shown(.driving))
                    }
                }
                if hasMood {
                    SteelWordFlow {
                        SteelSentence(String(localized: "Humeur :"), size: 26)
                        // The morning holds it, with what else was said then: told here alone, the coach never heard it.
                        GlassWord(day.moodLabel.map { $0.lowercasedFirst + "." } ?? String(localized: "comment ?")) { open(.morning(day.entry.trainingDayId)) }
                    }
                }
            }
            .onChange(of: amount) { before, _ in if before == .driving { store.setDriving(value * 15) } }
        }
    }

    private func ask(_ asked: Amount, at place: Int) { (value, amount) = (place, asked) }
    private func shown(_ asked: Amount) -> Binding<Bool> { Binding(get: { amount == asked }, set: { if !$0, amount == asked { amount = nil } }) }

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
            + [SteelChoice(title: String(localized: "Choisir ce que je suis"), symbol: "checklist") { leaf = .signals }]
    }

    // MARK: - What repeats

    /// Not answered is not « no »: only a line turned says it.
    @ViewBuilder
    private func signals(_ title: String, _ trackables: [JournalTrackable], custom: [JournalCustomItem], day: JournalDayRead) -> some View {
        let lines = trackables.map { ($0.id, $0.label) } + custom.map { ($0.id, $0.label) }
        if !lines.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                SteelHead(title: title).padding(.bottom, 2)
                ForEach(lines, id: \.0) { id, label in
                    let state = day.entry.state(of: id)
                    SteelSwitchLine(id: id, name: label, note: state == .no ? String(localized: "non") : nil, isInked: true, isOn: state == .yes) { store.set(factorId: id, to: $0 ? .yes : .no) }
                        // Touched by mistake, a line would count in what the habits change.
                        .contextMenu { if state != .unset { Button("Retirer ma réponse", systemImage: "arrow.uturn.backward") { store.set(factorId: id, to: .unset) } } }
                        .accessibilityAction(named: "Retirer ma réponse") { store.set(factorId: id, to: .unset) }
                }
            }
        }
    }

    @ViewBuilder
    private func counted(_ day: JournalDayRead) -> some View {
        if !day.checklist.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                SteelHead(title: String(localized: "Compté pour toi")).padding(.bottom, 2)
                ForEach(day.checklist) { line in
                    let sign = SteelSignals.mark(line.id)
                    SteelItem(line.label, line.detail ?? "", mark: SteelEngraving(mark: sign.mark, ink: sign.ink, isLit: line.status == .done, size: 30))
                        .accessibilityValue(line.status == .done ? String(localized: "atteint") : line.status == .missed ? String(localized: "pas atteint") : String(localized: "pas de donnée"))
                }
            }
        }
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
