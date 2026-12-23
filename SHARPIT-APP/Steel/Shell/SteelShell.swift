import SwiftData
import SwiftUI

/// Whether this iPhone shows the steel design. Debug builds only, until it is released
/// (`docs/adr/0085`).
enum SteelPreview {
    static let key = "sharpit.steelPreview"
}

/// What the shell reads a day from.
typealias SteelDayServing = TodayServing & SleepServing & RecoveryServing & EffortServing & NutritionServing
typealias SteelPlanServing = PlannedSessionServing & PlannedSessionLinking & PlannedSessionMutating

/// The steel app: Jour and Semaine on one track, the bar under them. What has no steel page yet opens
/// in its shipped look, over the page that asked.
struct SteelShell<Shipped: View>: View {
    /// The shipped page of a tab.
    @ViewBuilder let shipped: (ShellTab) -> Shipped
    let trips: any CoachMemoryServing
    let tokenProvider: () async throws -> String

    @State private var day: SteelDayStore
    @State private var plan: PlanStore
    @State private var weeks: SteelWeeksStore
    @State private var editor: PlanEditor
    @State private var offer: SteelWeekOffer
    @State private var generation: PlanGenerationStore
    /// Nil on a made-up day: there is nothing to pull.
    @State private var sync: ProviderSyncStore?
    private let appleHealth: AppleHealthSource?
    @State private var fold = SteelFold()
    @State private var travels: [CoachMemoryEntry] = []
    @State private var page: ShippedPage?
    @State private var sheet: Sheet?

    @Environment(ShellRouter.self) private var router
    @Environment(CoachInboxStore.self) private var inbox: CoachInboxStore?
    @Environment(LaunchCurtain.self) private var launchCurtain: LaunchCurtain?
    @Environment(GuidedWorkoutDock.self) private var workout: GuidedWorkoutDock?
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let sharpit: any SteelDayServing
    private let modelContext: ModelContext?
    private let activities: any ActivityServing
    private let linker: any PlannedSessionLinking

    /// A shipped page over the steel: a whole tab, or the page of one measure.
    private enum ShippedPage: Identifiable, Hashable {
        case tab(ShellTab)
        case gauge(SteelGauge.Kind)

        var id: Self { self }
    }

    private enum Sheet: Identifiable {
        case session(PlanSelection)
        case activity(String)
        case trips, newSession, adapter, generator, status

        var id: String {
            switch self {
            case .session(let selection): selection.id
            case .activity(let id): "activity-\(id)"
            case .trips: "trips"
            case .newSession: "new"
            case .adapter: "adapter"
            case .generator: "generator"
            case .status: "status"
            }
        }
    }

    init(
        sharpit: any SteelDayServing, sessions: any SteelPlanServing, activities: any ActivityServing,
        status: any ActivityStatusServing, wellness: any WellnessServing, trips: any CoachMemoryServing,
        syncing: (any SyncServing)? = nil, appleHealth: AppleHealthSource? = nil,
        tokenProvider: @escaping () async throws -> String, modelContext: ModelContext?,
        @ViewBuilder shipped: @escaping (ShellTab) -> Shipped
    ) {
        self.shipped = shipped
        self.trips = trips
        self.tokenProvider = tokenProvider
        self.sharpit = sharpit
        self.modelContext = modelContext
        self.appleHealth = appleHealth
        _sync = State(initialValue: syncing.map { ProviderSyncStore(client: $0, tokenProvider: tokenProvider) })
        self.activities = activities
        linker = sessions
        let plan = PlanStore(client: sessions, activityClient: activities, tokenProvider: tokenProvider)
        _plan = State(initialValue: plan)
        _editor = State(initialValue: PlanEditor(mutator: sessions, tokenProvider: tokenProvider, plan: plan))
        _weeks = State(initialValue: SteelWeeksStore(sessions: sessions, activities: activities, tokenProvider: tokenProvider))
        _offer = State(initialValue: SteelWeekOffer(adjustment: PlanAdjustmentStore(tokenProvider: tokenProvider)))
        _generation = State(initialValue: PlanGenerationStore(tokenProvider: tokenProvider))
        _day = State(initialValue: SteelDayStore(
            today: sharpit, signals: sharpit, nutrition: sharpit, status: status, wellness: wellness,
            tokenProvider: tokenProvider, modelContext: modelContext
        ))
    }

    var body: some View {
        SteelFoldHost(fold: fold) {
            SteelDayPage(store: day, plan: plan, fold: fold, open: open)
        } week: {
            SteelWeekPage(plan: plan, weeks: weeks, editor: editor, offer: offer, trips: travels, fold: fold, open: open)
        }
        .ignoresSafeArea()
        .overlay(alignment: .bottom) {
            VStack(spacing: 10) {
                resume
                bar
            }
            .padding(.bottom, 4)
        }
        .steelPage()
        .fullScreenCover(item: $page, onDismiss: returned) { page in
            content(of: page)
                .overlay(alignment: .topLeading) { closePage }
        }
        .sheet(item: $sheet) { content(of: $0) }
        .task { await start() }
        .onAppear(perform: connect)
        .onChange(of: reduceMotion, initial: true) { _, isReduced in fold.reduceMotion = isReduced }
        .onChange(of: riders, initial: true) { _, riders in fold.riders = riders }
        .onChange(of: router.selectedTab, initial: true) { _, tab in follow(tab) }
        .onChange(of: shippedRequest, initial: true) { _, tab in if let tab { page = .tab(tab) } }
        .onChange(of: router.calendarRevision) { Task { await readAgain() } }
        .onChange(of: router.checkInRevision) { Task { await day.load(force: true) } }
        .onChange(of: plan.selectedOffset) { Task { await plan.loadAroundSelection() } }
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active else { return }
            Task {
                await day.load()
                await pull()
            }
        }
        .sharpitSyncToast(sync)
    }

    // MARK: - Bar

    /// While something waits for a yes, the three times make room for it.
    @ViewBuilder
    private var bar: some View {
        let isAsking = offer.isWaiting && fold.side == .week
        ZStack {
            SteelTimeBar(fold: fold, unread: inbox?.unreadCount ?? 0, pick: pick, openBody: { show(.body) }, openCoach: { show(.coach) })
                .opacity(isAsking ? 0 : 1)
                .allowsHitTesting(!isAsking)
                .accessibilityHidden(isAsking)
            HStack(spacing: 10) {
                Button("Annuler") { withAnimation(.smooth) { offer.cancel() } }.buttonStyle(.steelCold).frame(width: 128)
                Button(offer.keptCount == 0 ? "Ne rien changer" : "Appliquer") { Task { await offer.apply() } }
                    .buttonStyle(.steelTempered)
                    .disabled(offer.isApplying)
            }
            .frame(width: 362)
            .opacity(isAsking ? 1 : 0)
            .allowsHitTesting(isAsking)
            .accessibilityHidden(!isAsking)
        }
        .animation(.smooth(duration: 0.35), value: isAsking)
    }

    /// A strength session put aside, one touch away.
    @ViewBuilder
    private var resume: some View {
        if let workout, workout.isMinimized, workout.active != nil {
            GlassWord(String(localized: "Reprendre ta séance"), size: 17) { workout.expand() }
        }
    }

    private func pick(_ time: SteelTimeBar.Time) {
        switch time {
        case .day: fold.go(to: .day)
        case .week: fold.go(to: .week)
        // Saison is the fourth lot: until then, what was done.
        case .season: show(.activity)
        }
    }

    // MARK: - Opening

    private func open(_ opening: SteelOpening) {
        switch opening {
        case .session(let id): openSession(id)
        case .gauge(let kind): page = .gauge(kind)
        case .day: fold.go(to: .day)
        case .week:
            plan.goToToday()
            fold.go(to: .week)
        case .sources: router.openSettings(on: .sources)
        case .status: sheet = .status
        case .race, .goals:
            router.isShowingGoals = true
        case .trips: sheet = .trips
        case .newSession: sheet = .newSession
        case .generator: sheet = .generator
        case .review: router.isShowingWeeklyReview = true
        case .adapter(let focus):
            offer.cancel()
            offer.adjustment.reset()
            offer.adjustment.focus = focus
            sheet = .adapter
        case .feelingSaved: router.noteMorningCheckIn()
        case .planChanged: router.noteCalendarChanged()
        }
    }

    private func openSession(_ id: String) {
        let known = SteelWeeksStore.offsets + [plan.selectedOffset, 2]
        for offset in Set(known) {
            guard case .loaded(let entries) = plan.phase(forOffset: offset), let entry = entries.first(where: { $0.id == id }) else { continue }
            if let selection = entry.selection {
                sheet = .session(selection)
            } else if case .executed(let done) = entry {
                sheet = .activity(done.activity.id)
            }
            return
        }
    }


    private func show(_ tab: ShellTab) { page = .tab(tab) }

    /// Links, notifications and buttons elsewhere still speak in tabs.
    private func follow(_ tab: ShellTab) {
        switch tab {
        case .today: if page == nil { fold.go(to: .day) }
        case .plan: if page == nil { fold.go(to: .week) }
        case .coach, .activity, .body: show(tab)
        }
    }

    /// A page asked for that only the shipped tab knows how to open.
    private var shippedRequest: ShellTab? {
        if router.pendingJournal { return .today }
        if let asked = router.pendingTodayPage, asked != .overview { return .today }
        let isForPlan = router.isShowingWeeklyReview || router.isShowingGoals || router.isShowingPlanGenerator
            || router.pendingAdaptFocus != nil || router.pendingCatchUp != nil || router.pendingTravelConflict != nil
            || router.pendingPlannedSessionId != nil
        return isForPlan ? .plan : nil
    }

    /// Back on the steel, on the time the athlete left.
    private func returned() {
        router.isShowingWeeklyReview = false
        router.isShowingGoals = false
        router.isShowingPlanGenerator = false
        router.select(fold.side == .week ? .plan : .today)
        Task { await day.load() }
    }

    private var closePage: some View {
        Button { page = nil } label: {
            Image(systemName: "chevron.down").font(.system(size: 17, weight: .semibold)).frame(width: 44, height: 44).contentShape(.circle)
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.interactive(), in: .circle)
        .padding(.leading, 16)
        .accessibilityLabel("Fermer")
    }

    @ViewBuilder
    private func content(of page: ShippedPage) -> some View {
        let shownDay = TrainingDayId.date(day.today.dayId) ?? .now
        switch page {
        case .tab(let tab): shipped(tab)
        case .gauge(let kind):
            NavigationStack {
                switch kind {
                case .sleep: SleepView(client: sharpit, tokenProvider: tokenProvider, day: shownDay)
                case .recovery: RecoveryView(client: sharpit, tokenProvider: tokenProvider, day: shownDay)
                case .fuel: NutritionView(client: sharpit, tokenProvider: tokenProvider, day: shownDay, modelContext: modelContext)
                case .effort: EffortView(client: sharpit, tokenProvider: tokenProvider)
                }
            }
        }
    }

    @ViewBuilder
    private func content(of sheet: Sheet) -> some View {
        switch sheet {
        case .session(.session(let session)):
            PlannedSessionDrawer(
                preview: PlannedSessionPreview(session: session, isExpertReading: false),
                linking: linking(on: session.date),
                editing: SessionEditingContext(
                    session: session, editor: editor, onSaved: { self.sheet = .session(.session($0)) }, onDeleted: { self.sheet = nil }
                ),
                watch: nil,
                guidedFinish: guidedFinish
            ) { discuss($0) }
        case .session(.brick(let brick)):
            BrickSessionDrawer(
                brick: PlannedBrickPreview(brick: brick, isExpertReading: false), linking: linking(on: brick.date), guidedFinish: guidedFinish
            ) { discuss($0) }
        case .session(.doneBrick(let brick)):
            DoneBrickDrawer(brick: DoneBrickPreview(planned: brick), tokenProvider: tokenProvider)
        case .activity(let id):
            NavigationStack { ActivityDetailView(activity: id, client: activities, tokenProvider: tokenProvider) }
        case .trips:
            NavigationStack {
                PlanTripsView(client: trips, tokenProvider: tokenProvider)
                    .toolbar { ToolbarItem(placement: .cancellationAction) { Button("OK") { self.sheet = nil } } }
            }
            .onDisappear { Task { await loadTrips() } }
        case .newSession:
            PlannedSessionCreateSheet(editor: editor, day: plan.isCurrentWeek ? .now : plan.weekStart)
        case .adapter:
            PlanAdapterSheet(store: offer.adjustment) { router.noteCalendarChanged() }
        case .generator:
            PlanGeneratorSheet(store: generation) { router.noteCalendarChanged() }
        case .status:
            ActivityStatusDrawer(store: day.status)
        }
    }

    private func discuss(_ context: CoachDiscussContext) {
        sheet = nil
        router.discussWithCoach(about: context)
    }

    private func linking(on date: Date) -> SessionLinkContext {
        SessionLinkContext(referenceDate: date, activities: activities, linker: linker, tokenProvider: tokenProvider) {
            sheet = nil
            router.noteActivitiesChanged()
        }
    }

    private var guidedFinish: GuidedStrengthFinishContext? {
        (activities as? any ActivityMutating).map { mutator in
            GuidedStrengthFinishContext(client: mutator, linker: linker, tokenProvider: tokenProvider) { _ in
                sheet = nil
                router.noteActivitiesChanged()
            }
        }
    }

    // MARK: - Reading

    private func start() async {
        async let read: Void = day.load()
        async let week: Void = plan.loadAroundSelection()
        async let nine: Void = weeks.load(weekStart: plan.weekStart(forOffset:))
        async let away: Void = loadTrips()
        _ = await (read, week)
        launchCurtain?.markReady()
        _ = await (nine, away)
        await pull()
    }

    /// Fetches what the watch, the scale and Apple Health hold since the last time, then reads again:
    /// the shipped Résumé does it, and nothing else in the app would.
    private func pull() async {
        // Apple Health first: it is on the phone and answers in seconds.
        if let appleHealth, await appleHealth.send(token: tokenProvider) { await readAgain() }
        if let sync, await sync.syncIfStale() { await readAgain() }
    }

    private func readAgain() async {
        async let read: Void = day.load(force: true)
        async let week: Void = plan.reload()
        async let nine: Void = weeks.load(weekStart: plan.weekStart(forOffset:))
        _ = await (read, week, nine)
    }

    private func loadTrips() async {
        guard let token = try? await tokenProvider(), let snapshot = try? await trips.snapshot(token: token) else { return }
        travels = snapshot.entries.filter { $0.type == .travel }
    }

    private func connect() {
        let router = router
        editor.onChanged = { router.noteCalendarChanged() }
        offer.onApplied = { router.noteCalendarChanged() }
        offer.onQuestion = { sheet = .adapter }
    }

    /// This week's balls: today's go from their hour on the ring to their day on the rail, the others
    /// come up where they belong.
    private var riders: [SteelFold.Rider] {
        guard case .loaded(let entries) = plan.phase(forOffset: plan.selectedOffset) else { return [] }
        let sessions = SteelSessionReading.sessions(from: entries)
        let facts = day.facts(sessions: sessions)
        let today = plan.isCurrentWeek ? SteelSessionReading.weekday(.now, .current) : -1
        return sessions
            .sorted { ($0.day == today ? 0 : 1, $0.day) < ($1.day == today ? 0 : 1, $1.day) }
            .map { session in
                .init(
                    look: session.look, day: session.day, aside: SteelWeekReading.aside(session, among: sessions),
                    share: session.day == today ? session.hour.map(facts.share(of:)) : nil
                )
            }
    }
}
