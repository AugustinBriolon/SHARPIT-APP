import SwiftUI

/// When the athlete can train: the week as it stands, a line a day, each opening its day.
struct SteelFreePage: View {
    let store: SteelMeStore

    @State private var opened: SteelWeekday?

    private var week: V1TrainingAvailability { store.athlete.trainingAvailability ?? V1TrainingAvailability() }

    var body: some View {
        SteelLeaf(small: String(localized: "Tes disponibilités")) {
            SteelSentence(sentence, size: 26).contentTransition(.numericText()).padding(.top, SharpitSpacing.xs)
            VStack(spacing: 0) {
                // The hours once for all the lines: each then only has to show where it is free.
                SteelHourScale(hours: [6, 12, 18, 22])
                ForEach(V1TrainingAvailability.weekdaysMondayFirst, id: \.self, content: line)
            }
            .padding(.top, SharpitSpacing.lg)
            rules.padding(.top, SharpitSpacing.xl)
            speed.padding(.top, SharpitSpacing.xl)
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
                    Text(OnboardingWeekday.label(day)).font(SteelType.font(16, weight: .medium)).foregroundStyle(isOpen ? SharpitColor.foreground : SharpitColor.slate)
                    if isOpen {
                        ForEach((plan.sports ?? []).compactMap(AllowedDiscipline.init(rawValue:))) { sport in
                            Image(systemName: sport.symbol).font(.system(size: 13, weight: .semibold)).foregroundStyle(sport.steelInk.color)
                        }
                        if let length = plan.length { Text(SteelFreeWords.length(length)).font(SteelType.note).foregroundStyle(SharpitColor.slate) }
                    }
                    Spacer(minLength: 8)
                    Text(SteelFreeWords.hours(plan, isOpen: isOpen)).font(SteelType.font(16, relativeTo: .subheadline)).foregroundStyle(SharpitColor.slate).multilineTextAlignment(.trailing)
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
                GlassMenu(gap(week.minHoursBetweenSessions ?? 0), size: 16, choices: AvailabilityReadout.gapChoices.map { hours in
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
                GlassMenu(SteelFreeWords.sprints(week.sprints), size: 16, choices: [nil, V1SprintChoice.strides, .hills].map { choice in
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
struct SteelFreeDay: View {
    let store: SteelMeStore
    let day: Int
    /// Where the day has just been copied: that day is not on screen, so it is said.
    @State private var copied: String?

    private var week: V1TrainingAvailability { store.athlete.trainingAvailability ?? V1TrainingAvailability() }
    private var plan: V1DayPlan { week.dayPlan(day) ?? V1DayPlan() }
    private var isOpen: Bool { week.openWeekdays.contains(day) }
    private var slots: [SteelWindow] { plan.windows }

    var body: some View {
        SteelLeaf(small: OnboardingWeekday.label(day)) {
            SteelSentence(SteelFreeWords.sentence(OnboardingWeekday.label(day), slots: slots, isOpen: isOpen), size: 26).contentTransition(.numericText()).padding(.top, SharpitSpacing.xs)
            Toggle(isOn: Binding(get: { isOpen }, set: { isOn in change { $0.open(day, isOn) } })) {
                Text("Je peux m’entraîner").font(SteelType.font(16, weight: .medium))
            }
            .toggleStyle(.steel)
            .frame(minHeight: 56)
            .overlay(alignment: .bottom) { CliniqueDivider() }
            // The last day open stays: a week with none reads as a week never described.
            .disabled(week.openWeekdays == [day])
            .padding(.top, SharpitSpacing.md)
            if isOpen {
                SteelPart(title: String(localized: "Tes heures")) { times }
                SteelPart(title: String(localized: "Tes séances ce jour-là")) { sessions }
            }
        }
        .onDisappear { store.settle() }
    }

    // MARK: - Its hours

    private var times: some View {
        // A row that leaves is drawn once more: it reads the slots it was made with, not the ones left
        // (taking a slot away crashed the app, 2026-12-26).
        let slots = slots
        return VStack(alignment: .leading, spacing: 0) {
            SteelSlotEditor(slots: slots, keep: keep).padding(.top, SharpitSpacing.md)
            VStack(spacing: 0) {
                ForEach(slots.indices, id: \.self) { index in
                    SteelItem(name: SteelFreeWords.window(slots[index])) {
                        Button { keep(slots.enumerated().filter { $0.offset != index }.map(\.element)) } label: {
                            Image(systemName: "xmark").font(.system(size: 13, weight: .semibold)).foregroundStyle(SharpitColor.slate).frame(width: 44, height: 44).contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Retirer ce créneau")
                    }
                }
            }
            .padding(.top, SharpitSpacing.xxs)
            // Four at most, as the server keeps them.
            if slots.count < SteelWindow.most, let room = SteelWindow.room(in: slots) {
                SteelSoftButton(slots.isEmpty ? String(localized: "Choisir l’heure") : String(localized: "Ajouter un créneau"), symbol: slots.isEmpty ? "clock" : "plus") {
                    keep((slots + [room]).sorted { $0.start < $1.start })
                }
                .padding(.top, SharpitSpacing.md)
            }
        }
    }

    // MARK: - What is done in it

    @ViewBuilder
    private var sessions: some View {
        SteelItem(name: String(localized: "Durée")) {
            GlassMenu(Kind(plan.length).label.lowercasedFirst, size: 16, choices: Kind.allCases.map { kind in
                SteelChoice(title: kind.label, isChosen: kind == Kind(plan.length)) { edit { $0.length = kind.length } }
            })
        }
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .firstTextBaseline) {
                Text("Sport").font(SteelType.font(16, weight: .medium))
                Spacer(minLength: 8)
                if sports.isEmpty { Text("peu importe").font(SteelType.note).foregroundStyle(SharpitColor.slate) }
            }
            SteelSportGrid(chosen: Set(sports.map(Self.ball)), sports: AllowedDiscipline.allCases.map(Self.ball), columns: 5, diameter: 56) { touched in
                let picked = Set(sports).symmetricDifference(AllowedDiscipline.allCases.filter { Self.ball($0) == touched })
                edit { $0.sports = AllowedDiscipline.allCases.filter(picked.contains).map(\.rawValue) }
            }
        }
        .padding(.vertical, 18)
        .overlay(alignment: .bottom) { CliniqueDivider() }
        SteelMenu(choices: copies) {
            SteelSoftLabel(title: copied.map { String(localized: "Copié : \($0)") } ?? String(localized: "Copier ce jour"), symbol: copied == nil ? "square.on.square" : "checkmark").steelGlass()
        }
        .contentTransition(.opacity)
        .padding(.top, SharpitSpacing.lg)
        .task(id: copied) {
            guard copied != nil, (try? await Task.sleep(for: .seconds(2.5))) != nil else { return }
            withAnimation(.snappy) { copied = nil }
        }
    }

    /// Each other day with what it holds now, which the copy replaces, then the usual groups.
    private var copies: [SteelChoice] {
        V1TrainingAvailability.weekdaysMondayFirst.filter { $0 != day }.map { other in
            let name = OnboardingWeekday.label(other)
            return SteelChoice(title: name, effect: SteelFreeWords.hours(week.dayPlan(other) ?? V1DayPlan(), isOpen: week.openWeekdays.contains(other)), symbol: "arrow.right") {
                copy(to: [other], said: name.lowercasedFirst)
            }
        } + [
            SteelChoice(title: String(localized: "Du lundi au vendredi"), symbol: "briefcase") { copy(to: Array(1...5), said: String(localized: "Du lundi au vendredi").lowercasedFirst) },
            SteelChoice(title: String(localized: "Tous les jours"), symbol: "calendar") { copy(to: V1TrainingAvailability.weekdaysMondayFirst, said: String(localized: "Tous les jours").lowercasedFirst) },
        ]
    }

    private var sports: [AllowedDiscipline] { (plan.sports ?? []).compactMap(AllowedDiscipline.init(rawValue:)) }

    /// The sport's name in the profile's catalog: « run » for « RUN ».
    private static func ball(_ sport: AllowedDiscipline) -> String { sport.rawValue.lowercased() }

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

    private func copy(to days: [Int], said: String) {
        withAnimation(.snappy) { copied = said }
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
            case .any: String(localized: "Peu importe")
            case .short: String(localized: "Courte")
            case .long: String(localized: "Longue")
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

    /// The day said whole: « Lundi, de 12 h à 14 h. ».
    static func sentence(_ day: String, slots: [SteelWindow], isOpen: Bool) -> String {
        guard isOpen else { return String(localized: "\(day), c’est repos.") }
        return switch slots.count {
        case 0: String(localized: "\(day), quand tu veux.")
        case 1: String(localized: "\(day), de \(window(slots[0])).")
        case let count: String(localized: "\(day), \(SteelWords.duration(Int((slots.reduce(0) { $0 + $1.end - $1.start } * 60).rounded()))) en \(count) créneaux.")
        }
    }

    static func hours(_ plan: V1DayPlan, isOpen: Bool) -> String {
        guard isOpen else { return String(localized: "repos") }
        let windows = plan.windows
        // One line whatever the day holds: two times one over the other broke the list (the athlete, 2026-12-26).
        return switch windows.count {
        case 0: String(localized: "quand tu veux")
        case 1: window(windows[0])
        case 2 where windows[0].partOfDay != windows[1].partOfDay: String(localized: "\(windows[0].partOfDay) et \(windows[1].partOfDay)")
        case let count: String(localized: "\(count) créneaux")
        }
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

/// The hours of that line, written once.
struct SteelHourScale: View {
    let hours: [Int]
    @State private var width: CGFloat = 0

    var body: some View {
        ZStack(alignment: .topLeading) {
            ForEach(hours, id: \.self) { hour in
                Text(verbatim: "\(hour)").font(SteelType.fixed(12)).foregroundStyle(SharpitColor.slate).fixedSize().frame(width: 24)
                    .offset(x: min(width - 20, max(-4, width * SteelWindow.share(Double(hour)) - 12)))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .accessibilityHidden(true)
    }
}

/// The same line, large: a slot is moved by its middle and stretched by its ends; where nothing stands, a
/// touch puts one.
struct SteelSlotEditor: View {
    let slots: [SteelWindow]
    let keep: ([SteelWindow]) -> Void

    /// The slot held, and where what the finger holds of it stood when it was taken.
    @State private var held: (index: Int, from: Double)?
    @State private var width: CGFloat = 0

    private static let height: CGFloat = 60
    private static let grip: CGFloat = 26

    var body: some View {
        VStack(spacing: 8) {
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: SharpitRadius.inset, style: .continuous).fill(SharpitColor.tile)
                    .gesture(SpatialTapGesture(coordinateSpace: .named("day")).onEnded { touch in
                        guard let new = SteelWindow.around(SteelWindow.day.lowerBound + touch.location.x / max(1, width) * (SteelWindow.day.upperBound - SteelWindow.day.lowerBound), in: slots) else { return }
                        SharpitHaptics.play(.notch(major: true))
                        keep((slots + [new]).sorted { $0.start < $1.start })
                    })
                ForEach([9, 12, 15, 18], id: \.self) { hour in
                    Rectangle().fill(SharpitColor.divider).frame(width: 1, height: Self.height - 24).offset(x: x(Double(hour))).allowsHitTesting(false)
                }
                ForEach(slots.indices, id: \.self, content: block)
            }
            .frame(height: Self.height)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
            .coordinateSpace(.named("day"))
            SteelHourScale(hours: [6, 9, 12, 15, 18, 22])
        }
    }

    private func x(_ hour: Double) -> CGFloat { width * SteelWindow.share(hour) }

    private func block(_ index: Int) -> some View {
        let slot = slots[index], from = x(slot.start), wide = max(20, x(slot.end) - from)
        return RoundedRectangle(cornerRadius: SharpitRadius.tile, style: .continuous).fill(SteelInk.azure.color)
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
            .gesture(DragGesture(minimumDistance: 2, coordinateSpace: .named("day")).onChanged { touch in
                // From where the end stood, never to where the finger landed: a mere touch moved it by half an hour.
                if held?.index != index { held = (index, hour) }
                pull(edge, index, to: (held?.from ?? hour) + touch.translation.width / max(1, width) * (SteelWindow.day.upperBound - SteelWindow.day.lowerBound))
            }.onEnded { _ in held = nil })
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
        GlassWord(hour.map(SteelWords.clock) ?? String(localized: "aucune heure"), size: 16) {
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

    /// As many slots as the server keeps for a day.
    static let most = 4

    /// Two hours around the hour touched, cut to what is free there.
    static func around(_ hour: Double, in slots: [SteelWindow]) -> SteelWindow? {
        guard slots.count < most, day.contains(hour), !slots.contains(where: { $0.start <= hour && hour <= $0.end }) else { return nil }
        let floor = slots.map(\.end).filter { $0 < hour }.max() ?? day.lowerBound, roof = slots.map(\.start).filter { $0 > hour }.min() ?? day.upperBound
        guard roof - floor >= 0.5 else { return nil }
        let length = min(2, roof - floor), start = max(floor, min(roof - length, ((hour - length / 2) * 2).rounded() / 2))
        return SteelWindow(start: start, end: start + length)
    }

    var partOfDay: String {
        if start >= 17 { return String(localized: "le soir") }
        if start >= 11, end <= 15 { return String(localized: "à midi") }
        return end <= 13 ? String(localized: "le matin") : String(localized: "dans la journée")
    }
}
