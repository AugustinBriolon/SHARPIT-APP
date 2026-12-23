import SwiftUI

/// When the athlete can train: a day picked on the week's rail, its hours held open on the day's ring.
struct SteelFreePage: View {
    let store: SteelMeStore
    let back: String

    @State private var day = SteelDaysRail.order[SteelSessionReading.weekday(.now, .current)]
    @Environment(\.colorScheme) private var colorScheme

    private var week: V1TrainingAvailability { store.athlete.trainingAvailability ?? V1TrainingAvailability() }
    private var plan: V1DayPlan { week.dayPlan(day) ?? V1DayPlan() }
    private var isFree: Bool { week.availableWeekdays.contains(day) }
    private var window: SteelWindow? { isFree ? plan.slots?.first.flatMap(SteelWindow.init) : nil }

    var body: some View {
        SteelLeaf(small: String(localized: "Tes disponibilités"), back: back) {
            SteelSentence(sentence, size: 26).contentTransition(.numericText()).frame(minHeight: 44).padding(.top, 8)
            rail.padding(.top, 14)
            ring.padding(.top, 10)
            SteelButtonFlow {
                SteelSoftButton(isFree ? String(localized: "Pas ce jour-là") : String(localized: "Libérer ce jour")) { change { free(&$0, isFree: !isFree) } }
                if isFree { SteelSoftButton(window == nil ? String(localized: "Choisir l’heure") : String(localized: "Toute la journée")) { change { hold(&$0, window == nil ? SteelWindow(start: 18, end: 20) : nil) } } }
                if isFree { SteelSoftButton(String(localized: "Pareil toute la semaine")) { change { spread(&$0) } } }
            }
            others
            if isFree { habits.padding(.top, 26) }
            rules.padding(.top, 26)
        }
        .disabled(!store.isRead)
        .onDisappear { store.settle() }
        .task { if !store.isRead { await store.profile.load() } }
    }

    private var sentence: String {
        let name = OnboardingWeekday.label(day)
        guard isFree else { return String(localized: "\(name), rien.") }
        guard let window else { return String(localized: "\(name), quand tu veux.") }
        return String(localized: "\(name), tu as \(SteelWords.duration(Int((window.end - window.start) * 60))).")
    }

    // MARK: - Changing

    private func change(_ edit: (inout V1TrainingAvailability) -> Void) {
        var next = week
        edit(&next)
        withAnimation(.snappy) { store.slide { $0.setTrainingAvailability(next) } }
    }

    private func free(_ week: inout V1TrainingAvailability, isFree: Bool) {
        week.availableWeekdays = V1TrainingAvailability.ordered(isFree ? week.availableWeekdays + [day] : week.availableWeekdays.filter { $0 != day })
    }

    /// The first slot is the one the ring holds; the others stay as they are.
    private func hold(_ week: inout V1TrainingAvailability, _ window: SteelWindow?) {
        var plan = week.dayPlan(day) ?? V1DayPlan()
        plan.slots = (window.map { [$0.slot] } ?? []) + (plan.slots ?? []).dropFirst()
        if plan.slots?.isEmpty == true { plan.slots = nil }
        week.setDayPlan(plan, for: day)
    }

    private func spread(_ week: inout V1TrainingAvailability) {
        let slots = plan.slots
        for other in 1...5 {
            var plan = week.dayPlan(other) ?? V1DayPlan()
            plan.slots = slots
            week.setDayPlan(plan, for: other)
        }
        week.availableWeekdays = V1TrainingAvailability.ordered(week.availableWeekdays + Array(1...5))
    }

    // MARK: - The week

    private var rail: some View {
        SteelSevenSeats(labels: SteelDaysRail.order.map { OnboardingWeekday.shortLabels[$0].lowercased() }) { place in
            let here = SteelDaysRail.order[place], isHere = here == day, isFree = week.availableWeekdays.contains(here)
            Button { withAnimation(.snappy) { day = here } } label: {
                ZStack {
                    if isFree {
                        SteelBall(heat: isHere ? 0.84 : nil).padding(-SteelBall.margin).frame(width: 42, height: 42)
                        if let window = week.dayPlan(here)?.slots?.first.flatMap(SteelWindow.init) {
                            Text(Self.short(window)).font(.custom(SteelType.family, fixedSize: 13).weight(.bold)).foregroundStyle(isHere ? .white : SteelColor.onBall)
                        }
                    } else if isHere {
                        Circle().strokeBorder(.primary.opacity(0.9), lineWidth: 2).frame(width: 34, height: 34)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity).contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(OnboardingWeekday.label(here))
            .accessibilityValue(isFree ? week.dayPlan(here)?.slots?.first.flatMap(SteelWindow.init).map(Self.words) ?? String(localized: "quand tu veux") : String(localized: "rien"))
            .accessibilityAddTraits(isHere ? .isSelected : [])
        }
    }

    /// « 2h », « 1h30 »: it stands on a ball.
    private static func short(_ window: SteelWindow) -> String {
        let minutes = Int((window.end - window.start) * 60)
        return minutes % 60 == 0 ? "\(minutes / 60)h" : "\(minutes / 60)h\(minutes % 60)"
    }

    private static func words(_ window: SteelWindow) -> String { String(localized: "\(SteelWords.clock(window.start)) à \(SteelWords.clock(window.end))") }

    // MARK: - The day

    private var ring: some View {
        GeometryReader { proxy in
            let crown = CGPoint(x: proxy.size.width / 2, y: 37)
            SteelTrackSurface(pose: .init(fold: 0, crown: crown, rail: .zero, railLength: 331, filled: -0.03, bead: 0, isDark: colorScheme == .dark)).accessibilityHidden(true)
            VStack(spacing: 2) {
                SteelSentence(window.map(Self.words) ?? (isFree ? String(localized: "Quand tu veux") : String(localized: "Repos")), size: 32).multilineTextAlignment(.center).contentTransition(.numericText())
                if let window { Text(window.partOfDay).font(SteelType.label).opacity(0.8) }
            }
            .frame(width: 230).position(x: crown.x, y: crown.y + SteelTrackGeometry.ringDiameter / 2)
            if let window {
                SteelHeldArc(from: window.share(window.start), to: window.share(window.end), crown: crown)
                    .stroke(LinearGradient(colors: [SteelColor.poured(0.56), SteelColor.poured(0.7), SteelColor.poured(0.86)], startPoint: .leading, endPoint: .trailing), style: StrokeStyle(lineWidth: 11, lineCap: .round))
                    .allowsHitTesting(false)
                grip(window.start, crown: crown, name: String(localized: "Début")) { window.starting(at: $0) }
                grip(window.end, crown: crown, name: String(localized: "Fin")) { window.ending(at: $0) }
            }
            Text(SteelWords.clock(SteelWindow.day.lowerBound)).font(SteelType.caption).opacity(0.76).position(x: crown.x - 62, y: 336)
            Text(SteelWords.clock(SteelWindow.day.upperBound)).font(SteelType.caption).opacity(0.76).position(x: crown.x + 62, y: 336)
        }
        .frame(height: 350)
        .coordinateSpace(.named("ring"))
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
    }

    private func grip(_ hour: Double, crown: CGPoint, name: String, move: @escaping (Double) -> SteelWindow) -> some View {
        func set(_ wanted: Double) {
            let next = move(wanted)
            guard next != window else { return }
            SharpitHaptics.play(.notch(major: false))
            change { hold(&$0, next) }
        }
        return SteelBall().padding(-SteelBall.margin).frame(width: 44, height: 44)
            .contentShape(.circle.inset(by: -8))
            .position(SteelTrackGeometry.ringPoint(at: SteelWindow.share(hour), crown: crown))
            .gesture(DragGesture(minimumDistance: 0, coordinateSpace: .named("ring")).onChanged { touch in
                set(SteelWindow.hour(at: SteelTrackGeometry.ringShare(at: touch.location, crown: crown)))
            })
            .accessibilityElement()
            .accessibilityLabel(name)
            .accessibilityValue(SteelWords.clock(hour))
            .accessibilityAdjustableAction { set(hour + ($0 == .increment ? 0.5 : -0.5)) }
    }

    /// The slots past the first, written elsewhere: kept, shown, and let go one by one.
    @ViewBuilder
    private var others: some View {
        let more = Array((plan.slots ?? []).dropFirst().enumerated())
        if isFree, !more.isEmpty {
            SteelHead(title: String(localized: "Et aussi")).padding(.top, 20)
            ForEach(more, id: \.offset) { index, slot in
                SteelMenu(choices: [SteelChoice(title: String(localized: "Retirer ce créneau"), isDestructive: true) {
                    change { week in
                        var plan = plan
                        plan.slots?.remove(at: index + 1)
                        week.setDayPlan(plan, for: day)
                    }
                }]) { SteelItem(SteelWindow(slot).map(Self.words) ?? "\(slot.start), \(slot.end)") }
            }
        }
    }

    private var habits: some View {
        let sports = (plan.sports ?? []).compactMap(AllowedDiscipline.init(rawValue:))
        return SteelWordFlow {
            SteelSentence(String(localized: "Ce jour-là,"), size: 22)
            GlassMenu(Self.words(plan.length) + ",", size: 22, choices: [nil, V1DayPlan.Length.short, .long].map { length in
                SteelChoice(title: Self.words(length).capitalizedStart, isChosen: length == plan.length) {
                    change { week in
                        var plan = plan
                        plan.length = length
                        week.setDayPlan(plan, for: day)
                    }
                }
            })
            GlassMenu((sports.isEmpty ? String(localized: "n’importe quel sport") : sports.map { SteelWords.inline($0.label) }.joined(separator: ", ")) + ".", size: 22, choices: AllowedDiscipline.allCases.map { sport in
                SteelChoice(title: sport.label, isChosen: sports.contains(sport)) {
                    change { week in
                        var plan = plan
                        let next = Set(sports).symmetricDifference([sport])
                        plan.sports = AllowedDiscipline.allCases.filter(next.contains).map(\.rawValue)
                        week.setDayPlan(plan, for: day)
                    }
                }
            })
        }
    }

    private static func words(_ length: V1DayPlan.Length?) -> String {
        switch length {
        case nil: String(localized: "séance courte ou longue")
        case .short: String(localized: "une séance courte")
        case .long: String(localized: "une séance longue")
        }
    }

    // MARK: - Every day

    private var rules: some View {
        VStack(alignment: .leading, spacing: 8) {
            SteelHead(title: String(localized: "Tous les jours"))
            SteelWordFlow {
                SteelSentence(String(localized: "Jamais avant"), size: 22)
                SteelClockWord(name: String(localized: "Jamais avant"), hour: clock(\.earliestStart), resting: 7, end: ",")
                SteelSentence(String(localized: "jamais après"), size: 22)
                SteelClockWord(name: String(localized: "Jamais après"), hour: clock(\.latestEnd), resting: 20, end: ".")
            }
            SteelAsk(lead: String(localized: "Entre deux séances,"), word: gap(week.minHoursBetweenSessions ?? 0) + ".", choices: AvailabilityReadout.gapChoices.map { hours in
                SteelChoice(title: gap(hours).capitalizedStart, effect: AvailabilityReadout.gapDetail(hours), isChosen: hours == week.minHoursBetweenSessions ?? 0) { change { $0.minHoursBetweenSessions = hours > 0 ? hours : nil } }
            }, size: 22)
        }
    }

    private func gap(_ hours: Int) -> String { hours == 0 ? String(localized: "rien à attendre") : String(localized: "\(hours) h au moins") }

    private func clock(_ key: WritableKeyPath<V1TrainingAvailability, String?>) -> Binding<Double?> {
        Binding(get: { SteelSessionReading.clock(week[keyPath: key]) }, set: { hour in change { $0[keyPath: key] = hour.map(SteelWindow.wire) } })
    }
}

/// An hour in a sentence, set on the rule, or no hour at all.
struct SteelClockWord: View {
    let name: String
    @Binding var hour: Double?
    let resting: Double
    var end = ""
    @State private var isOpen = false

    var body: some View {
        GlassWord((hour.map(SteelWords.clock) ?? String(localized: "aucune heure")) + end, size: 22) {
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

/// A slot of a day, in hours, on a ring that goes from 6 to 22.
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
    func share(_ hour: Double) -> Double { Self.share(hour) }

    /// Half hours, as a finger can hold them.
    static func hour(at share: Double) -> Double { ((day.lowerBound + share * (day.upperBound - day.lowerBound)) * 2).rounded() / 2 }

    /// The two ends never cross, nor come closer than half an hour.
    func starting(at hour: Double) -> SteelWindow { SteelWindow(start: min(hour, end - 0.5), end: end) }
    func ending(at hour: Double) -> SteelWindow { SteelWindow(start: start, end: max(hour, start + 0.5)) }

    var partOfDay: String {
        if start >= 17 { return String(localized: "le soir") }
        if start >= 11, end <= 15 { return String(localized: "à midi") }
        return end <= 13 ? String(localized: "le matin") : String(localized: "dans la journée")
    }
}

/// The part of the day's ring held open.
nonisolated struct SteelHeldArc: Shape {
    var from: Double
    var to: Double
    let crown: CGPoint

    var animatableData: AnimatablePair<Double, Double> {
        get { .init(from, to) }
        set { (from, to) = (newValue.first, newValue.second) }
    }

    func path(in _: CGRect) -> Path {
        let radius = SteelTrackGeometry.ringDiameter / 2
        func angle(_ share: Double) -> Angle { .radians(SteelTrackGeometry.ringAngle * (share - 0.5) - .pi / 2) }
        var path = Path()
        path.addArc(center: CGPoint(x: crown.x, y: crown.y + radius), radius: radius, startAngle: angle(from), endAngle: angle(to), clockwise: false)
        return path
    }
}
