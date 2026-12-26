import SwiftUI

/// When the athlete can train: the week as it stands, a line a day, each opening its day.
struct SteelFreePage: View {
    let store: SteelMeStore

    @State private var opened: SteelWeekday?

    private var week: V1TrainingAvailability { store.athlete.trainingAvailability ?? V1TrainingAvailability() }

    var body: some View {
        SteelLeaf(small: String(localized: "Tes disponibilités")) {
            SteelSentence(sentence, size: 26).contentTransition(.numericText()).padding(.top, 8)
            VStack(spacing: 0) { ForEach(V1TrainingAvailability.weekdaysMondayFirst, id: \.self, content: line) }.padding(.top, 18)
            rules.padding(.top, 30)
            speed.padding(.top, 30)
        }
        .disabled(!store.isRead)
        .steelSheet(item: $opened) { SteelFreeDay(store: store, day: $0.id) }
        .onDisappear { store.settle() }
        .task { if !store.isRead { await store.profile.load() } }
    }

    private var sentence: String {
        switch week.openWeekdays.count {
        case 7: String(localized: "Tu peux t’entraîner tous les jours.")
        case 1: String(localized: "Tu peux t’entraîner un jour par semaine.")
        case let count: String(localized: "Tu peux t’entraîner \(count) jours par semaine.")
        }
    }

    // MARK: - A day

    private func line(_ day: Int) -> some View {
        let isOpen = week.openWeekdays.contains(day), plan = week.dayPlan(day) ?? V1DayPlan()
        return Button { opened = SteelWeekday(id: day) } label: {
            VStack(spacing: 10) {
                HStack(spacing: 8) {
                    Text(OnboardingWeekday.label(day)).font(SteelType.font(17, weight: .medium)).foregroundStyle(isOpen ? SharpitColor.foreground : SharpitColor.slate)
                    if isOpen {
                        ForEach((plan.sports ?? []).compactMap(AllowedDiscipline.init(rawValue:))) { sport in
                            Image(systemName: sport.symbol).font(.system(size: 13, weight: .semibold)).foregroundStyle(sport.steelInk.color)
                        }
                        if let length = plan.length { Text(SteelFreeWords.length(length)).font(SteelType.note).foregroundStyle(SharpitColor.slate) }
                    }
                    Spacer(minLength: 8)
                    Text(SteelFreeWords.hours(plan, isOpen: isOpen)).font(SteelType.font(15, relativeTo: .subheadline)).foregroundStyle(SharpitColor.slate).multilineTextAlignment(.trailing)
                    Image(systemName: "chevron.right").font(.system(size: 11, weight: .semibold)).foregroundStyle(SharpitColor.slate).accessibilityHidden(true)
                }
                SteelSlotStrip(windows: isOpen ? week.windows(on: day) : [], isExact: plan.slots?.isEmpty == false)
            }
            .padding(.vertical, 13)
            .overlay(alignment: .bottom) { CliniqueDivider() }
            .contentShape(.rect)
        }
        .buttonStyle(.sharpitPressable)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Changer ce jour")
    }

    // MARK: - Every day

    private var rules: some View {
        VStack(alignment: .leading, spacing: 0) {
            SteelHead(title: String(localized: "Tous les jours"))
            SteelItem(name: String(localized: "Pas de séance avant")) { SteelClockWord(name: String(localized: "Pas de séance avant"), hour: clock(\.earliestStart), resting: 7) }
            SteelItem(name: String(localized: "Pas de séance après")) { SteelClockWord(name: String(localized: "Pas de séance après"), hour: clock(\.latestEnd), resting: 20) }
            SteelItem(name: String(localized: "Entre deux séances"), note: AvailabilityReadout.gapDetail(week.minHoursBetweenSessions)) {
                GlassMenu(gap(week.minHoursBetweenSessions ?? 0), size: 17, choices: AvailabilityReadout.gapChoices.map { hours in
                    SteelChoice(title: gap(hours).capitalizedStart, isChosen: hours == week.minHoursBetweenSessions ?? 0) { change { $0.minHoursBetweenSessions = hours > 0 ? hours : nil } }
                })
            }
        }
    }

    // MARK: - Speed

    private var speed: some View {
        VStack(alignment: .leading, spacing: 0) {
            SteelHead(title: String(localized: "Vitesse"))
            SteelItem(name: String(localized: "Sprints dans ton plan"), note: SteelFreeWords.sprintNote(week.sprints)) {
                GlassMenu(SteelFreeWords.sprints(week.sprints), size: 17, choices: [nil, V1SprintChoice.strides, .hills].map { choice in
                    SteelChoice(title: SteelFreeWords.sprints(choice).capitalizedStart, isChosen: choice == week.sprints) { change { $0.sprints = choice } }
                })
            }
        }
    }

    private func gap(_ hours: Int) -> String { hours == 0 ? String(localized: "rien à attendre") : String(localized: "\(hours) h au moins") }

    private func change(_ edit: (inout V1TrainingAvailability) -> Void) {
        var next = week
        edit(&next)
        withAnimation(.snappy) { store.slide { $0.setTrainingAvailability(next) } }
    }

    private func clock(_ key: WritableKeyPath<V1TrainingAvailability, String?>) -> Binding<Double?> {
        Binding(get: { SteelSessionReading.clock(week[keyPath: key]) }, set: { hour in change { $0[keyPath: key] = hour.map(SteelWindow.wire) } })
    }
}

/// One day of the week: open or not, its slots pulled with a finger, what is done in it.
private struct SteelFreeDay: View {
    let store: SteelMeStore
    let day: Int

    private var week: V1TrainingAvailability { store.athlete.trainingAvailability ?? V1TrainingAvailability() }
    private var plan: V1DayPlan { week.dayPlan(day) ?? V1DayPlan() }
    private var isOpen: Bool { week.openWeekdays.contains(day) }
    private var slots: [SteelWindow] { plan.windows }

    var body: some View {
        SteelLeaf(small: OnboardingWeekday.label(day)) {
            Toggle(isOn: Binding(get: { isOpen }, set: { isOn in change { $0.open(day, isOn) } })) {
                Text("Je peux m’entraîner").font(SteelType.row).tracking(-0.4)
            }
            .toggleStyle(.steel)
            .frame(minHeight: 56)
            // The last day open stays: a week with none reads as a week never described.
            .disabled(week.openWeekdays == [day])
            if isOpen {
                times.padding(.top, 24)
                question(String(localized: "Quelles séances ?")) {
                    SharpitSegmentedChoice(options: Kind.allCases, label: \.label, selection: Binding(get: { Kind(plan.length) }, set: { kind in edit { $0.length = kind?.length } }))
                }
                question(String(localized: "Plutôt quel sport ?")) {
                    TripSportGrid(sports: Binding(
                        get: { Set((plan.sports ?? []).compactMap(AllowedDiscipline.init(rawValue:))) },
                        set: { picked in edit { $0.sports = AllowedDiscipline.allCases.filter(picked.contains).map(\.rawValue) } }
                    ))
                }
                SteelMenu(choices: [
                    SteelChoice(title: String(localized: "Du lundi au vendredi"), symbol: "briefcase") { copy(to: Array(1...5)) },
                    SteelChoice(title: String(localized: "Tous les jours"), symbol: "calendar") { copy(to: V1TrainingAvailability.weekdaysMondayFirst) },
                ]) { SteelSoftLabel(title: String(localized: "Copier ce jour"), symbol: "square.on.square").steelGlass() }
                .padding(.top, 34)
            }
        }
        .onDisappear { store.settle() }
    }

    private func question(_ title: String, @ViewBuilder answer: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            SteelHead(title: title)
            answer()
        }
        .padding(.top, 32)
    }

    // MARK: - Its hours

    /// The slots are read once for the whole drawing: read again by each line, a slot just taken away was
    /// still asked for by its own line, which is redrawn before the list drops it (crash of 2026-12-26).
    private var times: some View {
        let slots = slots
        return VStack(alignment: .leading, spacing: 0) {
            SteelHead(title: String(localized: "À quelle heure ?"))
            if slots.isEmpty {
                Text("Quand tu veux.").font(SteelType.font(17)).foregroundStyle(SharpitColor.slate).padding(.top, 10)
            } else {
                SteelSlotEditor(slots: slots, keep: keep).padding(.top, 18)
                ForEach(slots.indices, id: \.self) { index in
                    SteelItem(name: SteelFreeWords.window(slots[index]), note: slots[index].partOfDay) {
                        Button { keep(slots.enumerated().filter { $0.offset != index }.map(\.element)) } label: {
                            Image(systemName: "xmark").font(.system(size: 13, weight: .semibold)).foregroundStyle(SharpitColor.slate).frame(width: 44, height: 44).contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Retirer ce créneau")
                    }
                }
                .padding(.top, 4)
            }
            // Four at most, as the server keeps them.
            if slots.count < 4, let room = SteelWindow.room(in: slots) {
                SteelSoftButton(slots.isEmpty ? String(localized: "Choisir l’heure") : String(localized: "Ajouter un créneau"), symbol: slots.isEmpty ? "clock" : "plus") {
                    keep((slots + [room]).sorted { $0.start < $1.start })
                }
                .padding(.top, 16)
            }
        }
    }

    private func keep(_ slots: [SteelWindow]) { edit { $0.slots = slots.isEmpty ? nil : slots.map(\.slot) } }

    // MARK: - Changing

    private func change(_ edit: (inout V1TrainingAvailability) -> Void) {
        var next = week
        edit(&next)
        withAnimation(.snappy) { store.slide { $0.setTrainingAvailability(next) } }
    }

    private func edit(_ write: (inout V1DayPlan) -> Void) {
        var next = plan
        write(&next)
        change { $0.setDayPlan(next, for: day) }
    }

    private func copy(to days: [Int]) {
        let plan = plan
        change { week in
            for other in days {
                week.open(other, true)
                week.setDayPlan(plan, for: other)
            }
        }
    }

    private enum Kind: CaseIterable, Hashable {
        case any, short, long

        init(_ length: V1DayPlan.Length?) {
            self = switch length {
            case nil: .any
            case .short: .short
            case .long: .long
            }
        }

        var length: V1DayPlan.Length? {
            switch self {
            case .any: nil
            case .short: .short
            case .long: .long
            }
        }

        var label: String {
            switch self {
            case .any: String(localized: "Toutes")
            case .short: String(localized: "Courtes")
            case .long: String(localized: "Longues")
            }
        }
    }
}

/// A day of the week by the server's number, 0 for Sunday.
private struct SteelWeekday: Identifiable, Hashable {
    let id: Int
}

/// The words of a day held open.
enum SteelFreeWords {
    static func window(_ window: SteelWindow) -> String { String(localized: "\(SteelWords.clock(window.start)) à \(SteelWords.clock(window.end))") }

    static func hours(_ plan: V1DayPlan, isOpen: Bool) -> String {
        guard isOpen else { return String(localized: "repos") }
        let windows = plan.windows
        return windows.isEmpty ? String(localized: "quand tu veux") : windows.map(window).joined(separator: "\n")
    }

    static func sprints(_ choice: V1SprintChoice?) -> String {
        switch choice {
        case nil: String(localized: "aucun")
        case .strides: String(localized: "lignes droites")
        case .hills: String(localized: "en côte")
        }
    }

    static func sprintNote(_ choice: V1SprintChoice?) -> String {
        switch choice {
        case nil: String(localized: "Quelques secondes très vite, pour garder tes jambes vives.")
        case .strides: String(localized: "À la fin d’un footing, vite et relâché.")
        case .hills: String(localized: "D’abord trois footings avec lignes droites. Jamais avec une douleur aux jambes, ni près d’une course.")
        }
    }

    static func length(_ length: V1DayPlan.Length) -> String {
        switch length {
        case .short: String(localized: "courte")
        case .long: String(localized: "longue")
        }
    }
}

extension AllowedDiscipline {
    var steelInk: SteelInk { SteelSports.ink(rawValue.lowercased()) }
}

nonisolated extension V1TrainingAvailability {
    /// The days open to training. A week whose days were never named is open every day: that is how the
    /// server reads it, whatever hours its days hold.
    var openWeekdays: [Int] { availableWeekdays.isEmpty ? Self.weekdaysMondayFirst : availableWeekdays }

    /// The last open day stays: none left would read as all of them.
    mutating func open(_ day: Int, _ isOpen: Bool) {
        let next = isOpen ? openWeekdays + [day] : openWeekdays.filter { $0 != day }
        guard !next.isEmpty else { return }
        availableWeekdays = Self.ordered(next)
    }

    /// What a day holds open: its slots, else all the hours the athlete trains in.
    func windows(on day: Int) -> [SteelWindow] {
        if let slots = dayPlan(day)?.windows, !slots.isEmpty { return slots }
        let start = earliestStart.flatMap(SteelWindow.hours) ?? SteelWindow.day.lowerBound, end = latestEnd.flatMap(SteelWindow.hours) ?? SteelWindow.day.upperBound
        return end > start ? [SteelWindow(start: start, end: end)] : []
    }
}

nonisolated extension V1DayPlan {
    /// Its slots, the first of the day first.
    var windows: [SteelWindow] { (slots ?? []).compactMap(SteelWindow.init).sorted { $0.start < $1.start } }
}

/// A day from 6 to 22 h on one line, what is open filled; paler where no hour was chosen.
struct SteelSlotStrip: View {
    let windows: [SteelWindow]
    let isExact: Bool

    var body: some View {
        GeometryReader { proxy in
            Capsule().fill(SharpitColor.tile)
            ForEach(windows.indices, id: \.self) { index in
                let from = SteelWindow.share(windows[index].start), to = SteelWindow.share(windows[index].end)
                Capsule().fill(SteelInk.azure.color.opacity(isExact ? 1 : 0.28)).frame(width: max(8, proxy.size.width * (to - from))).offset(x: proxy.size.width * from)
            }
        }
        .frame(height: 8)
        .accessibilityHidden(true)
    }
}

/// The same line, large: a slot is moved by its middle and stretched by its ends.
struct SteelSlotEditor: View {
    let slots: [SteelWindow]
    let keep: ([SteelWindow]) -> Void

    /// The slot held, and where its start stood when it was taken.
    @State private var held: (index: Int, from: Double)?
    @State private var width: CGFloat = 0

    private static let height: CGFloat = 60
    private static let grip: CGFloat = 26

    var body: some View {
        VStack(spacing: 8) {
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 18, style: .continuous).fill(SharpitColor.tile)
                ForEach([9, 12, 15, 18], id: \.self) { hour in
                    Rectangle().fill(SharpitColor.divider).frame(width: 1, height: Self.height - 24).offset(x: x(Double(hour)))
                }
                ForEach(slots.indices, id: \.self, content: block)
            }
            .frame(height: Self.height)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
            .coordinateSpace(.named("day"))
            ZStack(alignment: .topLeading) {
                ForEach([6, 9, 12, 15, 18, 22], id: \.self) { hour in
                    Text(verbatim: "\(hour)").font(SteelType.fixed(12)).foregroundStyle(SharpitColor.slate).fixedSize().frame(width: 24).offset(x: min(width - 20, max(-4, x(Double(hour)) - 12)))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityHidden(true)
        }
    }

    private func x(_ hour: Double) -> CGFloat { width * SteelWindow.share(hour) }

    private func block(_ index: Int) -> some View {
        let slot = slots[index], from = x(slot.start), wide = max(20, x(slot.end) - from)
        return RoundedRectangle(cornerRadius: 14, style: .continuous).fill(SteelInk.azure.color)
            .frame(width: wide, height: Self.height - 10)
            .contentShape(.rect)
            .gesture(DragGesture(minimumDistance: 4, coordinateSpace: .named("day")).onChanged { touch in
                if held?.index != index { held = (index, slot.start) }
                pull(.whole, index, to: (held?.from ?? slot.start) + touch.translation.width / max(1, width) * (SteelWindow.day.upperBound - SteelWindow.day.lowerBound))
            }.onEnded { _ in held = nil })
            .overlay(alignment: .leading) { end(.start, index, name: String(localized: "Début"), hour: slot.start).offset(x: -Self.grip / 2 + 5) }
            .overlay(alignment: .trailing) { end(.end, index, name: String(localized: "Fin"), hour: slot.end).offset(x: Self.grip / 2 - 5) }
            .offset(x: from)
    }

    private func end(_ edge: SteelWindow.Edge, _ index: Int, name: String, hour: Double) -> some View {
        Capsule().fill(.white).frame(width: 4, height: 22)
            .frame(width: Self.grip, height: Self.height)
            .contentShape(.rect)
            .gesture(DragGesture(minimumDistance: 0, coordinateSpace: .named("day")).onChanged { pull(edge, index, to: SteelWindow.hour(at: $0.location.x / max(1, width))) })
            .accessibilityElement()
            .accessibilityLabel(name)
            .accessibilityValue(SteelWords.clock(hour))
            .accessibilityAdjustableAction { pull(edge, index, to: hour + ($0 == .increment ? 0.5 : -0.5)) }
    }

    private func pull(_ edge: SteelWindow.Edge, _ index: Int, to hour: Double) {
        let next = SteelWindow.pulling(edge, of: index, in: slots, to: hour)
        guard next != slots else { return }
        SharpitHaptics.play(.notch(major: false))
        keep(next)
    }
}

/// An hour in a sentence, set on the rule, or no hour at all.
struct SteelClockWord: View {
    let name: String
    @Binding var hour: Double?
    let resting: Double
    @State private var isOpen = false

    var body: some View {
        GlassWord(hour.map(SteelWords.clock) ?? String(localized: "aucune heure"), size: 17) {
            if hour == nil { hour = resting }
            isOpen = true
        }
        .steelPopover(isPresented: $isOpen, width: 330) {
            VStack(spacing: 0) {
                SteelRule(name: name, value: Binding(get: { Int(((hour ?? resting) * 2).rounded()) }, set: { hour = Double($0) / 2 }), scale: SteelRuleScale(range: 8...47, step: 24, unit: .clock(30)))
                Button("Aucune heure") {
                    isOpen = false
                    withAnimation(.snappy) { hour = nil }
                }
                .font(SteelType.label).padding(.bottom, 16)
            }
        }
    }
}

/// A slot of a day, in hours, on a line that goes from 6 to 22.
nonisolated struct SteelWindow: Equatable, Sendable {
    var start: Double
    var end: Double

    static let day = 6.0...22.0

    init(start: Double, end: Double) { (self.start, self.end) = (start, end) }

    init?(_ slot: V1TimeWindow) {
        guard let start = Self.hours(slot.start), let end = Self.hours(slot.end), end > start else { return nil }
        self.init(start: start, end: end)
    }

    var slot: V1TimeWindow { V1TimeWindow(start: Self.wire(start), end: Self.wire(end)) }

    static func hours(_ text: String) -> Double? {
        let parts = text.split(separator: ":").compactMap { Double($0) }
        return parts.count == 2 ? parts[0] + parts[1] / 60 : nil
    }

    /// « 07:30 ».
    static func wire(_ hour: Double) -> String {
        let minutes = Int((hour * 60).rounded())
        return String(format: "%02d:%02d", minutes / 60, minutes % 60)
    }

    static func share(_ hour: Double) -> Double { min(1, max(0, (hour - day.lowerBound) / (day.upperBound - day.lowerBound))) }

    /// Half hours, as a finger can hold them.
    static func hour(at share: Double) -> Double { ((day.lowerBound + share * (day.upperBound - day.lowerBound)) * 2).rounded() / 2 }

    /// The two ends never cross, nor come closer than half an hour.
    func starting(at hour: Double) -> SteelWindow { SteelWindow(start: min(hour, end - 0.5), end: end) }
    func ending(at hour: Double) -> SteelWindow { SteelWindow(start: start, end: max(hour, start + 0.5)) }

    /// What a finger holds of a slot.
    enum Edge: Sendable { case start, end, whole }

    /// The slots once one is pulled to an hour, by half hours: it stops at the ones beside it and at the
    /// ends of the day.
    static func pulling(_ edge: Edge, of index: Int, in slots: [SteelWindow], to wanted: Double) -> [SteelWindow] {
        var slots = slots
        let slot = slots[index], hour = (wanted * 2).rounded() / 2
        let floor = index > 0 ? slots[index - 1].end : day.lowerBound, roof = index + 1 < slots.count ? slots[index + 1].start : day.upperBound
        switch edge {
        case .start: slots[index] = slot.starting(at: max(floor, hour))
        case .end: slots[index] = slot.ending(at: min(roof, hour))
        case .whole:
            let length = slot.end - slot.start, start = max(floor, min(roof - length, hour))
            slots[index] = SteelWindow(start: start, end: start + length)
        }
        return slots
    }

    /// Where a new slot goes: after work, at noon, early, else the first hour free.
    static func room(in slots: [SteelWindow]) -> SteelWindow? {
        let usual = [(18.0, 20.0), (12, 14), (7, 9)] + stride(from: day.lowerBound, to: day.upperBound, by: 1).map { ($0, $0 + 1) }
        return usual.map(SteelWindow.init).first { new in slots.allSatisfy { new.end <= $0.start || new.start >= $0.end } }
    }

    var partOfDay: String {
        if start >= 17 { return String(localized: "le soir") }
        if start >= 11, end <= 15 { return String(localized: "à midi") }
        return end <= 13 ? String(localized: "le matin") : String(localized: "dans la journée")
    }
}
