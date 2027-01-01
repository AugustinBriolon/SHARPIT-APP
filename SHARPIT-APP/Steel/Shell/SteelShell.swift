import SwiftData
import SwiftUI

/// What the shell reads a day from.
typealias SteelDayServing = TodayServing & SleepServing & RecoveryServing & EffortServing & NutritionServing
typealias SteelPlanServing = PlannedSessionServing & PlannedSessionLinking & PlannedSessionMutating

/// Makes the pages below once. The root view is read again at every change of tab, and each time it made
/// every store anew, reading the database on the way, only to throw them away.
struct SteelShell: View {
    private let make: () -> SteelPages

    init(
        sharpit: any SteelDayServing, sessions: any SteelPlanServing, activities: any ActivityServing,
        status: any ActivityStatusServing, wellness: any WellnessServing, trips: any CoachMemoryServing,
        goals: any GoalServing = GoalClient(), trainingPlans: any TrainingPlanServing = TrainingPlanClient(),
        records: any RecordsServing = RecordsClient(), reviews: any WeeklyReviewServing = WeeklyReviewClient(),
        body: SteelBodyServices? = nil, coach: SteelCoachServices = SteelCoachServices(), me: SteelMeServices, syncing: (any SyncServing)? = nil, appleHealth: AppleHealthSource? = nil,
        tokenProvider: @escaping () async throws -> String, modelContext: ModelContext?
    ) {
        make = {
            SteelPages(
                sharpit: sharpit, sessions: sessions, activities: activities, status: status, wellness: wellness, trips: trips,
                goals: goals, trainingPlans: trainingPlans, records: records, reviews: reviews, body: body, coach: coach,
                me: me, syncing: syncing, appleHealth: appleHealth, tokenProvider: tokenProvider, modelContext: modelContext
            )
        }
    }

    var body: some View { SteelOnce(make: make).equatable() }
}

private struct SteelOnce<Page: View>: View, Equatable {
    let make: () -> Page

    var body: some View { make() }

    nonisolated static func == (_: Self, _: Self) -> Bool { true }
}

/// The app: the system's own bar, which stays under every page. Jour, Semaine and Saison are the three
/// times, the body stands beside them, and the coach on a round button of its own. A page read is pushed in its tab, what is
/// written comes in a sheet.
private struct SteelPages: View {
    let tokenProvider: () async throws -> String

    @State private var day: SteelDayStore
    @State private var plan: PlanStore
    @State private var weeks: SteelWeeksStore
    @State private var season: SteelSeasonStore
    @State private var bodily: SteelBodyStore
    @State private var coach: SteelCoachStore
    @State private var spin = SteelCoachSpin()
    @State private var me: SteelMeStore
    @State private var editor: PlanEditor
    @State private var offer: SteelWeekOffer
    @State private var generation: PlanGenerationStore
    /// Read ahead and kept: made at each opening, the page read it all again.
    @State private var review: WeeklyReviewStore
    /// Nil on a made-up day: there is nothing to pull.
    @State private var sync: ProviderSyncStore?
    private let appleHealth: AppleHealthSource?
    @State private var desk: SteelSessionDesk
    /// What is open in each tab.
    @State private var paths: [ShellTab: [Route]] = [:]
    @State private var pushers = Dictionary(uniqueKeysWithValues: ShellTab.allCases.map { ($0, SteelPusher()) })
    @State private var subjects = SteelSubjects()
    @State private var sheet: Sheet?
    /// The coach is laid out once under the launch picture: built at the touch, its page held the bar still.
    @State private var isWarming = true
    /// The tab the coach was opened from.
    @State private var cameFrom = ShellTab.today
    /// The missed session the adapter was opened for: said settled once the plan has changed.
    @State private var catchUp: PlanCatchUp?

    @Environment(ShellRouter.self) private var router
    @Environment(SharpitToastCenter.self) private var toasts: SharpitToastCenter?
    @Environment(CoachInboxStore.self) private var inbox: CoachInboxStore?
    @Environment(LaunchCurtain.self) private var launchCurtain: LaunchCurtain?
    @Environment(GuidedWorkoutDock.self) private var workout: GuidedWorkoutDock?
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.horizontalSizeClass) private var width
    @Environment(\.features) private var features

    private let sharpit: any SteelDayServing
    private let modelContext: ModelContext?
    private let activities: any ActivityServing
    private let sessions: any SteelPlanServing
    private let wellness: any WellnessServing

    private enum Route: Hashable {
        case planned(V1PlannedSessionItem)
        case brick(PlanBrick)
        case doneBrick(PlanDoneBrick)
        case done(SteelDoneStore)
        case gauge(SteelGauge.Kind)
        case review, journal, zones, trips, memory, ownFoods, ownGoals
        case me(SettingsRoute?)
        case fuel(SteelFoodPage.Leaf?)
        case goal(String)
        /// Asked by a page for one of its own.
        case inner(SteelPusher.Page)

        private var id: String {
            switch self {
            case .planned(let item): "planned-\(item.id)"
            case .brick(let brick): "brick-\(brick.id)"
            case .doneBrick(let brick): "doneBrick-\(brick.id)"
            case .done(let store): "done-\(store.id)"
            case .gauge(let kind): "gauge-\(kind.rawValue)"
            case .me(let route): "me-\(route?.hashValue ?? 0)"
            case .inner(let page): "inner-\(page.id.hashValue)"
            case .goal(let id): "goal-\(id)"
            case .fuel(let leaf): "fuel-\(leaf?.hashValue ?? 0)"
            case .review, .journal, .zones, .trips, .memory, .ownFoods, .ownGoals: "\(self)"
            }
        }

        static func == (left: Route, right: Route) -> Bool { left.id == right.id }
        func hash(into hasher: inout Hasher) { hasher.combine(id) }
    }

    private enum Sheet: Identifiable, Equatable {
        case adapter, generator, status, newSession, decision
        /// How a morning was; nil for today's.
        case morning(String?)
        /// The zone asked about the morning after.
        case zone(MorningZoneCheck)

        var id: String { "\(self)" }
    }

    init(
        sharpit: any SteelDayServing, sessions: any SteelPlanServing, activities: any ActivityServing,
        status: any ActivityStatusServing, wellness: any WellnessServing, trips: any CoachMemoryServing,
        goals: any GoalServing = GoalClient(), trainingPlans: any TrainingPlanServing = TrainingPlanClient(),
        records: any RecordsServing = RecordsClient(), reviews: any WeeklyReviewServing = WeeklyReviewClient(),
        body: SteelBodyServices? = nil, coach: SteelCoachServices = SteelCoachServices(), me: SteelMeServices, syncing: (any SyncServing)? = nil, appleHealth: AppleHealthSource? = nil,
        tokenProvider: @escaping () async throws -> String, modelContext: ModelContext?
    ) {
        // What the iPhone kept needs no session: asked for one, it would wait for it.
        let tokenProvider = { if SharpitLastAnswer.isRecalling { "" } else { try await tokenProvider() } }
        self.tokenProvider = tokenProvider
        self.sharpit = sharpit
        self.modelContext = modelContext
        self.appleHealth = appleHealth
        _sync = State(initialValue: syncing.map { ProviderSyncStore(client: $0, tokenProvider: tokenProvider) })
        self.activities = activities
        self.wellness = wellness
        self.sessions = sessions
        let plan = PlanStore(client: sessions, activityClient: activities, tokenProvider: tokenProvider)
        _plan = State(initialValue: plan)
        let editor = PlanEditor(mutator: sessions, tokenProvider: tokenProvider, plan: plan, quiet: .seconds(3))
        _editor = State(initialValue: editor)
        let desk = SteelSessionDesk(editor: editor, sessions: sessions, activities: activities, tokenProvider: tokenProvider, goals: goals) {
            guard let syncing else {
                #if DEBUG
                // A demo's sessions say whether they are on the watch.
                return UserDefaults.standard.string(forKey: "SharpitSteelDemo") != nil
                #else
                return false
                #endif
            }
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
        _generation = State(initialValue: PlanGenerationStore(goalClient: goals, tokenProvider: tokenProvider))
        _review = State(initialValue: WeeklyReviewStore(client: reviews, tokenProvider: tokenProvider))
        let day = SteelDayStore(
            today: sharpit, signals: sharpit, nutrition: sharpit, status: status, wellness: wellness,
            pulse: BodyClient(), tokenProvider: tokenProvider, modelContext: modelContext
        )
        _day = State(initialValue: day)
        _bodily = State(initialValue: SteelBodyStore(
            day: day, services: body ?? SteelBodyServices(
                recovery: sharpit, today: sharpit, adaptation: sharpit as? any AdaptationServing, nutrition: sharpit, wellness: wellness, dataDays: sharpit as? any DataDaysServing, activities: activities
            ),
            tokenProvider: tokenProvider, modelContext: modelContext
        ))
    }

    var body: some View {
        TabView(selection: Binding(get: { warms ? .coach : router.selectedTab }, set: { if !warms { selected($0) } })) {
            Tab(ShellTab.today.steelName, systemImage: ShellTab.today.steelSymbol, value: ShellTab.today) {
                stack(.today) {
                    SteelDayPage(store: day, plan: plan, recordings: desk.recordings, topHeart: me.profile.profile.maxHr.map(Double.init), open: open)
                }
            }
            Tab(ShellTab.plan.steelName, systemImage: ShellTab.plan.steelSymbol, value: ShellTab.plan) {
                stack(.plan) {
                    SteelWeekPage(plan: plan, weeks: weeks, editor: editor, offer: offer, trips: coach.memory.entries.filter { $0.type == .travel } + coach.memory.pastTrips, news: day.today.isToday ? day.fold : nil, tests: me.tests, open: open)
                }
            }
            Tab(ShellTab.activity.steelName, systemImage: ShellTab.activity.steelSymbol, value: ShellTab.activity) {
                stack(.activity) { SteelSeasonPage(store: season, me: me, usualDay: usualDay, open: open) }
            }
            // Turned off in « Ce que tu suis », the tab goes: left there, touching it did nothing.
            if features?.isOn(.health) ?? true {
                Tab(ShellTab.body.steelName, systemImage: ShellTab.body.steelSymbol, value: ShellTab.body) {
                    stack(.body) { SteelBodyPage(store: bodily, open: open, me: me) }
                }
            }
            Tab(value: ShellTab.coach, role: Self.apart) {
                stack(.coach) {
                    SteelCoachPage(store: coach, facts: coachFacts, food: bodily.food, pains: bodily.zones.zones?.openPains ?? [], open: open, day: coachDay, wayBack: wayBack)
                }
            } label: {
                SteelCoachSign(spin: spin, count: drawsCoachCount ? coachCount : 0)
            }
            .badge(drawsCoachCount ? 0 : coachCount)
        }
        .tabViewStyle(.sidebarAdaptable)
        .tabBarMinimizeBehavior(.onScrollDown)
        .modifier(SteelVeil(tab: router.selectedTab))
        .modifier(SteelWorkoutDock(dock: workout))
        .environment(\.steelRacePlace, racePlace)
        .environment(\.steelReadsGarmin, me.roles.readsGarmin)
        .sheet(item: $sheet, onDismiss: settled) { content(of: $0) }
        .task {
            try? await Task.sleep(for: .milliseconds(30))
            isWarming = false
        }
        .task { await start() }
        // Opened from any of these weeks, a session is already read.
        .onChange(of: doneAround, initial: true) { _, ids in desk.recordings.prepare(ids) }
        // The launch picture goes as soon as the day stands, whatever is still being read.
        .onChange(of: !isWarming && day.today.showsWholeDay && !isReadingWeek, initial: true) { _, stands in if stands { launchCurtain?.markReady() } }
        .onAppear(perform: connect)
        .onChange(of: router.selectedTab, initial: true) { last, tab in
            if tab == .coach, last != .coach { cameFrom = last }
            // A meal the coach adds goes in today, whatever day the meals were left on.
            guard tab == .coach else { return }
            Task {
                // Once the page stands: read as it comes, they redraw it in its move.
                try? await Task.sleep(for: .milliseconds(700))
                bodily.settle(.fuel)
                async let sore: Void = bodily.zones.load()
                // The proposal it opens on is the day's, as it stands now.
                async let today: Void = day.load()
                _ = await (sore, today)
            }
        }
        .onChange(of: router.pendingActivityId, initial: true) { _, id in
            guard let id else { return }
            router.pendingActivityId = nil
            push(.done(doneStore(id)))
        }
        .onChange(of: router.planFocusDay, initial: true) { _, day in
            guard let day else { return }
            router.planFocusDay = nil
            plan.selectedOffset = plan.offset(forWeekContaining: day)
        }
        // Once this week is read, or cannot be: most are in it.
        .onChange(of: isReadingWeek ? nil : router.pendingPlannedSessionId, initial: true) { _, id in
            guard let id else { return }
            router.pendingPlannedSessionId = nil
            Task { await followPlanned(id) }
        }
        .onChange(of: router.isShowingGoals, initial: true) { _, isAsked in if isAsked { showSeason() } }
        .onChange(of: router.isShowingSettings, initial: true) { _, isAsked in
            guard isAsked else { return }
            router.isShowingSettings = false
            open(.settings(router.settingsRoute))
        }
        .onChange(of: router.isShowingWeeklyReview, initial: true) { _, isAsked in
            guard isAsked else { return }
            router.isShowingWeeklyReview = false
            push(.review)
        }
        .onChange(of: router.pendingTodayPage, initial: true) { _, asked in
            guard let asked else { return }
            router.pendingTodayPage = nil
            // A link shows what it names, not that over what was left open.
            paths[.today] = []
            // It speaks of today, whatever day was left open.
            if !day.today.isToday { Task { await day.select(day: .now) } }
            bodily.settle(.fuel, on: TrainingDayId.today())
            if asked == .decision { return showDecision() }
            guard asked != .overview else { return }
            let meal = FoodLogMeal.suggested(at: .now)
            let route: Route = switch asked {
            case .overview, .decision, .sleep: .gauge(.sleep)
            case .nutrition: .fuel(nil)
            case .foodScan: .fuel(BarcodeScannerView.isSupported ? .scan(meal) : .add(meal))
            case .foodDescribe(let words): .fuel(.tell(meal, words))
            }
            push(route)
        }
        .onChange(of: router.pendingJournal, initial: true) { _, isAsked in
            guard isAsked else { return }
            router.pendingJournal = false
            bodily.settle(.journal, on: TrainingDayId.today())
            push(.journal)
        }
        .onChange(of: generation.isReady) { _, isReady in
            guard isReady, sheet != .generator else { return }
            toasts?.show(String(localized: "Ta semaine est prête"), symbol: "calendar.badge.checkmark", tone: .success, autoDismissAfter: 4)
        }
        .onChange(of: router.isShowingPlanGenerator, initial: true) { _, isAsked in if isAsked { sheet = .generator } }
        .onChange(of: router.pendingAdaptFocus, initial: true) { _, focus in
            guard let focus else { return }
            router.pendingAdaptFocus = nil
            adapt(focus)
        }
        .onChange(of: router.pendingCatchUp, initial: true) { _, asked in
            guard let asked else { return }
            router.pendingCatchUp = nil
            adapt(asked.focus())
            catchUp = asked
        }
        .onChange(of: router.pendingTravelConflict, initial: true) { _, conflict in
            guard let conflict else { return }
            router.pendingTravelConflict = nil
            adapt(PlanTripAdaptation.focus(for: conflict))
        }
        .onChange(of: router.pendingMorningCheck, initial: true) { _, check in
            guard let check else { return }
            router.pendingMorningCheck = nil
            sheet = .zone(check)
        }
        .onChange(of: paths[.today]?.isEmpty) { _, isBack in if isBack == true { Task { await day.load() } } }
        .onChange(of: router.calendarRevision) { Task { await readAgain() } }
        .onChange(of: router.checkInRevision) { Task { await day.load(force: true) } }
        .onChange(of: plan.selectedOffset) { Task { await plan.loadAroundSelection() } }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background {
                editor.flush()
                CoachReplyLiveActivityController.shared.startIfNeeded(
                    conversationId: coach.talk.conversationId ?? "", question: coach.talk.messages.last { $0.role == .user }?.text, isReplying: coach.talk.isReplying
                )
            }
            guard phase == .active else { return }
            Task { await generation.resume() }
            Task {
                await day.load()
                await pull()
            }
        }
        .sharpitSyncToast(sync)
    }

    /// Its tab touched again at its own page, Jour and Semaine come back to now.
    private func selected(_ tab: ShellTab) {
        // Where the bar folds, the mark turns as it flies out of it.
        if tab == .coach, wayBack == nil { spin.turn() }
        if tab == router.selectedTab, paths[tab]?.isEmpty ?? true {
            if tab == .today, !day.today.isToday { Task { await day.select(day: .now) } }
            if tab == .plan { plan.goToToday() }
        }
        // From a page about something, the coach opens on it.
        if tab == .coach, router.selectedTab != .coach, let talk = subjects.open { return talk() }
        router.tabBarSelected(tab)
    }

    private var warms: Bool { isWarming && (launchCurtain?.isUp ?? true) }

    /// On the coach the bar folds into one button beside the field. It stays whole at the top of an iPad, and
    /// while a strength session runs, whose line it carries.
    private var wayBack: SteelWayBack? {
        guard width == .compact, workout?.active == nil else { return nil }
        let tab = cameFrom == .body && features?.isOn(.health) == false ? ShellTab.today : cameFrom
        let tabs = [ShellTab.today, .plan, .activity, .body].filter { $0 != .body || features?.isOn(.health) != false }
        return SteelWayBack(tab: tab, tabs: tabs) { router.select(tab) }
    }

    /// What the coach has to say that was not read. Never today's proposal: Jour asks it already.
    private var coachCount: Int { inbox?.unreadCount ?? 0 }

    /// On a bar that folds, the system's badge is cut by the button's edge for half a second each time.
    private var drawsCoachCount: Bool { width == .compact }

    /// What the system sets apart from the bar, on a round button of its own.
    private static var apart: TabRole {
        if #available(iOS 27.0, *) { .prominent } else { .search }
    }

    private func stack(_ tab: ShellTab, @ViewBuilder root: @escaping () -> some View) -> some View {
        NavigationStack(path: Binding(get: { paths[tab] ?? [] }, set: { paths[tab] = $0 })) {
            // What a page reads redraws that page: read here, it redrew the shell and every tab open.
            SteelDeferred { root() }.navigationDestination(for: Route.self) { page(of: $0) }
        }
        .environment(\.steelPusher, pushers[tab])
        .environment(\.steelSubjects, subjects)
        .tint(SharpitColor.foreground)
    }

    // MARK: - Opening

    /// In the tab on screen: its bar stays under the page.
    private func push(_ route: Route) { paths[router.selectedTab, default: []].append(route) }

    private func pop() { _ = paths[router.selectedTab]?.popLast() }

    private func open(_ opening: SteelOpening) {
        switch opening {
        case .session(let id): openSession(id)
        case .activity(let id): push(.done(doneStore(id)))
        case .discuss(let context):
            sheet = nil
            router.discussWithCoach(about: context)
        case .sessionDone: router.noteActivitiesChanged()
        case .gauge(let kind):
            if kind == .fuel { bodily.settle(.fuel) }
            push(.gauge(kind))
        case .day: router.select(.today)
        case .week:
            plan.goToToday()
            router.select(.plan)
        case .sources: push(.me(.sources))
        case .settings(let route):
            switch route {
            case .goals: showSeason()
            case .coachMemory: open(.memory)
            case .ownFoods: open(.ownFoods)
            // Answered on « Toi » itself.
            case .density, .language: push(.me(nil))
            default: push(.me(route))
            }
        case .memory: push(.memory)
        case .workout(let session): if let workout, let followed { workout.start(session, finish: followed) }
        case .ownFoods: push(.ownFoods)
        case .ownGoals: push(.ownGoals)
        case .goal(let id): push(.goal(id))
        case .coach: router.select(.coach)
        case .plan(let day):
            plan.selectedOffset = plan.offset(forWeekContaining: day)
            router.select(.plan)
        case .notification(let destination): router.open(destination)
        case .journal:
            bodily.settle(.journal)
            push(.journal)
        case .zones: push(.zones)
        case .morning(let asked): sheet = .morning(asked)
        case .status: sheet = .status
        case .race: showSeason(season.goals.nextRace.map { .goal($0.id) })
        case .goals: showSeason()
        case .trips: push(.trips)
        case .newSession: sheet = .newSession
        case .generator: sheet = .generator
        case .review: push(.review)
        case .adapter(let focus):
            prepareAdapter(focus)
        case .feelingSaved: router.noteMorningCheckIn()
        case .planChanged: router.noteCalendarChanged()
        case .decision: sheet = .decision
        case .pulled: Task { await pull(isAsked: true) }
        }
    }

    private func prepareAdapter(_ focus: String) {
        catchUp = nil
        offer.cancel()
        offer.adjustment.reset()
        offer.adjustment.focus = focus
        sheet = .adapter
    }

    /// Asked by a notification or a link, what changed already said: the coach starts at once.
    private func adapt(_ focus: String) {
        prepareAdapter(focus)
        Task { await offer.adjustment.start() }
    }

    private func openSession(_ id: String) {
        if let entry = entry(id) { show(entry) }
    }

    private func show(_ entry: PlanEntry) {
        switch entry {
        case .planned(let item), .missed(let item): push(.planned(item))
        case .brick(let brick): push(.brick(brick))
        case .doneBrick(let brick): push(.doneBrick(brick))
        case .executed(let done): push(.done(doneStore(done.activity.id)))
        }
    }

    /// The sessions done in the week shown and around today, the latest first.
    private var doneAround: [String] {
        Set([plan.selectedOffset, 0, -1]).flatMap { offset -> [V1ActivityListItem] in
            guard case .loaded(let entries) = plan.phase(forOffset: offset) else { return [] }
            return entries.flatMap { entry -> [V1ActivityListItem] in
                switch entry {
                case .executed(let done): return [done.activity]
                case .doneBrick(let brick): return brick.legs.compactMap(\.activity)
                default: return []
                }
            }
        }
        .sorted { ($0.date, $0.id) > ($1.date, $1.id) }
        .map(\.id)
    }

    /// An entry of the weeks read, by its own id.
    private func entry(_ id: String) -> PlanEntry? { known.first { $0.id == id } }

    private var known: [PlanEntry] {
        // Jour's day may be far back, and what comes next a week after.
        let shown = TrainingDayId.date(day.today.dayId).map(plan.offset(forWeekContaining:)) ?? 0
        return Set(SteelWeeksStore.offsets + [plan.selectedOffset, 2, shown, shown + 1, shown + 2]).flatMap { offset -> [PlanEntry] in
            if case .loaded(let entries) = plan.phase(forOffset: offset) { entries } else { [] }
        }
    }

    private var evaluations: any BrickEvaluationServing {
        #if DEBUG
        if UserDefaults.standard.string(forKey: "SharpitSteelDemo") != nil { return SteelDemoEvaluations() }
        #endif
        return BrickEvaluationClient()
    }

    private func doneStore(_ id: String) -> SteelDoneStore {
        var store = SteelDoneStore(id: id, desk: desk)
        #if DEBUG
        if UserDefaults.standard.string(forKey: "SharpitSteelDemo") != nil { store = SteelDoneStore(id: id, desk: desk, postSession: SteelDemoAsking()) }
        #endif
        store.onChanged = { [router] in router.noteActivitiesChanged() }
        return store
    }

    @ViewBuilder
    private func page(of route: Route) -> some View {
        let usual = usualDay
        switch route {
        case .planned(let item):
            SteelPlannedPage(
                desk: desk, item: planned(item.id) ?? item, taken: taken, usualDay: usual, close: pop, finish: { followed }, open: open
            )
        case .brick(let brick): 
            SteelBrickPage(desk: desk, brick: planned(brick) ?? brick, taken: taken, usualDay: usual, close: pop, finish: { followed }, open: open)
        case .doneBrick(let brick):
            SteelBrickDonePage(desk: desk, brick: planned(brick) ?? brick, usualDay: usual, evaluations: evaluations, open: open)
        case .done(let store): SteelDonePage(store: store, usualDay: usual, close: pop, open: open)
        case .review:
            SteelReviewPage(store: review, activities: season.goals.activities) { sheet = .generator }
        case .memory: SteelMemoryPage(store: coach, pains: bodily.zones.zones?.openPains ?? [], openZones: { open(.zones) })
        case .me(let leaf):
            if let leaf { SteelMeLeafPage(store: me, route: leaf, open: open) } else { SteelMePage(store: me, open: open) }
        case .trips: SteelTripsPage(memory: coach.memory)
        case .ownFoods: SteelOwnFoodsPage(store: bodily.food)
        case .ownGoals: SteelGoalsPage(store: season, me: me, usualDay: usualDay, open: open)
        case .goal(let id):
            // The season is read by its own tab: opened from another, it may not be there yet.
            SteelGoalPage(store: season, id: id, usualDay: usualDay, me: me, open: open).task { if season.goals.goal(id: id) == nil { await season.load() } }
        case .gauge(let kind): SteelBodyLeafPage(store: bodily, leaf: kind.leaf, open: open)
        case .fuel(let start): SteelFoodPage(store: bodily.food, journal: bodily.journal, marker: day.marker(.nutrition), open: open, start: start)
        case .journal: SteelBodyLeafPage(store: bodily, leaf: .journal, open: open)
        case .inner(let page): page.view
        case .zones: SteelBodyLeafPage(store: bodily, leaf: .zones, open: open)
        }
    }

    /// The session as the plan now has it: it may have been moved, or read again, while its page is open.
    private func planned(_ id: String) -> V1PlannedSessionItem? {
        switch entry("planned-\(id)") ?? entry("missed-\(id)") {
        case .planned(let item), .missed(let item): item
        default: nil
        }
    }

    private func planned(_ brick: PlanBrick) -> PlanBrick? {
        if case .brick(let read) = entry(PlanEntry.brick(brick).id) { read } else { nil }
    }

    /// The brick done as the weeks now have it: one of its legs may have been corrected on its own page.
    private func planned(_ brick: PlanDoneBrick) -> PlanDoneBrick? {
        if case .doneBrick(let read) = entry(PlanEntry.doneBrick(brick).id) { read } else { nil }
    }

    /// The days ahead that already hold something.
    private var taken: Set<Date> {
        let weeks = [0, 1].flatMap { offset -> [PlanEntry] in
            if case .loaded(let entries) = plan.phase(forOffset: offset) { entries } else { [] }
        }
        return Set(weeks.map { Calendar.current.startOfDay(for: $0.date) })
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
            session: next.flatMap { session in session.plannedId.map { .init(id: $0, name: session.name, hour: session.hour) } }, talksFood: features?.isOn(.nutrition) ?? true,
            instruction: day.fold(on: TrainingDayId.today())?.plate.safeInstruction, isDecided: day.decided != nil
        )
    }

    /// The proposal with what the plan says of its session; nil once there is nothing left to change.
    private func offered(_ proposal: V1TodayMorningProposal?) -> SteelDayOffer? {
        guard let proposal else { return nil }
        let item = planned(proposal.sessionId), sport = proposal.sessionType.flatMap(V1ActivityType.init(rawValue:)) ?? item?.activityType
        let hour = item.flatMap { SteelSessionReading.clock($0.startTime) }
        if let item, item.completed == true || !Calendar.current.isDateInToday(item.date) { return nil }
        guard SteelDayOffer.isOpen(hour: hour, now: SteelSessionReading.hour(of: .now, .current)) else { return nil }
        let name = sport.map { SteelSessionReading.titled(item?.title, sport: $0).name } ?? item?.title
        let band = day.reads[TrainingDayId.today()]?.effort?.targetBand
        return SteelDayOffer(
            proposal: proposal, name: name ?? String(localized: "Ta séance"), hour: hour, zone: band.map { min($0.low, $0.high)...max($0.low, $0.high) },
            recovery: day.reads[TrainingDayId.today()]?.recovery?.readinessScore.map { Int($0.rounded()) }
        )
    }

    private var coachDay: SteelCoachDay {
        let day = day
        return SteelCoachDay(offer: offered(day.offer), decided: offered(day.decided), isNew: day.isOfferNew, seen: { day.offerSeen() }, settle: settle)
    }

    private func settle(_ answer: MorningAnswer) {
        let day = day, router = router
        // Not tied to the page: closing it must not cut the answer.
        Task { if await day.settle(answer) { router.noteCalendarChanged() } }
    }

    /// Asked by the morning's notification: the day may still be on its way.
    private func showDecision() {
        Task {
            if offered(day.offer) == nil { await day.load() }
            if offered(day.offer) != nil { sheet = .decision }
        }
    }

    /// The next race's town, for the page that sells Pro.
    private var racePlace: String? {
        season.goals.nextRace?.location.flatMap { $0.isEmpty ? nil : $0 }
    }

    private var usualDay: Double? { day.effort?.cardioLoad.map(\.ctl) }

    private func showSeason(_ leaf: SteelSeasonLeaf? = nil) {
        router.isShowingGoals = false
        paths[.activity] = []
        router.select(.activity)
        season.leaf = leaf
    }

    /// A session asked for by a link. One of a week not read yet, as the iPhone's search may name, shows its week first.
    private func followPlanned(_ id: String) async {
        if let entry = known.entry(ofSession: id) { return show(entry) }
        guard let date = await sessionDate(id) else {
            return SharpitWriteFailures.shared.report(String(localized: "Je ne trouve plus cette séance dans ton plan."))
        }
        plan.selectedOffset = plan.offset(forWeekContaining: date)
        await plan.loadAroundSelection()
        if let entry = known.entry(ofSession: id) { show(entry) }
    }

    /// The day of a session, from the year already read, else asked for.
    private func sessionDate(_ id: String) async -> Date? {
        if let session = season.goals.sessions.first(where: { $0.id == id }) { return session.date }
        let calendar = Calendar.current
        guard let from = calendar.date(byAdding: .month, value: -2, to: .now), let to = calendar.date(byAdding: .month, value: 6, to: .now),
              let token = try? await tokenProvider(), let read = try? await sessions.plannedSessions(from: from, to: to, token: token)
        else { return nil }
        return read.first { $0.id == id }?.date
    }

    private var isReadingWeek: Bool { if case .loading = plan.phase(forOffset: 0) { true } else { false } }

    /// A sheet has gone.
    private func settled() {
        router.isShowingPlanGenerator = false
        Task { await day.load() }
    }

    @ViewBuilder
    private func content(of sheet: Sheet) -> some View {
        switch sheet {
        case .adapter:
            SteelSheetRoot {
                SteelAdjustPage(store: offer.adjustment) {
                    catchUp?.markSettled()
                    catchUp = nil
                    router.noteCalendarChanged()
                }
            }
        case .generator:
            SteelSheetRoot { SteelFillPage(store: generation) { router.noteCalendarChanged() } }
        case .decision:
            if let offer = offered(day.offer) ?? offered(day.decided) {
                SteelDecisionSheet(offer: offer, store: coach, food: bodily.food, settle: settle) { next in
                    self.sheet = nil
                    open(next)
                }
            }
        case .status:
            SteelSheetRoot(detents: [.height(330), .large]) { SteelStatePage(store: day.status, day: day.today.isToday ? nil : day.today.dayId) { adapt($0) } }
        case .zone(let check):
            SteelSheetRoot(detents: [.medium, .large]) { SteelMorningCheckPage(check: check, tokenProvider: tokenProvider) { adapt($0) } }
        case .newSession:
            SteelSheetRoot {
                SteelNewSessionPage(
                    desk: desk, day: plan.isCurrentWeek ? .now : plan.weekStart, weekMinutes: { weeks.totals[plan.offset(forWeekContaining: $0)]?.totalMinutes },
                    onAdded: { router.noteActivitiesChanged() }
                )
            }
        case .morning(let asked):
            let dayId = asked ?? TrainingDayId.today()
            SteelSheetRoot {
                SteelMorningPage(store: MorningWellnessStore(client: wellness, tokenProvider: tokenProvider, trainingDayId: dayId) { router.noteMorningCheckIn() }, open: { next in
                    self.sheet = nil
                    open(next)
                }, day: dayId) { said in
                    if dayId == TrainingDayId.today() { day.said() }
                    // The journal only shows the mood: the morning keeps it.
                    Task {
                        // Once the sheet is down, for its face to be seen coming into its round.
                        try? await Task.sleep(for: .milliseconds(450))
                        if bodily.journal.trainingDayId == dayId { bodily.journal.apply(said) }
                    }
                }
            }
        }
    }

    /// A strength session followed on the iPhone gives its page once it is kept.
    private var followed: GuidedStrengthFinishContext? {
        (activities as? any ActivityMutating).map { mutator in
            GuidedStrengthFinishContext(client: mutator, linker: sessions, tokenProvider: tokenProvider) { id in
                router.noteActivitiesChanged()
                push(.done(doneStore(id)))
            }
        }
    }

    // MARK: - Reading

    private func start() async {
        // A few milliseconds: every page has its last figures before the first answer comes.
        await recall()
        async let read: Void = day.load()
        async let week: Void = plan.loadAroundSelection()
        async let nine: Void = SharpitLastAnswer.load(weeks) { await weeks.load(weekStart: plan.weekStart(forOffset:)) }
        async let away: Void = SharpitLastAnswer.load(coach.memory) { await coach.memory.load() }
        _ = await (read, week)
        launchCurtain?.markReady()
        // The coach opens on them: read later, its first sentence changed under the eyes.
        async let sore: Void = bodily.zones.load()
        async let year: Void = season.load()
        async let athlete: Void = me.profile.load()
        async let order: Void = SharpitLastAnswer.load(me.roles) { await me.roles.load() }
        async let past: Void = SharpitLastAnswer.load(review) { await review.load() }
        async let aims: Void = SharpitLastAnswer.load(generation) { await generation.loadGoals() }
        SteelHumanMesh.warm()
        _ = await (nine, away, sore, athlete, order, past, aims)
        if features?.isOn(.health) ?? true { await bodily.recall() }
        await desk.readWatch()
        await pull()
        // What the season falls short of takes the server seconds: the watch does not wait for it.
        await year
        await SharpitLastAnswer.prune()
    }

    private func recall() async {
        async let mode: Void = SharpitLastAnswer.recall(day.status) { await day.status.load() }
        async let nine: Void = SharpitLastAnswer.recall(weeks) { await weeks.load(weekStart: plan.weekStart(forOffset:)) }
        async let away: Void = SharpitLastAnswer.recall(coach.memory) { await coach.memory.load() }
        async let year: Void = season.recall()
        async let order: Void = SharpitLastAnswer.recall(me.roles) { await me.roles.load() }
        async let past: Void = SharpitLastAnswer.recall(review) { await review.load() }
        async let aims: Void = SharpitLastAnswer.recall(generation) { await generation.loadGoals() }
        _ = await (mode, nine, away, year, order, past, aims)
    }

    /// Fetches what the watch, the scale and Apple Health hold since the last time, then reads again:
    /// the shipped Résumé does it, and nothing else in the app would.
    private func pull(isAsked: Bool = false) async {
        await SteelPull.run(
            health: { [appleHealth, tokenProvider] in await appleHealth?.send(token: tokenProvider) ?? false },
            providers: { [sync] in isAsked ? await sync?.syncNow() ?? false : await sync?.syncIfStale() ?? false },
            readAgain: readAgain
        )
    }

    private func readAgain() async {
        async let read: Void = day.load(force: true)
        async let week: Void = plan.reload()
        async let nine: Void = weeks.load(weekStart: plan.weekStart(forOffset:))
        async let year: Void = season.load()
        async let past: Void = review.load()
        _ = await (read, week, nine, year, past)
    }

    private func connect() {
        let router = router, coach = coach
        for (tab, pusher) in pushers { pusher.push = { paths[tab, default: []].append(.inner($0)) } }
        coach.planned = { planned($0) }
        coach.talk.onCalendarChanged = { router.noteCalendarChanged() }
        editor.onChanged = { router.noteCalendarChanged() }
        offer.onApplied = { router.noteCalendarChanged() }
        offer.onQuestion = { sheet = .adapter }
    }
}

/// What the app fetches when it opens or is pulled; each source that changed something has the pages read again.
@MainActor
enum SteelPull {
    /// Apple Health goes first: sent at the same moment as Garmin's, one session would make two activities on the
    /// server. But it may never answer, or its permission sheet stand open: past `patience`, Garmin goes on.
    static func run(
        patience: Duration = .seconds(20), health: @escaping () async -> Bool, providers: () async -> Bool, readAgain: @escaping () async -> Void
    ) async {
        let turn = AsyncStream<Never> { turn in
            Task {
                if await health() { await readAgain() }
                turn.finish()
            }
            Task {
                try? await Task.sleep(for: patience)
                turn.finish()
            }
        }
        for await _ in turn {}
        if await providers() { await readAgain() }
    }
}

extension ShellTab {
    var steelName: String {
        switch self {
        case .today: String(localized: "Jour")
        case .plan: String(localized: "Semaine")
        case .activity: String(localized: "Saison")
        case .body: String(localized: "Santé")
        case .coach: "Coach"
        }
    }

    var steelSymbol: String {
        switch self {
        case .today: "house"
        case .plan: ShellDestination.plan.systemImage
        case .activity: "flag.checkered"
        case .body: ShellDestination.body.systemImage
        case .coach: SteelKnot.symbol
        }
    }
}

private extension SteelGauge.Kind {
    var leaf: SteelBodyLeaf {
        switch self {
        case .sleep: .sleep
        case .recovery: .recovery
        case .effort: .effort
        case .fuel: .fuel
        }
    }
}

/// The strength session under way: its sheet over the tabs, its line in their bar.
private struct SteelWorkoutDock: ViewModifier {
    let dock: GuidedWorkoutDock?

    func body(content: Content) -> some View {
        if let dock { content.modifier(GuidedWorkoutDockHost(dock: dock)) } else { content }
    }
}
