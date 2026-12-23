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
    let back: String
    let open: SteelOpener

    private enum Leaf: Identifiable { case effects, signals

        var id: Self { self }
    }

    private enum Amount: Hashable { case water, coffee, driving }

    @State private var leaf: Leaf?
    @State private var amount: Amount?
    @State private var value = 0
    @State private var isPickingDay = false
    @State private var isTimingCoffee = false
    @Namespace private var doors

    private var isToday: Bool { store.trainingDayId == TrainingDayId.today() }

    var body: some View {
        SteelLeaf(small: TrainingDayId.displayName(store.trainingDayId), back: back, openCoach: { open(.coach) }) {
            switch store.phase {
            case .failed(let message) where !store.hasReadPrefs:
                SteelWordFlow {
                    SteelSentence(String(localized: "Je n’arrive pas à le lire,"), size: 26)
                    GlassWord(String(localized: "réessayer ?")) { Task { await store.load() } }
                }
                .padding(.top, 8)
                Text(message).font(SteelType.note).opacity(0.8).padding(.top, 6)
            case .loading where !store.hasReadPrefs:
                SteelSentence(String(localized: "Je lis ta journée"), size: 26).padding(.top, 8)
            default:
                story.steelHead(days).padding(.top, 8).steelPopover(isPresented: $isPickingDay) { calendar }
                signals(String(localized: "La nuit dernière"), store.priorNightTrackables, custom: []).padding(.top, 28)
                signals(isToday ? String(localized: "Aujourd’hui") : String(localized: "Ce jour-là"), store.dayTrackables, custom: store.visibleCustomItems).padding(.top, 22)
                counted.padding(.top, 22)
                if let failure = store.saveFailure { Text(failure).font(SteelType.note).opacity(0.86).padding(.top, 14) }
                HStack(spacing: 10) {
                    if effects != nil { SteelSoftButton(String(localized: "Ce que ça change")) { leaf = .effects }.matchedTransitionSource(id: Leaf.effects, in: doors) }
                    SteelSoftButton(String(localized: "Choisir")) { leaf = .signals }.matchedTransitionSource(id: Leaf.signals, in: doors)
                }
                .padding(.top, 22)
            }
        }
        .fullScreenCover(item: $leaf) { leaf in
            Group {
                switch leaf {
                case .effects: if let effects { SteelEffectsPage(store: effects, back: String(localized: "Journal")) }
                case .signals: SteelSignalsPage(store: store, back: String(localized: "Journal"))
                }
            }
            .navigationTransition(.zoom(sourceID: leaf, in: doors))
        }
        .task { await store.load() }
        // What was turned a second ago must not wait for a page that is gone.
        .onDisappear { Task { await store.flushPendingSave() } }
    }

    // MARK: - The story

    @ViewBuilder
    private var story: some View {
        let isDriving = store.prefs.isEnabled("metric_driving"), hasWater = store.prefs.isEnabled("metric_hydration"), hasCoffee = store.prefs.isEnabled("metric_caffeine"), hasMood = store.prefs.isEnabled("metric_mood")
        if !isDriving, !hasWater, !hasCoffee, !hasMood {
            SteelSentence(store.hasNothingToShow ? String(localized: "Choisis ce que tu veux suivre.") : String(localized: "Ta journée"), size: 26)
        } else {
            SteelWordFlow {
                if hasWater || hasCoffee { SteelSentence(String(localized: "Tu as bu"), size: 26) }
                if hasWater {
                    GlassWord((store.entry.hydrationMl ?? 0) == 0 ? String(localized: "combien d’eau ?") : String(localized: "\(SteelJournalWords.litres(store.entry.hydrationMl ?? 0)) d’eau") + (hasCoffee ? "" : ".")) { ask(.water, at: (store.entry.hydrationMl ?? 0) / 50) }
                        .steelPopover(isPresented: shown(.water), width: 330) { panel(HydrationInputSheet.amount, name: String(localized: "Ce que tu as bu"), in: 0...120, unit: .fiftyMillilitres) { store.setHydration($0 * 50) } step: { $0 / 50 } }
                    if hasCoffee { SteelSentence(String(localized: "et"), size: 26) }
                }
                if hasCoffee {
                    GlassWord(SteelJournalWords.caffeine(store.entry.caffeineMg ?? 0) + ".") { ask(.coffee, at: (store.entry.caffeineMg ?? 0) / 10) }
                        .steelPopover(isPresented: shown(.coffee), width: 330) {
                            VStack(spacing: 0) {
                                panel(CaffeineInputSheet.amount, name: String(localized: "Ta caféine en milligrammes"), in: 0...100, unit: .tens) { store.setCaffeine($0 * 10) } step: { $0 / 10 }
                                lastCoffee
                            }
                        }
                }
                if isDriving {
                    SteelSentence(String(localized: "Tu as conduit"), size: 26)
                    GlassWord((store.entry.drivingMinutes.map { $0 == 0 ? String(localized: "pas du tout") : SteelWords.duration($0) } ?? String(localized: "combien ?")) + (store.entry.drivingMinutes == nil ? "" : ".")) { ask(.driving, at: (store.entry.drivingMinutes ?? 0) / 15) }
                        .steelRule(String(localized: "Ton temps au volant"), value: $value, in: 0...64, unit: .quarterHours, isPresented: shown(.driving))
                }
                if hasMood {
                    SteelSentence(String(localized: "Humeur :"), size: 26)
                    GlassMenu(store.moodLabel.map { $0.lowercasedFirst + "." } ?? String(localized: "comment ?"), choices: WellnessScore.allCases.reversed().map { score in
                        let label = WellnessDimension.mood.label(for: score)
                        return SteelChoice(title: label, isChosen: store.moodLabel == label) { store.applyMoodLabel(label) }
                    })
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

    // MARK: - Days

    private var days: [SteelChoice] {
        let yesterday = Calendar.current.date(byAdding: .day, value: -1, to: .now) ?? .now
        return [
            isToday ? SteelChoice(title: String(localized: "Voir hier")) { Task { await store.selectDate(yesterday) } } : SteelChoice(title: String(localized: "Revenir à aujourd’hui")) { Task { await store.selectDate(.now) } },
            SteelChoice(title: String(localized: "Un autre jour")) { isPickingDay = true },
            SteelChoice(title: String(localized: "Choisir ce que je suis")) { leaf = .signals },
        ]
    }

    private var calendar: some View {
        DatePicker("Jour", selection: Binding(get: { store.selectedDate }, set: { day in
            isPickingDay = false
            Task { await store.selectDate(day) }
        }), in: ...Date.now, displayedComponents: .date)
            .datePickerStyle(.graphical).labelsHidden().padding(12)
    }

    // MARK: - What repeats

    /// Not answered is not « no »: only a line turned, or the word under them, says it.
    @ViewBuilder
    private func signals(_ title: String, _ trackables: [JournalTrackable], custom: [JournalCustomItem]) -> some View {
        let lines = trackables.map { ($0.id, $0.label) } + custom.map { ($0.id, $0.label) }
        let silent = lines.filter { store.entry.state(of: $0.0) == .unset }
        if !lines.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                SteelHead(title: title).padding(.bottom, 2)
                ForEach(lines, id: \.0) { id, label in
                    let state = store.entry.state(of: id)
                    SteelSwitchLine(id: id, name: label, note: state == .no ? String(localized: "non") : nil, isOn: state == .yes) { store.set(factorId: id, to: $0 ? .yes : .no) }
                }
                if !silent.isEmpty {
                    GlassWord(silent.count == lines.count ? String(localized: "Rien de tout ça") : String(localized: "Le reste, non"), size: 17) {
                        withAnimation(.smooth) { for line in silent { store.set(factorId: line.0, to: .no) } }
                    }
                    .padding(.top, 8)
                }
            }
        }
    }

    @ViewBuilder
    private var counted: some View {
        if !store.checklist.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                SteelHead(title: String(localized: "Compté pour toi")).padding(.bottom, 2)
                ForEach(store.checklist) { line in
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
    /// A portion added moves the rule, which opens again where it stands.
    @State private var rule = 0

    var body: some View {
        VStack(spacing: 6) {
            SteelRule(name: name, value: $value, scale: scale).id(rule)
            ForEach(portions, id: \.name) { portion in
                Button {
                    value = scale.clamped(value + portion.step)
                    rule += 1
                } label: {
                    HStack {
                        Text(portion.name)
                        Spacer()
                        Text(portion.amount).opacity(0.78)
                    }
                    .font(SteelType.label).frame(minHeight: 40).contentShape(.rect)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 20)
        }
        .padding(.bottom, 14)
        .onChange(of: value) { _, value in keep(value) }
    }
}
