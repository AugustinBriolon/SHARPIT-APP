import SwiftData
import SwiftUI

/// Whether this iPhone shows the steel design. Debug builds only, until it is released
/// (`docs/adr/0085`).
enum SteelPreview {
    static let key = "sharpit.steelPreview"
    /// On until turned off: a Debug build is there to judge the steel design.
    static let isOnAtFirst = true
}

/// What the shell reads a day from.
typealias SteelDayServing = TodayServing & SleepServing & RecoveryServing & EffortServing & NutritionServing
typealias SteelPlanServing = PlannedSessionServing & PlannedSessionLinking & PlannedSessionMutating

/// The steel app: Jour and Semaine on one track, the bar under them, a session grown out of either. What
/// has no steel page yet opens in its shipped look, over the page that asked.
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
    @State private var desk: SteelSessionDesk
    @State private var flight = SteelFlight()
    /// The session open over the times, and those it was opened from.
    @State private var opened: [Opened] = []
    /// A shipped sheet asked for from a page that has to leave first.
    @State private var next: Sheet?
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
        case newSession

        var id: Self { self }

        /// A steel page brings its own way back.
        var isShipped: Bool { self != .newSession }
    }

    private enum Opened: Equatable {
        case planned(V1PlannedSessionItem)
        case brick(PlanBrick)
        case done(SteelDoneStore)

        var id: String {
            switch self {
            case .planned(let item): "planned-\(item.id)"
            case .brick(let brick): "brick-\(brick.id)"
            case .done(let store): "done-\(store.id)"
            }
        }

        static func == (left: Opened, right: Opened) -> Bool { left.id == right.id }
    }

    private enum Sheet: Identifiable {
        case session(PlanSelection)
        case activity(String)
        case trips, newStrength, pastStrength, adapter, generator, status

        var id: String {
            switch self {
            case .session(let selection): selection.id
            case .activity(let id): "activity-\(id)"
            case .trips: "trips"
            case .newStrength: "new"
            case .pastStrength: "past"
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
        let editor = PlanEditor(mutator: sessions, tokenProvider: tokenProvider, plan: plan)
        _editor = State(initialValue: editor)
        _desk = State(initialValue: SteelSessionDesk(editor: editor, sessions: sessions, activities: activities, tokenProvider: tokenProvider) {
            guard let syncing else { return false }
            return try await syncing.syncStatus(token: try await tokenProvider()).providers.contains { $0.key == DisconnectableSource.garmin.statusKey }
        })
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
            SteelDayPage(store: day, plan: plan, fold: fold, recordings: desk.recordings, open: open)
        } week: {
            SteelWeekPage(plan: plan, weeks: weeks, editor: editor, offer: offer, trips: travels, fold: fold, open: open)
        }
        .ignoresSafeArea()
        .opacity(flight.ground)
        .allowsHitTesting(opened.isEmpty)
        .accessibilityHidden(!opened.isEmpty)
        .overlay(alignment: .bottom) {
            VStack(spacing: 10) {
                resume
                bar
            }
            .padding(.bottom, 4)
            .opacity(1 - flight.words)
            .allowsHitTesting(opened.isEmpty)
            .accessibilityHidden(!opened.isEmpty)
        }
        .overlay { if let top = opened.last { page(of: top).id(top.id).transition(opened.count > 1 ? .opacity : .identity) } }
        .environment(flight)
        .steelPage()
        .fullScreenCover(item: $page, onDismiss: returned) { page in
            content(of: page)
                .overlay(alignment: .topLeading) { if page.isShipped { closePage } }
        }
        .sheet(item: $sheet) { content(of: $0) }
        .task { await start() }
        .onAppear(perform: connect)
        .onChange(of: reduceMotion, initial: true) { _, isReduced in (fold.reduceMotion, flight.reduceMotion) = (isReduced, isReduced) }
        .onChange(of: riders, initial: true) { _, riders in fold.riders = riders }
        .onChange(of: router.selectedTab, initial: true) { _, tab in follow(tab) }
        .onChange(of: askedSession, initial: true) { _, id in if let id { followPlanned(id) } }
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
        case .activity(let id): openActivity(id)
        case .discuss(let context): discuss(context)
        case .sessionDone: router.noteActivitiesChanged()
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
        case .newSession: page = .newSession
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
        guard let entry = entry(id) else { return }
        switch entry {
        case .planned(let item), .missed(let item):
            // A strength session keeps its shipped page until its own lot.
            if item.activityType == .strength || PlannedSessionPreview(session: item).canFollowOnPhone {
                sheet = .session(.session(item))
            } else {
                grow(.planned(item), from: id)
            }
        case .brick(let brick): grow(.brick(brick), from: id)
        case .doneBrick(let brick): sheet = .session(.doneBrick(brick))
        case .executed(let done):
            if [.strength, .triathlon].contains(done.activity.type) { sheet = .activity(done.activity.id) } else { grow(.done(doneStore(done.activity.id)), from: id) }
        }
    }

    /// An entry of the weeks read, by its own id.
    private func entry(_ id: String) -> PlanEntry? {
        let known = Set(SteelWeeksStore.offsets + [plan.selectedOffset, 2])
        for offset in known {
            if case .loaded(let entries) = plan.phase(forOffset: offset), let entry = entries.first(where: { $0.id == id }) { return entry }
        }
        return nil
    }

    private func grow(_ page: Opened, from id: String) {
        guard opened.isEmpty else { return }
        opened = [page]
        let parts: Set<SteelFlight.Part> = if case .done = page { [.when, .ball, .map, .line] } else { [.when, .name, .length, .line, .ball] }
        flight.open(from: fold.side == .week ? .week : .day, id: id, taking: parts)
    }

    /// Opened from another session's page, or from outside the times: it comes over it, and gives it back.
    private func openActivity(_ id: String) {
        withAnimation(.easeOut(duration: 0.28)) {
            opened.append(.done(doneStore(id)))
            flight.stay()
        }
    }

    private func doneStore(_ id: String) -> SteelDoneStore {
        let store = SteelDoneStore(id: id, desk: desk)
        store.onChanged = { [router] in router.noteActivitiesChanged() }
        return store
    }

    private func closeSession() {
        guard opened.count > 1 else { return flight.close { opened = [] } }
        withAnimation(.easeOut(duration: 0.24)) { _ = opened.removeLast() }
    }

    @ViewBuilder
    private func page(of top: Opened) -> some View {
        let back = opened.count > 1 ? String(localized: "La séance") : fold.side == .week ? String(localized: "Semaine") : String(localized: "Jour")
        let usual = day.effort?.cardioLoad.map(\.ctl)
        switch top {
        case .planned(let item):
            SteelPlannedPage(
                desk: desk, item: planned(item.id) ?? item, taken: taken, usualDay: usual, back: back, flight: flight, close: closeSession, open: open
            )
        case .brick(let brick):
            SteelBrickPage(desk: desk, brick: brick, usualDay: usual, back: back, flight: flight, close: closeSession, open: open)
        case .done(let store):
            SteelDonePage(store: store, usualDay: usual, back: back, flight: flight, close: closeSession, open: open)
        }
    }

    /// The session as the plan now has it: it may have been moved, or read again, while its page is open.
    private func planned(_ id: String) -> V1PlannedSessionItem? {
        switch entry("planned-\(id)") ?? entry("missed-\(id)") {
        case .planned(let item), .missed(let item): item
        default: nil
        }
    }

    /// The days ahead that already hold something.
    private var taken: Set<Date> {
        let weeks = [0, 1].flatMap { offset -> [PlanEntry] in
            if case .loaded(let entries) = plan.phase(forOffset: offset) { entries } else { [] }
        }
        return Set(weeks.map { Calendar.current.startOfDay(for: $0.date) })
    }

    private func show(_ tab: ShellTab) { page = .tab(tab) }

    /// Links, notifications and buttons elsewhere still speak in tabs.
    private func follow(_ tab: ShellTab) {
        switch tab {
        case .today: if page == nil { fold.go(to: .day) }
        case .plan: if page == nil { fold.go(to: .week) }
        case .activity:
            guard let id = router.pendingActivityId else { return show(tab) }
            // A notification speaks of one session: its page opens over the times.
            router.pendingActivityId = nil
            router.select(fold.side == .week ? .plan : .today)
            Task { await openKnown(id) }
        case .coach, .body: show(tab)
        }
    }

    /// An activity known by its id alone: its sport says which page it has.
    private func openKnown(_ id: String) async {
        await desk.recordings.read(id)
        if let type = desk.recordings.known[id]?.detail.type, [.strength, .triathlon].contains(type) {
            sheet = .activity(id)
        } else {
            openActivity(id)
        }
    }

    /// A session to come asked for by a link, when the weeks read hold it.
    private func followPlanned(_ id: String) {
        router.pendingPlannedSessionId = nil
        openSession(id)
    }

    /// The row of the session a link asks for, once its week is read.
    private var askedSession: String? {
        router.pendingPlannedSessionId.flatMap { id in (entry("planned-\(id)") ?? entry("missed-\(id)"))?.id }
    }

    private var isReadingWeek: Bool { if case .loading = plan.phase(forOffset: 0) { true } else { false } }

    /// A page asked for that only the shipped tab knows how to open.
    private var shippedRequest: ShellTab? {
        if router.pendingJournal { return .today }
        if let asked = router.pendingTodayPage, asked != .overview { return .today }
        let isForPlan = router.isShowingWeeklyReview || router.isShowingGoals || router.isShowingPlanGenerator
            || router.pendingAdaptFocus != nil || router.pendingCatchUp != nil || router.pendingTravelConflict != nil
            || (router.pendingPlannedSessionId != nil && askedSession == nil && !isReadingWeek)
        return isForPlan ? .plan : nil
    }

    /// Back on the steel, on the time the athlete left.
    private func returned() {
        sheet = next
        next = nil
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
        case .newSession:
            SteelNewSessionPage(
                desk: desk, day: plan.isCurrentWeek ? .now : plan.weekStart, weekMinutes: { weeks.totals[plan.offset(forWeekContaining: $0)]?.totalMinutes },
                onAdded: { router.noteActivitiesChanged() }
            ) { isDone in
                next = isDone ? .pastStrength : .newStrength
                self.page = nil
            }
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
            // Strength and triathlons keep their shipped page until their lots.
            NavigationStack { ActivityDetailView(activity: id, client: activities, tokenProvider: tokenProvider) }
        case .trips:
            NavigationStack {
                PlanTripsView(client: trips, tokenProvider: tokenProvider)
                    .toolbar { ToolbarItem(placement: .cancellationAction) { Button("OK") { self.sheet = nil } } }
            }
            .onDisappear { Task { await loadTrips() } }
        case .newStrength:
            PlannedSessionCreateSheet(editor: editor, day: plan.isCurrentWeek ? .now : plan.weekStart)
        case .pastStrength:
            if let mutator = activities as? any ActivityMutating {
                ActivityFormSheet(mode: .create, draft: .new(), client: mutator, tokenProvider: tokenProvider) { _ in router.noteActivitiesChanged() }
            }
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
        opened = []
        flight.close {}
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
        await desk.readWatch()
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
