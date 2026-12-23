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

/// The steel app: Jour and Semaine on one track, Saison beside them, the bar under all three, a session
/// grown out of any. What
/// has no steel page yet opens in its shipped look, over the page that asked.
struct SteelShell<Shipped: View>: View {
    /// The shipped page of a tab.
    @ViewBuilder let shipped: (ShellTab) -> Shipped
    let tokenProvider: () async throws -> String

    @State private var day: SteelDayStore
    @State private var plan: PlanStore
    @State private var weeks: SteelWeeksStore
    @State private var season: SteelSeasonStore
    @State private var bodily: SteelBodyStore
    @State private var coach: SteelCoachStore
    @State private var me: SteelMeStore
    /// What waits for the page to leave before it opens.
    @State private var afterwards: (() -> Void)?
    @Namespace private var doors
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
    @State private var page: ShippedPage?
    @State private var sheet: Sheet?

    @Environment(ShellRouter.self) private var router
    @Environment(CoachInboxStore.self) private var inbox: CoachInboxStore?
    @Environment(SharpitToastCenter.self) private var toasts: SharpitToastCenter?
    @Environment(LaunchCurtain.self) private var launchCurtain: LaunchCurtain?
    @Environment(GuidedWorkoutDock.self) private var workout: GuidedWorkoutDock?
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.features) private var features
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let sharpit: any SteelDayServing
    private let modelContext: ModelContext?
    private let activities: any ActivityServing
    private let linker: any PlannedSessionLinking
    private let reviews: any WeeklyReviewServing
    private let wellness: any WellnessServing

    /// A shipped page over the steel: a whole tab, or the page of one measure.
    private enum ShippedPage: Identifiable, Hashable {
        case tab(ShellTab)
        case gauge(SteelGauge.Kind)
        case newSession, review, body, journal, zones, morning, coach, trips, memory
        case me(SettingsRoute?)
        case fuel(SteelFoodPage.Leaf?)

        var id: Self { self }

        /// What it grows out of, in the bar or under the day.
        var door: String {
            switch self {
            case .body: "body"
            case .coach: "coach"
            case .gauge(let kind): "gauge-\(kind.rawValue)"
            default: "none"
            }
        }

        /// A steel page brings its own way back.
        var isShipped: Bool {
            switch self {
            case .tab: true
            default: false
            }
        }
    }

    private enum Opened: Equatable {
        case planned(V1PlannedSessionItem)
        case brick(PlanBrick)
        case doneBrick(PlanDoneBrick)
        case done(SteelDoneStore)

        var id: String {
            switch self {
            case .planned(let item): "planned-\(item.id)"
            case .brick(let brick): "brick-\(brick.id)"
            case .doneBrick(let brick): "doneBrick-\(brick.id)"
            case .done(let store): "done-\(store.id)"
            }
        }

        static func == (left: Opened, right: Opened) -> Bool { left.id == right.id }
    }

    private enum Sheet: Identifiable {
        case adapter, generator, status

        var id: Self { self }
    }

    init(
        sharpit: any SteelDayServing, sessions: any SteelPlanServing, activities: any ActivityServing,
        status: any ActivityStatusServing, wellness: any WellnessServing, trips: any CoachMemoryServing,
        goals: any GoalServing = GoalClient(), trainingPlans: any TrainingPlanServing = TrainingPlanClient(),
        records: any RecordsServing = RecordsClient(), reviews: any WeeklyReviewServing = WeeklyReviewClient(),
        body: SteelBodyServices? = nil, coach: SteelCoachServices = SteelCoachServices(), me: SteelMeServices, syncing: (any SyncServing)? = nil, appleHealth: AppleHealthSource? = nil,
        tokenProvider: @escaping () async throws -> String, modelContext: ModelContext?,
        @ViewBuilder shipped: @escaping (ShellTab) -> Shipped
    ) {
        self.shipped = shipped
        self.tokenProvider = tokenProvider
        self.sharpit = sharpit
        self.modelContext = modelContext
        self.appleHealth = appleHealth
        _sync = State(initialValue: syncing.map { ProviderSyncStore(client: $0, tokenProvider: tokenProvider) })
        self.activities = activities
        self.reviews = reviews
        self.wellness = wellness
        linker = sessions
        let plan = PlanStore(client: sessions, activityClient: activities, tokenProvider: tokenProvider)
        _plan = State(initialValue: plan)
        let editor = PlanEditor(mutator: sessions, tokenProvider: tokenProvider, plan: plan)
        _editor = State(initialValue: editor)
        let desk = SteelSessionDesk(editor: editor, sessions: sessions, activities: activities, tokenProvider: tokenProvider) {
            guard let syncing else { return false }
            return try await syncing.syncStatus(token: try await tokenProvider()).providers.contains { $0.key == DisconnectableSource.garmin.statusKey }
        }
        _desk = State(initialValue: desk)
        _season = State(initialValue: SteelSeasonStore(
            goals: GoalStore(client: goals, plannedSessionClient: sessions, activityClient: activities, tokenProvider: tokenProvider),
            records: RecordsStore(client: records, tokenProvider: tokenProvider), plans: trainingPlans, desk: desk, modelContext: modelContext
        ))
        _coach = State(initialValue: SteelCoachStore(
            services: coach, memory: trips, sessions: sessions, activities: activities, tokenProvider: tokenProvider, modelContext: modelContext
        ))
        _me = State(initialValue: SteelMeStore(services: me, tokenProvider: tokenProvider, modelContext: modelContext))
        _weeks = State(initialValue: SteelWeeksStore(sessions: sessions, activities: activities, tokenProvider: tokenProvider))
        _offer = State(initialValue: SteelWeekOffer(adjustment: PlanAdjustmentStore(tokenProvider: tokenProvider)))
        _generation = State(initialValue: PlanGenerationStore(tokenProvider: tokenProvider))
        let day = SteelDayStore(
            today: sharpit, signals: sharpit, nutrition: sharpit, status: status, wellness: wellness,
            tokenProvider: tokenProvider, modelContext: modelContext
        )
        _day = State(initialValue: day)
        _bodily = State(initialValue: SteelBodyStore(
            day: day, services: body ?? SteelBodyServices(
                recovery: sharpit, today: sharpit, adaptation: sharpit as? any AdaptationServing, nutrition: sharpit, wellness: wellness, dataDays: sharpit as? any DataDaysServing
            ),
            tokenProvider: tokenProvider, modelContext: modelContext
        ))
    }

    var body: some View {
        SteelFoldHost(fold: fold) {
            SteelDayPage(store: day, plan: plan, fold: fold, recordings: desk.recordings, doors: doors, open: open)
        } week: {
            SteelWeekPage(plan: plan, weeks: weeks, editor: editor, offer: offer, trips: coach.memory.entries.filter { $0.type == .travel }, fold: fold, open: open)
        } season: {
            SteelSeasonPage(store: season, usualDay: usualDay, open: open)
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
                .navigationTransition(.zoom(sourceID: page.door, in: doors))
                .overlay(alignment: .topLeading) { if page.isShipped { closePage } }
                // A write refused for good is said over the page too, not under it.
                .overlay(alignment: .top) { if let toasts { SharpitToastHost(center: toasts) } }
                .environment(\.steelRacePlace, racePlace)
        }
        .sheet(item: $sheet) { content(of: $0) }
        .task { await start() }
        .onAppear(perform: connect)
        .onChange(of: reduceMotion, initial: true) { _, isReduced in (fold.reduceMotion, flight.reduceMotion) = (isReduced, isReduced) }
        .onChange(of: riders, initial: true) { _, riders in fold.riders = riders }
        .onChange(of: router.selectedTab, initial: true) { _, tab in follow(tab) }
        .onChange(of: askedSession, initial: true) { _, id in if let id { followPlanned(id) } }
        .onChange(of: router.isShowingGoals, initial: true) { _, isAsked in if isAsked { showSeason() } }
        .onChange(of: router.isShowingSettings, initial: true) { _, isAsked in
            guard isAsked else { return }
            router.isShowingSettings = false
            open(.settings(router.settingsRoute))
        }
        .onChange(of: router.isShowingWeeklyReview, initial: true) { _, isAsked in if isAsked { page = .review } }
        .onChange(of: router.pendingTodayPage, initial: true) { _, asked in
            guard let asked, asked != .overview else { return }
            router.pendingTodayPage = nil
            let meal = FoodLogMeal.suggested(at: .now)
            page = switch asked {
            case .overview, .sleep: .gauge(.sleep)
            case .nutrition: .fuel(nil)
            case .foodScan: .fuel(BarcodeScannerView.isSupported ? .scan(meal) : .add(meal))
            case .foodDescribe(let words): .fuel(.tell(meal, words))
            }
        }
        .onChange(of: router.pendingJournal, initial: true) { _, isAsked in
            guard isAsked else { return }
            router.pendingJournal = false
            page = .journal
        }
        .onChange(of: shippedRequest, initial: true) { _, tab in if let tab { page = .tab(tab) } }
        .onChange(of: router.calendarRevision) { Task { await readAgain() } }
        .onChange(of: router.checkInRevision) { Task { await day.load(force: true) } }
        .onChange(of: plan.selectedOffset) { Task { await plan.loadAroundSelection() } }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background {
                CoachReplyLiveActivityController.shared.startIfNeeded(
                    conversationId: coach.talk.conversationId ?? "", question: coach.talk.messages.last { $0.role == .user }?.text, isReplying: coach.talk.isReplying
                )
            }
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
            SteelTimeBar(fold: fold, doors: doors, unread: inbox?.unreadCount ?? 0, pick: pick, openBody: { page = .body }, openCoach: { openCoach() })
                .opacity(isAsking ? 0 : 1)
                .allowsHitTesting(!isAsking)
                .accessibilityHidden(isAsking)
            // Only there while it asks: hidden, it still stood over the coach for VoiceOver.
            if isAsking {
                HStack(spacing: 10) {
                    Button("Annuler") { withAnimation(.smooth) { offer.cancel() } }.buttonStyle(.steelCold).frame(width: 128)
                    Button(offer.keptCount == 0 ? "Ne rien changer" : "Appliquer") { Task { await offer.apply() } }
                        .buttonStyle(.steelTempered)
                        .disabled(offer.isApplying)
                }
                .frame(width: 362)
                .transition(.opacity)
            }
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
        case .season: fold.go(to: .season)
        }
    }

    // MARK: - Opening

    private func open(_ opening: SteelOpening) {
        switch opening {
        case .session(let id): openSession(id)
        case .activity(let id): openActivity(id)
        case .discuss(let context): discuss(context)
        case .sessionDone: router.noteActivitiesChanged()
        case .gauge(let kind):
            if kind == .fuel { bodily.settle(.fuel) }
            page = .gauge(kind)
        case .day: fold.go(to: .day)
        case .week:
            plan.goToToday()
            fold.go(to: .week)
        case .sources: leave { page = .me(.sources) }
        case .settings(let route):
            switch route {
            case .goals: leave { showSeason() }
            case .coachMemory: open(.memory)
            case .ownFoods: open(.ownFoods)
            // Answered on « Toi » itself.
            case .density, .language: leave { page = .me(nil) }
            default: leave { page = .me(route) }
            }
        case .memory: leave { page = .memory }
        case .ownFoods: leave { page = .fuel(.add(FoodLogMeal.suggested(at: .now))) }
        case .coach: leave { openCoach() }
        case .plan(let day):
            leave {
                plan.selectedOffset = plan.offset(forWeekContaining: day)
                fold.go(to: .week)
            }
        case .notification(let destination): leave { router.open(destination) }
        case .journal:
            bodily.settle(.journal)
            leave { page = .journal }
        case .zones: leave { page = .zones }
        case .morning: page = .morning
        case .status: sheet = .status
        case .race: showSeason(season.goals.nextRace.map { .goal($0.id) })
        case .goals: leave { showSeason() }
        case .trips: leave { page = .trips }
        case .newSession: page = .newSession
        case .generator: sheet = .generator
        case .review: page = .review
        case .adapter(let focus):
            offer.cancel()
            offer.adjustment.reset()
            offer.adjustment.focus = focus
            // Asked from a page of the season: it leaves before the sheet comes.
            season.leaf = nil
            sheet = .adapter
        case .feelingSaved: router.noteMorningCheckIn()
        case .planChanged: router.noteCalendarChanged()
        }
    }

    private func openSession(_ id: String) {
        guard let entry = entry(id) else { return }
        switch entry {
        case .planned(let item), .missed(let item):
            grow(.planned(item), from: id)
        case .brick(let brick): grow(.brick(brick), from: id)
        case .doneBrick(let brick): grow(.doneBrick(brick), from: id)
        case .executed(let done): grow(.done(doneStore(done.activity.id)), from: id)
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
        let parts: Set<SteelFlight.Part> = switch page {
        case .done: [.sign, .map, .line]
        case .doneBrick: [.sign, .name]
        default: [.when, .sign, .name, .line]
        }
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
        let back = opened.count > 1 ? String(localized: "La séance") : SteelTimeBar.Time.allCases[fold.side.rawValue].name
        let usual = usualDay
        switch top {
        case .planned(let item):
            SteelPlannedPage(
                desk: desk, item: planned(item.id) ?? item, taken: taken, usualDay: usual, back: back, flight: flight, close: closeSession, finish: { followed }, open: open
            )
        case .brick(let brick):
            SteelBrickPage(desk: desk, brick: brick, usualDay: usual, back: back, flight: flight, close: closeSession, open: open)
        case .doneBrick(let brick):
            SteelBrickDonePage(
                desk: desk, brick: DoneBrickPreview(planned: brick), sports: brick.legs.map { $0.activity?.type ?? $0.session.activityType }, usualDay: usual,
                small: SteelWords.date(brick.date), back: back, flight: flight, close: closeSession, open: open
            )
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

    private func openCoach() {
        // A meal the coach adds goes in today, whatever day the meals were left on.
        bodily.settle(.fuel)
        Task { await bodily.zones.load() }
        page = .coach
    }

    /// What the coach may open on: today's next session, the night, a pain going down.
    private var coachFacts: SteelCoachFacts {
        let hour = SteelSessionReading.hour(of: .now, .current)
        let today: [SteelSession] = if case .loaded(let entries) = plan.phase(forOffset: 0) {
            SteelSessionReading.sessions(from: entries).filter { $0.day == SteelSessionReading.weekday(.now, .current) }
        } else { [] }
        let next = today.filter { $0.state == .ahead && $0.plannedId != nil }.min { ($0.hour ?? 24) < ($1.hour ?? 24) }
        let pain = (bodily.zones.zones?.openPains ?? []).first { zone in
            // An old recovery is no news.
            zone.readings.count > 2 && (zone.readings.last?.date).map { Date.now.timeIntervalSince($0) < 14 * 86_400 } == true
        }
        return SteelCoachFacts(
            hour: hour, pain: pain.map { .init(name: $0.title, levels: $0.readings.compactMap { $0.severity.map(Double.init) }, since: $0.readings.first?.date) },
            nightMinutes: day.sleep?.durationMin, nightTarget: day.sleep?.targetMin,
            session: next.flatMap { session in session.plannedId.map { .init(id: $0, name: session.name, hour: session.hour) } }, talksFood: features?.isOn(.nutrition) ?? true
        )
    }

    /// The next race's town, for the page that sells Pro.
    private var racePlace: String? {
        season.goals.nextRace?.location.flatMap { $0.isEmpty ? nil : $0 }
    }

    private var usualDay: Double? { day.effort?.cardioLoad.map(\.ctl) }

    /// The tab the rest of the app knows the time shown by.
    private var shownTab: ShellTab {
        switch fold.side {
        case .day: .today
        case .week: .plan
        case .season: .activity
        }
    }

    private func showSeason(_ leaf: SteelSeasonLeaf? = nil) {
        router.isShowingGoals = false
        page = nil
        fold.go(to: .season)
        season.leaf = leaf
    }

    /// Links, notifications and buttons elsewhere still speak in tabs.
    private func follow(_ tab: ShellTab) {
        switch tab {
        case .today: if page == nil { fold.go(to: .day) }
        case .plan: if page == nil { fold.go(to: .week) }
        case .activity:
            guard let id = router.pendingActivityId else {
                if page == nil { fold.go(to: .season) }
                return
            }
            // A notification speaks of one session: its page opens over the times.
            router.pendingActivityId = nil
            router.select(shownTab)
            openActivity(id)
        case .coach: openCoach()
        case .body: page = .body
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
        let isForPlan = router.isShowingPlanGenerator || router.pendingAdaptFocus != nil || router.pendingCatchUp != nil || router.pendingTravelConflict != nil
            || (router.pendingPlannedSessionId != nil && askedSession == nil && !isReadingWeek)
        return isForPlan ? .plan : nil
    }

    /// Back on the steel, on the time the athlete left.
    private func returned() {
        if let next = afterwards {
            afterwards = nil
            return next()
        }
        router.isShowingWeeklyReview = false
        router.isShowingPlanGenerator = false
        router.select(shownTab)
        Task { await day.load() }
    }

    /// Opens something else once the page over the steel has gone, whatever was open over it.
    private func leave(for next: @escaping () -> Void) {
        guard page != nil else { return next() }
        afterwards = next
        bodily.leaf = nil
        page = nil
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
        switch page {
        case .tab(let tab): shipped(tab)
        case .newSession:
            SteelNewSessionPage(
                desk: desk, day: plan.isCurrentWeek ? .now : plan.weekStart, weekMinutes: { weeks.totals[plan.offset(forWeekContaining: $0)]?.totalMinutes },
                onAdded: { router.noteActivitiesChanged() },
                start: workout.flatMap { workout in
                    followed.map { finish in { session in
                        self.page = nil
                        workout.start(session, finish: finish)
                    } }
                }
            )
        case .review:
            SteelReviewPage(store: WeeklyReviewStore(client: reviews, tokenProvider: tokenProvider), activities: season.goals.activities) { sheet = .generator }
        case .body: SteelBodyPage(store: bodily, open: open, me: me)
        case .coach:
            SteelCoachPage(
                store: coach, facts: coachFacts, food: bodily.food, pains: bodily.zones.zones?.openPains ?? [], back: SteelTimeBar.Time.allCases[fold.side.rawValue].name, open: open
            )
        case .memory: SteelMemoryPage(store: coach, pains: bodily.zones.zones?.openPains ?? [], openZones: { open(.zones) })
        case .me(let route):
            let back = SteelTimeBar.Time.allCases[fold.side.rawValue].name
            if let route { SteelMeLeafPage(store: me, route: route, back: back, open: open) } else { SteelMePage(store: me, back: back, open: open) }
        case .trips: SteelTripsPage(memory: coach.memory, back: String(localized: "Semaine"))
        case .gauge(let kind):
            let back = String(localized: "Jour")
            switch kind {
            case .sleep: SteelBodyLeafPage(store: bodily, leaf: .sleep, back: back, open: open)
            case .recovery: SteelBodyLeafPage(store: bodily, leaf: .recovery, back: back, open: open)
            case .effort: SteelBodyLeafPage(store: bodily, leaf: .effort, back: back, open: open)
            case .fuel: SteelBodyLeafPage(store: bodily, leaf: .fuel, back: back, open: open)
            }
        case .fuel(let start): SteelFoodPage(store: bodily.food, journal: bodily.journal, back: String(localized: "Jour"), open: open, start: start)
        case .journal: SteelBodyLeafPage(store: bodily, leaf: .journal, back: String(localized: "Jour"), open: open)
        case .zones: SteelBodyLeafPage(store: bodily, leaf: .zones, back: String(localized: "Jour"), open: open)
        case .morning:
            SteelMorningPage(store: MorningWellnessStore(client: wellness, tokenProvider: tokenProvider) { router.noteMorningCheckIn() }, back: String(localized: "Jour"), open: { next in leave { open(next) } }) { day.said() }
        }
    }

    @ViewBuilder
    private func content(of sheet: Sheet) -> some View {
        switch sheet {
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
        page = nil
        season.leaf = nil
        opened = []
        flight.close {}
        router.discussWithCoach(about: context)
    }

    /// A session followed on steel closes what it was started from, and shows what was done.
    private var followed: GuidedStrengthFinishContext? {
        (activities as? any ActivityMutating).map { mutator in
            GuidedStrengthFinishContext(client: mutator, linker: linker, tokenProvider: tokenProvider) { id in
                router.noteActivitiesChanged()
                opened = [.done(doneStore(id))]
                flight.stay()
            }
        }
    }

    // MARK: - Reading

    private func start() async {
        async let read: Void = day.load()
        async let week: Void = plan.loadAroundSelection()
        async let nine: Void = weeks.load(weekStart: plan.weekStart(forOffset:))
        async let away: Void = coach.memory.load()
        _ = await (read, week)
        launchCurtain?.markReady()
        _ = await (nine, away)
        await season.load()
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
        async let year: Void = season.load()
        _ = await (read, week, nine, year)
    }

    private func connect() {
        let router = router, coach = coach
        coach.planned = { planned($0) }
        coach.talk.onCalendarChanged = { router.noteCalendarChanged() }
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
