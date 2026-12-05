import SwiftData
import SwiftUI
import TipKit

/// The day's journal: what the athlete did, took or felt, beside the numbers the
/// devices report on their own.
struct JournalView: View {
    @State private var store: JournalStore
    /// Nil when the client cannot read the analyses (a test stub): the toolbar then omits them.
    @State private var analysesStore: JournalAnalysesStore?
    @State private var showsPrefs = false
    @State private var showsWellness = false
    @State private var showsCaffeine = false
    @State private var showsHydration = false
    @State private var showsDriving = false
    @Environment(SharpitToastCenter.self) private var toastCenter: SharpitToastCenter?
    @Environment(ShellRouter.self) private var router: ShellRouter?

    private let wellness: any WellnessServing
    private let tokenProvider: () async throws -> String

    init(
        client: any JournalServing,
        wellness: any WellnessServing,
        tokenProvider: @escaping () async throws -> String,
        modelContext: ModelContext? = nil,
        dataDaysClient: any DataDaysServing = SharpitClient()
    ) {
        self.wellness = wellness
        self.tokenProvider = tokenProvider
        _analysesStore = State(
            initialValue: (client as? any JournalAnalysesServing).map {
                JournalAnalysesStore(client: $0, tokenProvider: tokenProvider)
            }
        )
        _store = State(
            initialValue: JournalStore(
                client: client,
                tokenProvider: tokenProvider,
                modelContext: modelContext,
                journalDays: { try await dataDaysClient.dataDays(domain: .journal, from: $0, to: $1, token: $2) },
                checkinMood: { dayId, token in
                    try await wellness.wellnessCheckin(trainingDayId: dayId, token: token).entry
                        .flatMap { WellnessScore(rawValue: $0.mood) }
                        .map { WellnessDimension.mood.label(for: $0) }
                }
            )
        )
    }

    var body: some View {
        entries
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .cliniqueSheet(wash: .coach, height: 240)
            .navigationTitle("Journal")
            .navigationBarTitleDisplayMode(.inline)
            // The bar carries the way back and the signals' choice; the name opens the page.
            .toolbar {
                ToolbarItem(placement: .principal) { Text("") }
                // The analyses a glyph away, then the signals' choice: no scrolling to the foot.
                if let analysesStore {
                    ToolbarItem(placement: .topBarTrailing) {
                        NavigationLink { JournalAnalysesView(store: analysesStore) } label: {
                            Label("Analyses du journal", systemImage: "chart.xyaxis.line")
                        }
                    }
                    SharpitBarGap()
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showsPrefs = true } label: {
                        Label("Choisir mes signaux", systemImage: "plus")
                    }
                    .disabled(store.phase == .loading)
                }
            }
            .sheet(isPresented: $showsPrefs) {
                JournalPrefsDrawer(store: store)
            }
            .sheet(isPresented: $showsWellness) {
                MorningWellnessSheet(
                    client: wellness,
                    tokenProvider: tokenProvider,
                    trainingDayId: store.trainingDayId,
                    onSaved: { router?.noteMorningCheckIn() }
                ) { label in
                    store.applyMoodLabel(label)
                }
            }
            .sheet(isPresented: $showsCaffeine) {
                CaffeineInputSheet(store: store)
            }
            .sheet(isPresented: $showsDriving) {
                DrivingInputSheet(store: store)
            }
            .sheet(isPresented: $showsHydration) {
                HydrationInputSheet(store: store)
            }
            .task { await store.load() }
            .task { await DaySwipeTip.dayOpened.donate() }
            .task { await store.markAnsweredDays() }
            .task { await analysesStore?.load() }
            .onDisappear {
                Task { await store.flushPendingSave() }
            }
            .onChange(of: store.saveFailure) { _, failure in
                if let failure {
                    toastCenter?.show(
                        failure,
                        symbol: "exclamationmark.triangle.fill",
                        tone: .error,
                        autoDismissAfter: 3.5
                    )
                }
            }
    }

    /// The header stays whatever the day's state: a day that failed to load is still one swipe
    /// or one tap away from another.
    private var entries: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                JournalHeader(
                    store: store,
                    date: store.selectedDate,
                    isComplete: store.phase == .ready && !store.isReadingDay && isComplete(store.openDay),
                    isSettling: store.isSettlingDay,
                    streak: streak
                )
                    .padding(.bottom, 14)
                TipView(DaySwipeTip())
                    .sharpitTipStyle()
                    .padding(.bottom, 14)
                switch store.phase {
                case .loading:
                    JournalLoadingRows()
                case .failed(let message):
                    SharpitStateMessage.failed(message) { Task { await store.load() } }
                        .embedded()
                    .padding(.top, SharpitSpacing.xl)
                case .ready:
                    if store.hasNothingToShow {
                        ContentUnavailableView {
                            Label("Rien à suivre", systemImage: "book.closed")
                        } description: {
                            Text("Choisis ce que tu veux noter chaque jour.")
                        } actions: {
                            Button("Choisir mes signaux") { showsPrefs = true }
                        }
                        .padding(.top, SharpitSpacing.xl)
                    }
                    dayLines(store.openDay, pending: store.isReadingDay)
                    insight
                }
            }
            .padding(.horizontal, 24)
            .padding(.top, SharpitSpacing.xs)
            .padding(.bottom, 96)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollsToTop(whenChanged: store.selectedDate)
        .scrollDisabled(store.phase == .loading)
        .daySwipe(day: store.selectedDate) { day in Task { await store.selectDate(day) } } neighbor: { day in
            // The day beside, under its own date: its answers when it was read before, else its
            // lines with their values pending — only the very first read draws the whole skeleton.
            let known = store.knownDay(on: day)
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    JournalHeader(
                        store: store,
                        date: day,
                        isComplete: known.map(isComplete) ?? false,
                        isSettling: true,
                        streak: streak
                    )
                    .padding(.bottom, 14)
                    if store.hasReadPrefs {
                        dayLines(
                            known ?? JournalDayRead(entry: V1DayJournalEntry(trainingDayId: TrainingDayId.today(now: day))),
                            pending: known == nil
                        )
                    } else {
                        JournalLoadingRows()
                    }
                }
                .padding(.horizontal, 24)
                .padding(.top, SharpitSpacing.xs)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollDisabled(true)
            .allowsHitTesting(false)
        }
    }

    /// Days in a row with something noted, ending today or yesterday: the same whatever day is shown.
    private var streak: Int {
        JournalStreak.count(endingOn: .now) { store.hasAnswer(on: $0) }
    }

    /// Every signal of the day answered.
    private func isComplete(_ day: JournalDayRead) -> Bool {
        let counts = noted(day)
        return counts.total > 0 && counts.noted == counts.total
    }

    private func noted(_ day: JournalDayRead) -> (noted: Int, total: Int) {
        let entry = day.entry
        var noted = 0, total = 0
        for trackable in store.visibleTrackables {
            switch trackable.kind {
            case .factor: total += 1; noted += entry.state(of: trackable.id) == .unset ? 0 : 1
            case .caffeine: total += 1; noted += (entry.caffeineMg ?? 0) > 0 ? 1 : 0
            case .hydration: total += 1; noted += (entry.hydrationMl ?? 0) > 0 ? 1 : 0
            case .driving: total += 1; noted += (entry.drivingMinutes ?? 0) > 0 ? 1 : 0
            case .mood: total += 1; noted += day.moodLabel == nil ? 0 : 1
            case .auto, .diet: break
            }
        }
        for item in store.visibleCustomItems {
            total += 1
            noted += entry.state(of: item.id) == .unset ? 0 : 1
        }
        return (noted, total)
    }

    /// The day in the order it was lived, a titled group each: the day's values, what the
    /// devices measured, the night that ended this morning, then the day's own signals.
    /// `pending`: the lines are known, the day's answers are not — values redacted, nothing
    /// tappable, and none of the shown day's own lines (the checklist) carried over.
    private func dayLines(_ day: JournalDayRead, pending: Bool) -> some View {
        let metrics = store.visibleTrackables.filter { $0.kind == .mood }
            + store.visibleTrackables.filter { [.caffeine, .hydration, .driving].contains($0.kind) }
        return VStack(alignment: .leading, spacing: 26) {
            if !metrics.isEmpty {
                JournalGroup(title: String(localized: "Journée"), hue: SharpitColor.pillarNutrition) {
                    ForEach(metrics) { trackable in metricLine(trackable, day: day) }
                }
            }
            if !pending, !day.checklist.isEmpty {
                JournalGroup(title: String(localized: "Mesuré pour toi"), hint: String(localized: "Lu de tes données. Rien à noter."), hue: SharpitColor.pillarRecovery) {
                    ForEach(day.checklist) { item in JournalChecklistLine(item: item) }
                }
            }
            if !store.priorNightTrackables.isEmpty {
                JournalGroup(title: String(localized: "Nuit dernière"), hue: SharpitColor.pillarSleep) {
                    ForEach(store.priorNightTrackables) { trackable in
                        factorLine(id: trackable.id, label: trackable.label, symbol: trackable.emoji, day: day, pending: pending)
                    }
                }
            }
            if !store.dayTrackables.isEmpty || !store.visibleCustomItems.isEmpty {
                JournalGroup(title: String(localized: "Signaux du jour"), hue: SharpitColor.pillarCoach) {
                    ForEach(store.dayTrackables) { trackable in
                        factorLine(id: trackable.id, label: trackable.label, symbol: trackable.emoji, day: day, pending: pending)
                    }
                    ForEach(store.visibleCustomItems) { item in
                        factorLine(id: item.id, label: item.label, symbol: "✏️", day: day, pending: pending)
                    }
                }
            }
        }
        .environment(\.journalNamesStaySharp, true)
        .redacted(reason: pending ? .placeholder : [])
        .allowsHitTesting(!pending)
    }

    private func factorLine(id: String, label: String, symbol: String, day: JournalDayRead, pending: Bool) -> some View {
        JournalFactorLine(label: label, symbol: symbol, state: pending ? .unset : day.entry.state(of: id)) {
            store.set(factorId: id, to: $0)
        }
    }

    @ViewBuilder
    private func metricLine(_ trackable: JournalTrackable, day: JournalDayRead) -> some View {
        switch trackable.kind {
        case .mood:
            JournalLine(title: trackable.label, symbol: trackable.emoji, detail: String(localized: "Lu de ton ressenti du matin"), onOpen: { showsWellness = true }) {
                Button { showsWellness = true } label: {
                    if let mood = day.moodLabel {
                        JournalCapsule(text: mood, style: .quiet)
                    } else {
                        JournalCapsule(text: JournalReadout.answer(.unset), style: .outline)
                    }
                }
                .buttonStyle(.sharpitPressable)
                .accessibilityLabel(trackable.label)
                .accessibilityHint("Ouvre le ressenti du matin")
            }
        case .caffeine:
            // Caffeine and water read alike: the words open the sheet, the stepper adds a usual portion.
            JournalLine(title: trackable.label, symbol: trackable.emoji, detail: String(localized: "Un café ≈ 80 mg"), onOpen: { showsCaffeine = true }) {
                JournalStepper(
                    value: JournalAmountFormat.milligrams(day.entry.caffeineMg ?? 0),
                    label: trackable.label,
                    onLess: { store.adjustCaffeine(by: -80) },
                    onMore: { store.adjustCaffeine(by: 80) }
                )
            }
        case .hydration:
            JournalLine(title: trackable.label, symbol: trackable.emoji, detail: String(localized: "Un verre ≈ 25 cl"), onOpen: { showsHydration = true }) {
                JournalStepper(
                    value: JournalAmountFormat.volume(day.entry.hydrationMl ?? 0),
                    label: trackable.label,
                    onLess: { store.adjustHydration(by: -250) },
                    onMore: { store.adjustHydration(by: 250) }
                )
            }
        case .driving:
            JournalLine(title: trackable.label, symbol: trackable.emoji, detail: String(localized: "Par quarts d'heure"), onOpen: { showsDriving = true }) {
                Button { showsDriving = true } label: {
                    if (day.entry.drivingMinutes ?? 0) == 0 {
                        JournalCapsule(text: JournalReadout.answer(.unset), style: .outline)
                    } else {
                        JournalCapsule(text: JournalDrivingFormat.minutes(day.entry.drivingMinutes), style: .quiet)
                    }
                }
                .buttonStyle(.sharpitPressable)
                .accessibilityLabel(trackable.label)
                .accessibilityHint("Ouvre la durée de conduite")
            }
        case .factor, .auto, .diet:
            // A derived line or a standing diet carries no value, so it has no line here.
            EmptyView()
        }
    }

    /// « Ce que ton journal montre »: the analyses' one sentence, and the way to all of them.
    @ViewBuilder
    private var insight: some View {
        if let analysesStore, let analyses = analysesStore.analyses {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .firstTextBaseline) {
                    Text("Ce que ton journal montre")
                        .font(SharpitTypography.sectionTitle)
                        .tracking(SharpitTypography.sectionTitleTracking)
                        .foregroundStyle(SharpitColor.foreground)
                    Spacer(minLength: SharpitSpacing.xs)
                    Text("Tout voir")
                        .font(SharpitTypography.system(size: 15, weight: .regular, relativeTo: .subheadline))
                        .foregroundStyle(SharpitColor.foreground)
                }
                HStack(alignment: .center, spacing: 14) {
                    HStack(alignment: .bottom, spacing: 6) {
                        RoundedRectangle(cornerRadius: 4).fill(SharpitColor.pillarSleep.opacity(0.25)).frame(width: 15, height: 26)
                        RoundedRectangle(cornerRadius: 4).fill(SharpitColor.pillarNutrition).frame(width: 15, height: 15)
                    }
                    .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(analyses.reading?.headline ?? String(localized: "Pas encore assez de jours notés"))
                            .font(SharpitTypography.system(size: 16, weight: .semibold, relativeTo: .callout))
                            .foregroundStyle(SharpitColor.foreground)
                        Text(analyses.reading?.verdict ?? JournalAnalysesReadout.progress(analyses))
                            .font(SharpitTypography.system(size: 13, weight: .regular, relativeTo: .footnote, digits: true))
                            .foregroundStyle(SharpitColor.slate)
                    }
                    .multilineTextAlignment(.leading)
                    Spacer(minLength: 0)
                }
                .cliniqueCard()
            }
            .padding(.top, 26)
            .overlay {
                NavigationLink { JournalAnalysesView(store: analysesStore) } label: { Color.clear.contentShape(.rect) }
                    .accessibilityLabel("Analyses du journal")
            }
        }
    }
}

extension JournalCatalogue {
    /// A measured line's own emoji — steps, sleep, stress — by the id the server sends; a plain
    /// chart when the id is one the app does not know.
    static func emoji(forAuto id: String) -> String {
        all.first { $0.id == id }?.emoji ?? "📈"
    }
}

/// How the journal words what the server sends as numbers and states.
nonisolated enum JournalReadout {
    /// « 1,2 L »; nil while nothing was drunk or noted.
    static func litres(_ millilitres: Int?, locale: Locale = .current) -> String? {
        guard let millilitres, millilitres > 0 else { return nil }
        return (Double(millilitres) / 1_000).formatted(.number.precision(.fractionLength(0...1)).locale(locale)) + " L"
    }

    /// The answer a tap leaves: the one tapped, or none when it was already given.
    static func tapped(_ answer: JournalFactorState, from current: JournalFactorState) -> JournalFactorState {
        current == answer ? .unset : answer
    }

    /// Unanswered is a real third answer, said « À noter ».
    static func answer(_ state: JournalFactorState) -> String {
        switch state {
        case .unset: String(localized: "À noter")
        case .yes: String(localized: "Oui")
        case .no: String(localized: "Non")
        }
    }
}

/// « ✅ Journée complète », landing once when the last signal of the day is answered.
private struct JournalDaySeal: View {
    let isComplete: Bool

    var body: some View {
        VStack(spacing: 0) {
            if isComplete {
                JournalWinPill(text: String(localized: "✅ Journée complète"))
                    .transition(.scale(scale: 0.8).combined(with: .opacity))
                    .padding(.top, 6)
            }
        }
        .animation(SharpitMotion.gated(.spring(duration: 0.35, bounce: 0)), value: isComplete)
        .onChange(of: isComplete) { _, complete in
            if complete { SharpitHaptics.play(.success) }
        }
    }
}

/// « Journal », then the day it shows and, in words, the days in a row noted. The day opens the calendar.
private struct JournalHeader: View {
    @Bindable var store: JournalStore
    /// The day this page shows: its own, also on the page a swipe brings in.
    let date: Date
    /// Every signal of the shown day answered: the seal lands, felt once.
    let isComplete: Bool
    /// The day is still being read: a seal that shows then was earned before, not just now.
    let isSettling: Bool
    /// Days in a row with something noted, ending today or yesterday.
    let streak: Int
    private let weeks = SharpitWeeks(offsets: SharpitWeeks.history)
    @State private var showingCalendar = false

    /// « 5 jours d’affilée », said once there are two.
    private var streakWords: String? {
        streak >= 2 ? String(localized: "\(streak) jours d’affilée") : nil
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Journal")
                .font(SharpitTypography.system(size: 32, weight: .semibold, relativeTo: .largeTitle))
                .tracking(-0.6)
                .foregroundStyle(SharpitColor.foreground)
                .accessibilityAddTraits(.isHeader)
            Button { showingCalendar = true } label: {
                Text([date.sharpitFormatted(.dateTime.weekday(.wide).day().month(.wide)).capitalizedFirst, streakWords].compactMap(\.self).joined(separator: " · "))
                    .font(SharpitTypography.system(size: 16, weight: .regular, relativeTo: .callout, digits: true))
                    .foregroundStyle(SharpitColor.slate)
                    .multilineTextAlignment(.leading)
            }
            .buttonStyle(.sharpitPressable)
            .accessibilityHint("Ouvre le calendrier")
            // A new identity per day, and once it is read: the seal arrives and is felt only
            // when a tap completes the day on screen, never on turning to a day already full.
            JournalDaySeal(isComplete: isComplete)
                .id("\(TrainingDayId.today(now: date))-\(isSettling)")
        }
        .sheet(isPresented: $showingCalendar) {
            SharpitCalendarSheet(
                title: String(localized: "Journal"),
                initial: store.selectedDate,
                weeks: weeks,
                range: weeks.selectableDates.lowerBound...Date.now,
                marks: calendarMarks,
                legend: [(.filled, String(localized: "Journal rempli")), (.muted, String(localized: "Rien de noté"))],
                onPick: { day in Task { await store.selectDate(day) } },
                onToday: { Task { await store.selectDate(.now) } }
            )
        }
    }

    /// Every day the calendar shows: filled where something was noted, muted where the day was
    /// read and holds nothing, nothing while unknown.
    private var calendarMarks: [Date: SharpitCalendarMark] {
        let calendar = weeks.calendar
        let today = calendar.startOfDay(for: .now)
        var marks: [Date: SharpitCalendarMark] = [:]
        var day = calendar.startOfDay(for: weeks.selectableDates.lowerBound)
        while day <= today {
            switch store.hasAnswer(on: day) {
            case true?: marks[day] = .filled
            case false?: marks[day] = .muted
            case nil: break
            }
            guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { break }
            day = next
        }
        return marks
    }
}

/// The journal's own lines, redacted, in the shape it is about to show.
private struct JournalLoadingRows: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 26) {
            JournalGroup(title: String(localized: "Journée")) {
                JournalLine(title: String(localized: "Humeur"), symbol: "🙂", detail: String(localized: "Lu de ton ressenti du matin")) {
                    JournalCapsule(text: JournalReadout.answer(.unset), style: .outline)
                }
            }
            JournalGroup(title: String(localized: "Signaux du jour")) {
                ForEach([String(localized: "Alcool"), String(localized: "Écrans tard"), String(localized: "Sieste")], id: \.self) { label in
                    JournalFactorLine(label: label, symbol: "⚪️", state: .unset) { _ in }
                }
            }
        }
        .redacted(reason: .placeholder)
        .allowsHitTesting(false)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Chargement du journal")
    }
}

/// A titled group of the analyses' cards.
struct JournalSection<Content: View>: View {
    let title: String
    var hint: String?
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: SharpitSpacing.xs) {
            SharpitEyebrow(title)
            if let hint {
                Text(hint)
                    .font(SharpitTypography.meta)
                    .foregroundStyle(SharpitColor.slate)
                    .fixedSize(horizontal: false, vertical: true)
            }
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// The journal's lines as one table on the sheet: a hairline above each, none after the last.
struct JournalLines<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        VStack(spacing: 0) {
            Group(subviews: content) { rows in
                ForEach(rows) { row in
                    CliniqueDivider()
                    row
                }
            }
        }
    }
}

/// A titled group of the day's lines: when they happened, then the lines under hairlines.
struct JournalGroup<Content: View>: View {
    let title: String
    var hint: String? = nil
    var hue: Color? = nil
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title)
                .font(SharpitTypography.sectionTitle)
                .tracking(SharpitTypography.sectionTitleTracking)
                .foregroundStyle(SharpitColor.foreground)
                .accessibilityAddTraits(.isHeader)
                // A group's name is the page's own: never redacted.
                .unredacted()
            if let hint {
                Text(hint)
                    .font(SharpitTypography.system(size: 13, weight: .regular, relativeTo: .caption))
                    .foregroundStyle(SharpitColor.slate)
                    .padding(.top, 2)
            }
            JournalLines { content }
                .padding(.top, 8)
                .environment(\.journalHue, hue)
        }
    }
}

/// A row's emoji in the signals' drawer and the check-in (`docs/adr/0044`), on its group's faint
/// wash so the groups still read apart.
struct JournalRowIcon: View {
    static let tile: CGFloat = 32
    let emoji: String
    /// The group's hue, as the tile's faint wash — a mark, never the line's text.
    var hue: Color? = nil

    var body: some View {
        SharpitEmoji(emoji, size: 17)
            .frame(width: Self.tile, height: Self.tile)
            .sharpitConcentricBackground(hue?.opacity(0.14) ?? SharpitColor.tile, minimum: 9)
            .accessibilityHidden(true)
    }
}

extension EnvironmentValues {
    /// The hue a journal group lends its lines' glyphs.
    @Entry var journalHue: Color? = nil
    /// The lines are the athlete's own, known before the day's answers are: their names and
    /// glyphs stay sharp under a redaction, which then hides the answers alone (`docs/adr/0038`).
    @Entry var journalNamesStaySharp = false
}

/// A journal line: a name over what it holds, its control at the trailing edge. The words open
/// the line's own sheet when it has one.
struct JournalLine<Control: View>: View {
    let title: String
    /// The line's glyph, on a quiet tile: the signals are told apart before they are read.
    var symbol: String? = nil
    var detail: String? = nil
    var onOpen: (() -> Void)? = nil
    @ViewBuilder let control: Control
    @Environment(\.journalHue) private var hue
    @Environment(\.journalNamesStaySharp) private var namesStaySharp
    @Environment(\.redactionReasons) private var redaction

    /// What the name and glyph are drawn under: nothing when they must stay sharp.
    private var nameRedaction: RedactionReasons { namesStaySharp ? [] : redaction }

    var body: some View {
        HStack(alignment: .center, spacing: SharpitSpacing.sm) {
            if let symbol { JournalRowIcon(emoji: symbol, hue: hue).redacted(reason: nameRedaction) }
            if let onOpen {
                Button(action: onOpen) { words.contentShape(.rect) }
                    .buttonStyle(.sharpitPressable)
            } else {
                words
            }
            control
        }
        .padding(.vertical, 10)
        .frame(minHeight: 60)
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(SharpitTypography.system(size: 16, weight: .semibold, relativeTo: .callout))
                .foregroundStyle(SharpitColor.foreground)
                .redacted(reason: nameRedaction)
            if let detail {
                Text(detail)
                    .font(SharpitTypography.system(size: 13, weight: .regular, relativeTo: .footnote, digits: true))
                    .foregroundStyle(SharpitColor.slate)
            }
        }
        .multilineTextAlignment(.leading)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// A line's answer as a capsule: an outline while it waits, ink for « oui », a quiet fill for « non ».
struct JournalCapsule: View {
    enum Style { case outline, ink, quiet }
    let text: String
    let style: Style

    var body: some View {
        Text(text)
            .font(SharpitTypography.system(size: 16, weight: style == .outline ? .regular : .semibold, relativeTo: .callout, digits: true))
            .foregroundStyle(style == .ink ? SharpitColor.primaryForeground : SharpitColor.foreground)
            .padding(.horizontal, 18)
            .frame(minWidth: 72, minHeight: 44)
            .background(fill, in: Capsule())
            .overlay(Capsule().strokeBorder(SharpitColor.divider, lineWidth: style == .outline ? 1 : 0))
            .contentShape(Capsule())
    }

    private var fill: Color {
        switch style {
        case .outline: .clear
        case .ink: SharpitColor.primary
        case .quiet: SharpitColor.tile
        }
    }
}

/// « − 160 mg + »: a value stepped in place.
struct JournalStepper: View {
    let value: String
    let label: String
    let onLess: () -> Void
    let onMore: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            step("minus", String(localized: "Moins"), onLess)
            Text(value)
                .font(SharpitTypography.system(size: 16, weight: .semibold, relativeTo: .callout, digits: true))
                .foregroundStyle(SharpitColor.foreground)
                .contentTransition(.numericText())
                .frame(minWidth: 62)
            step("plus", String(localized: "Plus"), onMore)
        }
        .padding(.horizontal, 4)
        .background(SharpitColor.tile, in: Capsule())
        .accessibilityElement(children: .contain)
        .accessibilityLabel(label)
        .accessibilityValue(value)
    }

    private func step(_ symbol: String, _ name: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(SharpitColor.foreground)
                .frame(width: 40, height: 44)
                .contentShape(.rect)
        }
        .buttonStyle(.sharpitPressable)
        .accessibilityLabel(name)
    }
}

/// One derived line: whether the day met a threshold, and by how much. Read-only.
private struct JournalChecklistLine: View {
    let item: V1JournalAutoChecklistItem

    var body: some View {
        JournalLine(title: item.label, symbol: JournalCatalogue.emoji(forAuto: item.id), detail: item.detail?.isEmpty == false ? item.detail : nil) {
            Image(systemName: item.status == .done ? "checkmark.circle" : item.status == .missed ? "minus.circle" : "circle.dashed")
                .font(.system(size: 22, weight: .regular))
                // Only a met threshold takes a tone: a missed one stays quiet, the journal never scolds.
                .foregroundStyle(item.status == .done ? SharpitColor.pillarRecovery : SharpitColor.slate.opacity(0.6))
                .accessibilityLabel(item.status == .done ? String(localized: "Atteint") : item.status == .missed ? String(localized: "Pas atteint") : String(localized: "Pas de mesure"))
        }
        .accessibilityElement(children: .combine)
    }
}

/// A yes / no / unanswered signal. Both answers are on the line: a tap gives one, a second tap
/// on it takes it back — unanswered is its own answer, since the analyses only weigh what the
/// athlete actually said.
struct JournalFactorLine: View {
    let label: String
    var symbol: String? = nil
    let state: JournalFactorState
    let onChange: (JournalFactorState) -> Void

    var body: some View {
        JournalLine(title: label, symbol: symbol) {
            HStack(spacing: 2) {
                answer(.no)
                answer(.yes)
            }
            .padding(3)
            .background(SharpitColor.tile, in: Capsule())
            .animation(SharpitMotion.selection, value: state)
            .accessibilityElement(children: .contain)
            .accessibilityLabel(label)
            .accessibilityValue(JournalReadout.answer(state))
        }
    }

    private func answer(_ value: JournalFactorState) -> some View {
        let isChosen = state == value
        return Button { onChange(JournalReadout.tapped(value, from: state)) } label: {
            Text(JournalReadout.answer(value))
                .font(SharpitTypography.system(size: 15, weight: .semibold, relativeTo: .subheadline))
                .foregroundStyle(isChosen ? SharpitColor.primaryForeground : SharpitColor.slate)
                .frame(minWidth: 52, minHeight: 38)
                .background(isChosen ? SharpitColor.primary : .clear, in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.sharpitPressable)
        .accessibilityAddTraits(isChosen ? .isSelected : [])
        .accessibilityHint(isChosen ? String(localized: "Touche de nouveau pour retirer ta réponse") : "")
    }
}

/// A win said on the journal's head: an emoji and its words on a quiet capsule.
private struct JournalWinPill: View {
    let text: String

    var body: some View {
        Text(text)
            .font(SharpitTypography.system(size: 13, weight: .semibold, relativeTo: .footnote, digits: true))
            .foregroundStyle(SharpitColor.foreground)
            .padding(.horizontal, 10)
            .frame(minHeight: 26)
            .background(SharpitColor.tile, in: Capsule())
    }
}

/// Days in a row with something noted (the athlete's call, 2026-11-29, lifting the ban on streak
/// counters): counted back from today, or from yesterday while today is still empty; a day not
/// known yet ends the count rather than being guessed.
nonisolated enum JournalStreak {
    static func count(endingOn day: Date, calendar: Calendar = .current, answered: (Date) -> Bool?) -> Int {
        var date = day
        if answered(date) != true, let yesterday = calendar.date(byAdding: .day, value: -1, to: date) {
            date = yesterday
        }
        var count = 0
        while answered(date) == true, count < 400 {
            count += 1
            guard let previous = calendar.date(byAdding: .day, value: -1, to: date) else { break }
            date = previous
        }
        return count
    }
}
