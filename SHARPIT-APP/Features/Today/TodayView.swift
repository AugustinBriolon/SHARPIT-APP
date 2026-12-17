import SwiftData
import SwiftUI

struct TodayView: View {
    @State private var store: TodayStore
    /// Nil without a token or a client: a fixture-backed Today has nothing to pull.
    @State private var sync: ProviderSyncStore?
    private let appleHealth: AppleHealthSource?
    @Environment(\.scenePhase) private var scenePhase
    /// The app's real scheme, read above the dark chips so their drawers are not dark too.
    @Environment(\.colorScheme) private var colorScheme
    @Environment(ShellRouter.self) private var router
    @Environment(\.features) private var features
    @Environment(LaunchCurtain.self) private var launchCurtain: LaunchCurtain?

    /// Kept so an activity opened from here can load itself. Nil in previews and
    /// fixtures, where a done session has nothing to fetch.
    private let tokenProvider: (() async throws -> String)?

    /// Nil without a token: the mode chip and the journal both write, and a control
    /// that cannot save is worse than no control.
    @State private var activityStatusStore: ActivityStatusStore?
    private let journalClient: (any JournalServing)?
    private let wellnessClient: (any WellnessServing)?
    private let signalClient: (any SleepServing & RecoveryServing)?
    private let nutritionClient: (any NutritionServing)?
    /// Today's food log for the nutrition card. Nil without a token or a client.
    @State private var nutrition: NutritionTodayStore?
    @State private var showsCheckIn = false
    @State private var showsDayPicker = false
    /// Which past days hold a night or a session, marked in the calendar as on the day screens.
    @State private var dayMarks: DataDaysMarker?
    /// True while an optimistic Ressenti save waits on the server — blocks re-prompting.
    @State private var ressentiPendingConfirmation = false
    /// Shown when the sheet reopens after a failed optimistic save.
    @State private var ressentiFailureMessage: String?
    /// Bumped when a wellness save changed the morning verdict — fades the ink plate.
    /// Résumé's push stack — Journal from the chip or a day-check-in notification.
    @State private var path = NavigationPath()
    /// Held as well as handed to the store, because the journal opened from here caches its
    /// own day and needs the same context.
    private let modelContext: ModelContext?

    init(
        client: any TodayServing = FixtureTodayClient(),
        tokenProvider: (() async throws -> String)? = nil,
        modelContext: ModelContext? = nil,
        activityStatusClient: (any ActivityStatusServing)? = nil,
        journalClient: (any JournalServing)? = nil,
        wellnessClient: (any WellnessServing)? = nil,
        signalClient: (any SleepServing & RecoveryServing)? = nil,
        nutritionClient: (any NutritionServing)? = nil,
        syncClient: (any SyncServing)? = nil,
        appleHealth: AppleHealthSource? = nil,
        dataDaysClient: any DataDaysServing = SharpitClient()
    ) {
        self.appleHealth = tokenProvider == nil ? nil : appleHealth
        _dayMarks = State(initialValue: tokenProvider.map { tokenProvider in
            DataDaysMarker(tokenProvider: tokenProvider) { from, to, token in
                // A Résumé day holds data when it has a night or a session to read.
                async let nights = dataDaysClient.dataDays(domain: .sleep, from: from, to: to, token: token)
                async let sessions = dataDaysClient.dataDays(domain: .effort, from: from, to: to, token: token)
                return Array(Set(try await nights + sessions))
            }
        })
        self.modelContext = modelContext
        _sync = State(initialValue: syncClient.flatMap { client in
            tokenProvider.map { ProviderSyncStore(client: client, tokenProvider: $0) }
        })
        self.signalClient = tokenProvider == nil ? nil : signalClient
        self.nutritionClient = tokenProvider == nil ? nil : nutritionClient
        _nutrition = State(initialValue: nutritionClient.flatMap { client in
            tokenProvider.map { NutritionTodayStore(client: client, tokenProvider: $0, modelContext: modelContext) }
        })
        self.tokenProvider = tokenProvider
        self.journalClient = tokenProvider == nil ? nil : journalClient
        self.wellnessClient = tokenProvider == nil ? nil : wellnessClient
        _store = State(
            initialValue: TodayStore(
                client: client,
                tokenProvider: tokenProvider,
                modelContext: modelContext
            )
        )
        _activityStatusStore = State(
            initialValue: activityStatusClient.flatMap { client in
                tokenProvider.map { ActivityStatusStore(client: client, tokenProvider: $0) }
            }
        )
    }

    var body: some View {
        NavigationStack(path: $path) {
            ZStack {
                switch store.phase {
                case .loading:
                    SharpitLoadingInstrument(showsNutrition: features.isOn(.nutrition))
                        .safeAreaInset(edge: .top) { pinnedDayTitle }
                case .loaded(let fold) where fold.trainingDayId != store.dayId:
                    // The day asked for is not read yet: its loading shape, under its own date.
                    SharpitLoadingInstrument(showsNutrition: features.isOn(.nutrition))
                        .safeAreaInset(edge: .top) { pinnedDayTitle }
                case .loaded(let fold):
                    TodayFoldView(
                        fold: fold,
                        hasCompletedArrival: store.hasCompletedArrival,
                        pulseScores: store.pulseScores,
                        sessionDoneCelebrations: store.sessionDoneCelebrations,
                        tokenProvider: tokenProvider,
                        signalClient: signalClient,
                        nutrition: nutrition,
                        nutritionClient: nutritionClient,
                        onArrival: { store.handleArrivalWins(fold: fold) },
                        onArrivalCompleted: { store.markArrivalCompleted() },
                        onSessionLinked: { Task { await store.refresh() } },
                        onAnswerProposal: { accept in
                            Task {
                                if await store.respondToMorningProposal(accept: accept) {
                                    router.noteCalendarChanged()
                                }
                            }
                        },
                        onCheckIn: (wellnessClient != nil && tokenProvider != nil && store.isToday) ? { showsCheckIn = true } : nil,
                        controls: AnyView(controlsRow),
                        activityStatusStore: activityStatusStore
                    )
                    .id(fold.trainingDayId)
                case .empty(let empty):
                    TodayEmptyView(empty: empty, tokenProvider: tokenProvider)
                        .safeAreaInset(edge: .top) { pinnedDayTitle }
                case .failed(let message):
                    // « Pas de connexion » only when the network is what failed.
                    SharpitStateMessage.failed(message) { Task { await store.load(resetToLoading: true) } }
                    .clipShape(UnevenRoundedRectangle(topLeadingRadius: SharpitTokens.sheetShapeRadius, topTrailingRadius: SharpitTokens.sheetShapeRadius, style: .continuous))
                    .safeAreaInset(edge: .top) { pinnedDayTitle }
                case .unauthorized:
                    SharpitStateMessage.sessionExpired()
                }
            }
            // Right for the day before, left for the day after, never past today. A swipe that
            // starts on a card turns the day without opening it (`DaySwipe`).
            .daySwipe(day: TrainingDayId.date(store.dayId) ?? .now) { openDay($0) } neighbor: { day in
                neighborPage(day)
            }
            .cliniqueBackdropPage()
            // The date heads the page as a button (`dayTitle`): a toolbar large title takes no
            // touch on iOS 26. The bar keeps only the avatar; the name stays for VoiceOver.
            .navigationTitle(store.navigationTitle)
            .navigationBarTitleDisplayMode(.inline)
            .sheet(isPresented: $showsDayPicker) { dayPicker }
            .modifier(LiquidNavChrome())
            .sharpitSyncToast(sync)
            .toolbar {
                ToolbarItem(placement: .principal) { Text("") }
                ToolbarItem(placement: .topBarTrailing) {
                    AccountAvatarButton { router.openSettings() }
                }
            }
            .refreshable {
                async let refreshToday: Void = store.refresh()
                async let refreshNutrition: Void? = nutrition?.load(trainingDayId: store.dayId)
                async let refreshStatus: Void? = activityStatusStore?.load()
                _ = await (refreshToday, refreshNutrition, refreshStatus)
                // The pull can take a minute; the gesture ends on what the server has now,
                // and the screen reloads once the providers have answered.
                Task { await pullProviders(force: true) }
            }
            .onChange(of: scenePhase) { _, phase in
                guard phase == .active else { return }
                Task {
                    await pullProviders(force: false)
                    await evaluateRessentiPrompt()
                }
            }
            // The night syncs after the screen opened: its sleep may make the prompt due.
            .onChange(of: RessentiPromptTiming.hasLastNightSleep(overnightGauges)) { _, hasSleep in
                guard hasSleep else { return }
                Task { await evaluateRessentiPrompt() }
            }
            .onChange(of: router.isShowingRequestedSheet) { _, isUp in
                guard !isUp else { return }
                Task { await evaluateRessentiPrompt() }
            }
            .onChange(of: router.calendarRevision) { _, _ in
                Task { await store.refresh() }
            }
            .onChange(of: router.checkInRevision) { _, _ in
                Task { await store.load(resetToLoading: false, force: true) }
            }
            .navigationDestination(for: TodayNav.self) { destination in
                switch destination {
                case .journal:
                    if let journalClient, let wellnessClient, let tokenProvider {
                        JournalView(
                            client: journalClient,
                            wellness: wellnessClient,
                            tokenProvider: tokenProvider,
                            modelContext: modelContext
                        )
                    }
                }
            }
            .onChange(of: router.pendingJournal, initial: true) { _, pending in
                guard pending else { return }
                router.pendingJournal = false
                guard features.isOn(.journal), journalClient != nil, wellnessClient != nil, tokenProvider != nil
                else { return }
                path.append(TodayNav.journal)
            }
            .sheet(isPresented: $showsCheckIn) {
                if let wellnessClient, let tokenProvider, let athleteId = localAthleteId {
                    RessentiDuJourSheet(
                        client: wellnessClient,
                        tokenProvider: tokenProvider,
                        athleteId: athleteId,
                        trainingDayId: TrainingDayId.today(),
                        initialFailureMessage: ressentiFailureMessage,
                        onOptimisticClose: {
                            ressentiPendingConfirmation = true
                            ressentiFailureMessage = nil
                            showsCheckIn = false
                            MorningFeelBadge.shared.clearOptimistically()
                        },
                        onSaved: { summary in
                            ressentiPendingConfirmation = false
                            ressentiFailureMessage = nil
                            MorningFeelBadge.shared.confirmCleared()
                            handleRessentiSaved(summary)
                        },
                        onSaveFailed: {
                            ressentiPendingConfirmation = false
                            ressentiFailureMessage = RessentiDuJourStore.saveFailureMessage
                            MorningFeelBadge.shared.restore()
                            // Let the optimistic dismiss settle before re-presenting with the draft.
                            Task { @MainActor in
                                try? await Task.sleep(for: .milliseconds(350))
                                showsCheckIn = true
                            }
                        }
                    )
                }
            }
            // A whole day painted from what the iPhone kept: the splash has nothing to wait for.
            .onChange(of: store.showsWholeDay, initial: true) { _, whole in
                if whole { launchCurtain?.markReady() }
            }
            .task {
                let shouldReset = !store.hasCompletedArrival && store.phase == .loading
                // The food log and activity status are read alongside today rather than once the fold
                // is drawn, so all fold cards arrive together without cascading layout shifts.
                async let statusRead: Void? = activityStatusStore?.loadIfNeeded()
                async let nutritionRead: Void? = nutrition?.loadIfNeeded(trainingDayId: store.dayId)
                await store.load(resetToLoading: shouldReset)
                // The server has answered, or refused: Résumé is drawn whole, and the splash may
                // go. The snapshot alone is the plate without its sessions, so it waits for the
                // curtain's ceiling instead.
                launchCurtain?.markReady()
                Task { await pullProviders(force: false) }
                _ = await (statusRead, nutritionRead)
                await evaluateRessentiPrompt()
            }
        }
    }
}

private enum TodayNav: Hashable {
    case journal
}

extension TodayView {
    /// Mode and Journal, as one row of glass chips.
    @ViewBuilder
    fileprivate var controlsRow: some View {
        VStack(alignment: .leading, spacing: SharpitSpacing.sm) {
            dayTitle
            chips
        }
    }

    /// The month calendar, each past day marked when it holds a night or a session.
    fileprivate var dayPicker: some View {
        let weeks = SharpitWeeks(offsets: SharpitWeeks.history)
        let shown = TrainingDayId.date(store.dayId) ?? .now
        let marks = SharpitCalendarMark.dataMarks(in: weeks) { day in
            dayMarks?[TrainingDayId.today(now: day)]
        }
        return SharpitCalendarSheet(
            title: String(localized: "Résumé"),
            initial: shown,
            weeks: weeks,
            range: weeks.selectableDates.lowerBound...Date.now,
            marks: marks,
            legend: [(.filled, String(localized: "Nuit ou séance")), (.muted, String(localized: "Aucune donnée"))],
            onPick: openDay,
            onToday: { openDay(.now) }
        )
        .task { await dayMarks?.ensure(around: shown) }
    }

    /// The day read, as the page's title: tapping it opens the calendar to read another one.
    fileprivate var dayTitle: some View {
        Button { showsDayPicker = true } label: {
            dayTitleLabel(store.navigationTitle)
                .contentShape(.rect)
        }
        .buttonStyle(.sharpitPressable)
        .accessibilityAddTraits(.isHeader)
        .accessibilityHint("Choisir un autre jour, ou glisser pour la veille")
    }

    fileprivate func dayTitleLabel(_ title: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: SharpitSpacing.xs) {
            Text(title)
                .font(SharpitTypography.system(size: 20, weight: .semibold, relativeTo: .title3))
                .tracking(-0.3)
                .foregroundStyle(SharpitColor.foreground)
                .contentTransition(.numericText())
            Image(systemName: "chevron.down")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(SharpitColor.slate)
        }
    }

    /// The day beside the page while a swipe moves it, laid out as it will be once it is the
    /// page: its fold if already read, its loading shape otherwise — always under its own date.
    @ViewBuilder
    fileprivate func neighborPage(_ day: Date) -> some View {
        let title = dayTitleLabel(TrainingDayId.displayName(TrainingDayId.today(now: day)))
        if let fold = store.knownFold(on: day) {
            TodayFoldView(
                fold: fold,
                hasCompletedArrival: true,
                controls: AnyView(VStack(alignment: .leading, spacing: SharpitSpacing.sm) {
                    title
                    chips
                }),
                activityStatusStore: activityStatusStore
            )
        } else {
            SharpitLoadingInstrument(showsNutrition: features.isOn(.nutrition))
                .safeAreaInset(edge: .top) {
                    VStack(alignment: .leading, spacing: SharpitSpacing.sm) {
                        title
                        chips
                    }
                        .environment(\.colorScheme, .dark)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, SharpitSpacing.lg)
                        .padding(.top, SharpitSpacing.xxs)
                        .padding(.bottom, SharpitSpacing.md)
                        .background(CliniqueBackdrop().ignoresSafeArea(edges: .top))
                }
        }
    }

    /// The date over a page that has no fold to carry it — loading, empty or failed — so the
    /// athlete can always pick another day.
    fileprivate var pinnedDayTitle: some View {
        VStack(alignment: .leading, spacing: SharpitSpacing.sm) {
            dayTitle
            chips
        }
        .environment(\.colorScheme, .dark)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, SharpitSpacing.lg)
        .padding(.top, SharpitSpacing.xxs)
        .padding(.bottom, SharpitSpacing.md)
        .background(CliniqueBackdrop().ignoresSafeArea(edges: .top))
    }

    fileprivate var chips: some View {
        SharpitGlassGroup {
            // Side by side while each chip keeps its word whole; one under the other otherwise
            // (the largest text sizes), never a word cut in two.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: SharpitSpacing.xs) {
                    statusAndJournalChips
                    Spacer(minLength: 0)
                }
                VStack(alignment: .leading, spacing: SharpitSpacing.xs) {
                    statusAndJournalChips
                }
            }
        }
    }

    @ViewBuilder
    private var statusAndJournalChips: some View {
        if let activityStatusStore {
            ActivityStatusButton(
                store: activityStatusStore,
                day: store.isToday ? nil : store.dayId,
                showsLabel: true,
                drawerScheme: colorScheme
            )
                .fixedSize()
        }
        if features.isOn(.journal), journalClient != nil, wellnessClient != nil, tokenProvider != nil {
            NavigationLink(value: TodayNav.journal) {
                Label("Journal", systemImage: "book.closed")
                    .labelStyle(.titleAndIcon)
                    .foregroundStyle(SharpitColor.foreground)
                    .sharpitGlassChip()
            }
            .buttonStyle(.sharpitPressable)
            .fixedSize()
        }
    }

    /// Clerk user claimed into `LocalAccountData` — scopes draft / dismissal per athlete.
    fileprivate var localAthleteId: String? {
        UserDefaults.standard.string(forKey: LocalAccountData.ownerKey)
    }

    /// Server is the source of truth: present the half-sheet only when today's check-in
    /// is missing and the athlete has not dismissed it for this local day.
    fileprivate func openDay(_ day: Date) {
        showsDayPicker = false
        Task {
            await store.select(day: day)
            await nutrition?.load(trainingDayId: store.dayId)
        }
    }

    fileprivate var overnightGauges: [OvernightGaugeModel] {
        if case .loaded(let fold) = store.phase { return fold.gauges }
        return []
    }

    @MainActor
    fileprivate func evaluateRessentiPrompt() async {
        guard !showsCheckIn, !ressentiPendingConfirmation, store.isToday else { return }
        guard RessentiPromptTiming.isDue(now: .now, hasLastNightSleep: RessentiPromptTiming.hasLastNightSleep(overnightGauges)) else { return }
        guard let wellnessClient, let tokenProvider, let athleteId = localAthleteId else { return }
        do {
            let token = try await tokenProvider()
            let status = try await wellnessClient.wellnessCheckinStatus(token: token)
            guard !status.completed else { return }
            guard !WellnessCheckInLocalStore.shared.isDismissed(
                athleteId: athleteId,
                localDate: status.localDate
            ) else { return }
            // Asked while the status was read: the sheet the athlete asked for goes first, and
            // the prompt is evaluated again once it closes.
            guard !router.isShowingRequestedSheet else { return }
            showsCheckIn = true
        } catch {
            // Silent — never block Résumé on a status read; the athlete can still open it
            // from the morning proposal card.
        }
    }

    @MainActor
    /// The verdict cross-fades on its own when the reload brings a new one.
    fileprivate func handleRessentiSaved(_: V1WellnessVerdictSummary?) {
        router.noteMorningCheckIn()
        Task { await store.load(resetToLoading: false) }
    }

    /// Pulls the providers — always when asked, otherwise only when the last pull is stale —
    /// and reloads Today when fresh data came in.
    fileprivate func pullProviders(force: Bool) async {
        // Apple Health first: it is on the phone and answers in seconds, while the
        // provider pull can take a minute.
        if let appleHealth, let tokenProvider, await appleHealth.send(token: tokenProvider) {
            await store.refresh()
        }
        guard let sync else { return }
        let pulled = force ? await sync.syncNow() : await sync.syncIfStale()
        if pulled {
            await store.refresh()
            // The food log came in with the pull: the nutrition card reads it only now.
            await nutrition?.load(trainingDayId: store.dayId)
        }
    }
}

private struct TodayFoldView: View {
    @Environment(\.isExpertReading) private var isExpertReading
    /// How far above its row the date's backdrop reaches: more than any pull can travel.
    private static let pullReach: CGFloat = 1_600

    @Environment(ShellRouter.self) private var router
    @Environment(SharpitToastCenter.self) private var toastCenter: SharpitToastCenter?
    @Environment(\.features) private var features
    /// Handed to the Nutrition page, whose food log paints from its kept day.
    @Environment(\.modelContext) private var modelContext

    let fold: TodayFold
    var hasCompletedArrival: Bool = false
    var pulseScores: Bool = false
    var sessionDoneCelebrations: Set<String> = []
    var tokenProvider: (() async throws -> String)?
    var signalClient: (any SleepServing & RecoveryServing)?
    var nutrition: NutritionTodayStore?
    var nutritionClient: (any NutritionServing)?
    var onArrival: () -> Void = {}
    var onArrivalCompleted: () -> Void = {}
    /// Called once a prescription has been linked, so Today reloads and shows it as done.
    var onSessionLinked: () -> Void = {}
    /// Answers the night's proposal for today's session; true accepts it.
    var onAnswerProposal: (Bool) -> Void = { _ in }
    /// Opens the morning check-in, which refines the proposal.
    var onCheckIn: (() -> Void)?
    /// Mode and Journal — the fold's first row, scrolling away with the rest.
    var controls: AnyView?

    /// The athlete's training-mode store. When `current != .active`, an alert line is
    /// shown under the verdict plate. Not passed when there is no token.
    var activityStatusStore: ActivityStatusStore?

    @State private var selectedPreview: PlannedSessionPreview?
    @State private var selectedBrick: PlannedBrickPreview?
    @State private var selectedDoneBrick: DoneBrickPreview?
    @State private var openedSignal: V1TodaySignalKey?
    @State private var openedNutrition: NutritionDestination?
    @State private var sleepOverrideCaption: String? = nil
    /// The scroll view's height: the sheet is at least that tall.
    @State private var viewportHeight: CGFloat = 0
    /// Last week's review, on today's page for three days after it is written.
    @State private var freshReview: V1WeeklyReview?
    /// Tonight's bedtime and need, read with the night for « Ce soir »: today's page only.
    @State private var tonight: V1SleepResponse?
    /// The week's sessions, done over planned, for Régularité's ring.
    @State private var weekTotals: PlanWeekTotals?

    /// Arrival phase drives the staggered reveal of each section.
    @State private var phase: TodayArrivalPhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Up on a cold launch: the arrival waits for it, so it plays as the splash leaves.
    @Environment(LaunchCurtain.self) private var launchCurtain: LaunchCurtain?

    init(
        fold: TodayFold,
        hasCompletedArrival: Bool = false,
        pulseScores: Bool = false,
        sessionDoneCelebrations: Set<String> = [],
        tokenProvider: (() async throws -> String)? = nil,
        signalClient: (any SleepServing & RecoveryServing)? = nil,
        nutrition: NutritionTodayStore? = nil,
        nutritionClient: (any NutritionServing)? = nil,
        onArrival: @escaping () -> Void = {},
        onArrivalCompleted: @escaping () -> Void = {},
        onSessionLinked: @escaping () -> Void = {},
        onAnswerProposal: @escaping (Bool) -> Void = { _ in },
        onCheckIn: (() -> Void)? = nil,
        controls: AnyView? = nil,
        activityStatusStore: ActivityStatusStore? = nil
    ) {
        self.fold = fold
        self.hasCompletedArrival = hasCompletedArrival
        self.pulseScores = pulseScores
        self.sessionDoneCelebrations = sessionDoneCelebrations
        self.tokenProvider = tokenProvider
        self.signalClient = signalClient
        self.nutrition = nutrition
        self.nutritionClient = nutritionClient
        self.onArrival = onArrival
        self.onArrivalCompleted = onArrivalCompleted
        self.onSessionLinked = onSessionLinked
        self.onAnswerProposal = onAnswerProposal
        self.onCheckIn = onCheckIn
        self.controls = controls
        self.activityStatusStore = activityStatusStore
        _phase = State(initialValue: hasCompletedArrival ? .idle : .hidden)
    }

    var body: some View {
        ScrollView(.vertical) {
            VStack(alignment: .leading, spacing: 0) {
                if let controls {
                    // The date and its chips sit on the backdrop, above the sheet.
                    controls
                        .environment(\.colorScheme, .dark)
                        .padding(.horizontal, SharpitSpacing.lg)
                        .padding(.top, SharpitSpacing.xxs)
                        .padding(.bottom, SharpitSpacing.md)
                        // A pull carries this row down with the sheet, past the page's fixed
                        // backdrop band: its own backdrop reaches up from it, so the date never
                        // lands on the card's white.
                        // It reaches under the sheet's rounded corners too: past the page's band a pull
                        // showed the card's white in them (the athlete's remark, 2026-12-17).
                        .background(alignment: .bottom) {
                            CliniqueBackdrop()
                                .frame(height: Self.pullReach + SharpitTokens.sheetShapeRadius)
                                .padding(.bottom, -SharpitTokens.sheetShapeRadius)
                        }
                        // Held in place while the page scrolls, so the sheet rises over it and
                        // hides it; a pull down still carries it with the page.
                        .visualEffect { content, proxy in
                            content.offset(y: max(0, -proxy.frame(in: .scrollView(axis: .vertical)).minY))
                        }
                }
                sheet
                    // At least a screen tall, so even a short day can rise over the header.
                    .frame(minHeight: viewportHeight, alignment: .top)
                    .cliniqueRisingSheet(wash: VerdictReadout.wash(for: VerdictReadout.status(for: fold.plate)))
                    .zIndex(1)
            }
            .containerRelativeFrame(.horizontal, alignment: .leading)
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { viewportHeight = $0 }
        .scrollsToTop(whenChanged: fold.trainingDayId)
        .cliniqueBackdropPage()
        .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
        .modifier(ScrollUnderGlass())
        .navigationDestination(item: $openedSignal) { key in
            signalDetail(for: key)
        }
        .navigationDestination(item: $openedNutrition) { destination in
            nutritionDetail(for: destination)
        }
        .task(id: fold.trainingDayId) {
            await nutrition?.loadIfNeeded(trainingDayId: fold.trainingDayId)
        }
        .task(id: fold.trainingDayId) {
            guard fold.trainingDayId == TrainingDayId.today(), let tokenProvider,
                  let review = try? await WeeklyReviewClient().latestReview(token: tokenProvider()),
                  WeekReviewHomeReadout.isFresh(review) else { freshReview = nil; return }
            freshReview = review
        }
        // Meals are logged on the Nutrition page: the card (and the widget) read the day again
        // when the athlete comes back from it.
        .onChange(of: openedNutrition) { _, destination in
            guard destination == nil else { return }
            Task { await nutrition?.load(trainingDayId: fold.trainingDayId) }
        }
        // A widget tapped: Résumé shows the page it stands for, over nothing else it had open.
        .onChange(of: router.pendingTodayPage, initial: true) { _, page in
            guard let page else { return }
            router.pendingTodayPage = nil
            show(page)
        }

        .sheet(item: $selectedPreview) { preview in
            TodayPlannedSessionSheet(
                preview: preview,
                day: TrainingDayId.date(fold.trainingDayId) ?? .now,
                tokenProvider: tokenProvider,
                linking: linkContext,
                guidedFinish: guidedFinishContext,
                loadBreakdown: breakdownLoader(for: preview),
                loadStrengthPrescription: strengthPrescriptionLoader(for: preview),
                storedBreakdown: storedBreakdown(for: preview)
            ) { context in
                router.discussWithCoach(about: context)
            }
        }
        .sheet(item: $selectedDoneBrick) { brick in
            DoneBrickDrawer(brick: brick, tokenProvider: tokenProvider)
        }
        .sheet(item: $selectedBrick) { brick in
            BrickSessionDrawer(
                brick: brick,
                linking: linkContext,
                guidedFinish: guidedFinishContext,
                loadLegs: brickLoader(for: brick)
            ) { context in
                router.discussWithCoach(about: context)
            }
        }
        // Waits for the splash's mark to land, not the curtain to lift: under the flight nothing is seen.
        .task(id: launchCurtain?.isHandedOver ?? true) {
            guard launchCurtain?.isHandedOver ?? true else { return }
            if !hasCompletedArrival {
                onArrival()
                await TodayArrivalDirector.run(
                    reduceMotion: reduceMotion,
                    gaugeCount: fold.gauges.count
                ) { phase = $0 }
                onArrivalCompleted()
            } else {
                phase = .idle
            }
            await loadTelemetryEnrichments()
        }
    }

    private func loadTelemetryEnrichments() async {
        guard let tokenProvider else { return }
        guard let token = try? await tokenProvider() else { return }

        // The week's sessions as Plan counts them, for Régularité's ring.
        let weeks = SharpitWeeks(offsets: PlanStore.offsets)
        let weekStart = weeks.weekStart(forOffset: weeks.offset(forWeekContaining: foldDay))
        if let weekEnd = weeks.calendar.date(byAdding: .day, value: 6, to: weekStart),
           let nextWeek = weeks.calendar.date(byAdding: .day, value: 7, to: weekStart),
           let planned = try? await PlannedSessionClient().plannedSessions(from: weekStart, to: weekEnd, token: token) {
            let recorded = (try? await ActivityClient().activities(from: weekStart, to: nextWeek, token: token)) ?? []
            weekTotals = PlanWeekTotals(PlanEntryBuilder.entries(
                planned: planned,
                activities: recorded.filter { $0.date >= weekStart && $0.date < nextWeek },
                calendar: weeks.calendar
            ))
        }

        // The night against its target, said with the sleep ring.
        if let signalClient,
           let sleep = try? await signalClient.sleep(trainingDayId: fold.trainingDayId, token: token) {
            tonight = fold.trainingDayId == TrainingDayId.today() && TonightReadout.isWorthShowing(sleep) ? sleep : nil
            let delta = sleep.targetDeltaMin ?? (sleep.durationMin.map { $0 - sleep.targetMin })
            if let delta {
                if delta < -0.5 {
                    sleepOverrideCaption = String(localized: "Manque · \(SleepReadout.duration(abs(delta)))")
                } else {
                    sleepOverrideCaption = String(localized: "Objectif · Atteint")
                }
            }
        } else if let profile = try? await AthleteProfileClient().athleteProfile(token: token),
                  let targetMin = profile.sleepTargetMinutes, targetMin > 0,
                  let sleepGauge = fold.gauges.first(where: { $0.key == .sleep }),
                  let caption = sleepGauge.caption,
                  let durationMin = parseDurationMinutes(from: caption) {
            let delta = Double(durationMin - targetMin)
            if delta < -0.5 {
                sleepOverrideCaption = String(localized: "Manque · \(SleepReadout.duration(abs(delta)))")
            } else {
                sleepOverrideCaption = String(localized: "Objectif · Atteint")
            }
        }
    }

    private func parseDurationMinutes(from text: String) -> Int? {
        var totalMinutes = 0
        var foundAny = false

        if let hRange = text.range(of: #"\b(\d+)\s*h"#, options: .regularExpression) {
            let match = String(text[hRange])
            let digits = match.filter(\.isNumber)
            if let h = Int(digits) {
                totalMinutes += h * 60
                foundAny = true
            }
        }

        if let mRange = text.range(of: #"h\s*(\d+)"#, options: .regularExpression) {
            let match = String(text[mRange])
            let digits = match.filter(\.isNumber)
            if let m = Int(digits) {
                totalMinutes += m
                foundAny = true
            }
        } else if let minRange = text.range(of: #"\b(\d+)\s*min"#, options: .regularExpression) {
            let match = String(text[minRange])
            let digits = match.filter(\.isNumber)
            if let m = Int(digits) {
                totalMinutes += m
                foundAny = true
            }
        }

        return foundAny ? totalMinutes : nil
    }


    private func show(_ page: TodayPage) {
        selectedPreview = nil
        selectedBrick = nil
        selectedDoneBrick = nil
        switch page {
        case .overview:
            openedSignal = nil
            openedNutrition = nil
        case .sleep:
            openedNutrition = nil
            openedSignal = signalClient == nil ? nil : .sleep
        case .nutrition, .foodScan, .foodDescribe:
            openedSignal = nil
            guard features.isOn(.nutrition) else {
                openedNutrition = nil
                return
            }
            openedNutrition = switch page {
            case .foodScan: .scan
            case .foodDescribe(let seed): .describe(seed)
            default: .day
            }
        }
    }

    private func openNutrition(_ phase: NutritionTodayStore.Phase) {
        switch phase {
        case .loaded, .empty, .failed: openedNutrition = .day
        case .loading: break
        }
    }

    private var foldDay: Date { TrainingDayId.date(fold.trainingDayId) ?? .now }

    @ViewBuilder
    private func nutritionDetail(for destination: NutritionDestination) -> some View {
        switch destination {
        case .day:
            if let nutritionClient, let tokenProvider {
                NutritionView(client: nutritionClient, tokenProvider: tokenProvider, day: foldDay, modelContext: modelContext)
            }
        case .scan:
            if let nutritionClient, let tokenProvider {
                NutritionView(client: nutritionClient, tokenProvider: tokenProvider, day: foldDay, opensAdd: .scan, modelContext: modelContext)
            }
        case .describe(let seed):
            if let nutritionClient, let tokenProvider {
                NutritionView(client: nutritionClient, tokenProvider: tokenProvider, day: foldDay, opensAdd: .describe(seed), modelContext: modelContext)
            }
        }
    }

    @ViewBuilder
    private func signalDetail(for key: V1TodaySignalKey) -> some View {
        if let signalClient, let tokenProvider {
            switch key {
            case .sleep:
                SleepView(client: signalClient, tokenProvider: tokenProvider, day: foldDay)
            case .recovery:
                RecoveryView(client: signalClient, tokenProvider: tokenProvider, day: foldDay)
            case .effort, .adaptation, .stress:
                EmptyView()
            }
        }
    }

    /// Reads the plan for the day to find what Today's line leaves out. Nil without a token
    /// or a session id — there is then nothing to look up.
    private func breakdownLoader(for preview: PlannedSessionPreview) -> (() async -> V1PlannedSessionBreakdown?)? {
        guard let tokenProvider, let sessionId = preview.sessionId else { return nil }
        let day = TrainingDayId.date(fold.trainingDayId) ?? .now
        return {
            guard let token = try? await tokenProvider(),
                  let sessions = await PlannedDayRead.shared.sessions(on: day, token: token)
            else { return PlannedSessionClient().storedPlannedSession(id: sessionId)?.breakdown }
            let breakdown = PlannedSessionPreview.breakdown(of: sessionId, in: sessions)
            if let breakdown, let data = try? JSONEncoder().encode(breakdown) {
                ActivityDiskCache.shared.write(data, .plannedBreakdown, id: sessionId)
            } else {
                ActivityDiskCache.shared.remove(.plannedBreakdown, id: sessionId)
            }
            return breakdown
        }
    }

    /// Today's card has no prescription payload — load it from the plan so muscu can be followed.
    private func strengthPrescriptionLoader(for preview: PlannedSessionPreview) -> (() async -> JSONValue?)? {
        guard let tokenProvider, let sessionId = preview.sessionId, preview.strengthPrescription == nil else { return nil }
        let day = TrainingDayId.date(fold.trainingDayId) ?? .now
        return {
            guard let token = try? await tokenProvider(),
                  let sessions = await PlannedDayRead.shared.sessions(on: day, token: token)
            else { return PlannedSessionClient().storedPlannedSession(id: sessionId)?.strengthPrescription }
            return sessions.first(where: { $0.id == sessionId })?.strengthPrescription
        }
    }

    private var guidedFinishContext: GuidedStrengthFinishContext? {
        guard let tokenProvider else { return nil }
        return GuidedStrengthFinishContext(
            client: ActivityClient(),
            linker: PlannedSessionClient(),
            tokenProvider: tokenProvider,
            onFinished: { _ in
                selectedPreview = nil
                selectedBrick = nil
                toastCenter?.show(
                    String(localized: "Séance muscu enregistrée"),
                    symbol: "checkmark.circle.fill",
                    tone: .success,
                    autoDismissAfter: 3.0
                )
                // Résumé reads the day again from it, and Plan and Activité follow.
                router.noteActivitiesChanged()
            }
        )
    }

    /// The breakdown read the last time this session was opened, so the drawer opens on it.
    /// Today's line names the legs; their steps are in the plan.
    private func brickLoader(for brick: PlannedBrickPreview) -> (() async -> PlannedBrickPreview?)? {
        guard let tokenProvider else { return nil }
        let day = TrainingDayId.date(fold.trainingDayId) ?? .now
        return {
            let kept = { () -> PlannedBrickPreview? in
                let stored = PlannedSessionClient()
                return brick.refreshed(from: brick.legs.compactMap { $0.sessionId.flatMap(stored.storedPlannedSession(id:)) })
            }
            guard let token = try? await tokenProvider(),
                  let sessions = await PlannedDayRead.shared.sessions(on: day, token: token)
            else { return kept() }
            return brick.refreshed(from: sessions)
        }
    }

    /// Today's line holds the session's display only; the plan as last kept holds all of it —
    /// steps, weather, prescription — so the drawer opens whole (the athlete's remark, 2026-11-29).
    private func wholePreview(_ preview: PlannedSessionPreview) -> PlannedSessionPreview {
        guard let sessionId = preview.sessionId,
              let stored = PlannedSessionClient().storedPlannedSession(id: sessionId)
        else { return preview }
        return PlannedSessionPreview(session: stored, isExpertReading: isExpertReading)
    }

    private func storedBreakdown(for preview: PlannedSessionPreview) -> V1PlannedSessionBreakdown? {
        guard let sessionId = preview.sessionId,
              let stored = ActivityDiskCache.shared.read(.plannedBreakdown, id: sessionId)
        else { return nil }
        return try? JSONDecoder().decode(V1PlannedSessionBreakdown.self, from: stored.data)
    }

    /// Nil without a token: a fixture-backed Today has nothing to link against.
    private var linkContext: SessionLinkContext? {
        guard let tokenProvider else { return nil }
        return SessionLinkContext(
            referenceDate: TrainingDayId.date(fold.trainingDayId) ?? .now,
            activities: ActivityClient(),
            linker: PlannedSessionClient(),
            tokenProvider: tokenProvider,
            onLinked: {
                selectedPreview = nil
                toastCenter?.show(
                    String(localized: "Séance liée"),
                    symbol: "link",
                    tone: .success,
                    autoDismissAfter: 3.0
                )
                onSessionLinked()
            }
        )
    }

    /// Everything under the date: the verdict on the wash, the scores, the day's sessions, then
    /// what asks for an answer.
    private var sheet: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let race = fold.race {
                TodayRaceLink(race: race, tokenProvider: tokenProvider)
                    .padding(.horizontal, SharpitSpacing.lg)
                    .padding(.top, SharpitSpacing.lg)
                    .arrived(phase.showsPlate)
            }
            VerdictHero(plate: fold.plate, revealed: phase.showsPlate)

            if let store = activityStatusStore, store.current != .active, store.phase != .loading {
                ActivityStatusAlertLine(status: store.current)
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, SharpitSpacing.lg)
                    .padding(.bottom, SharpitSpacing.md)
                    .arrived(phase.showsPlate)
            }

            ResumeScoreRow(
                gauges: fold.isPlateOnly ? OvernightGaugeModel.placeholders : fold.gauges,
                nutritionPercent: ResumeScoreReadout.nutritionPercent(nutritionDay),
                // The column is the feature's, not the read's: a day turned to keeps it, empty until read.
                showsNutrition: features.isOn(.nutrition),
                week: regularity == nil ? nil : weekTotals,
                consistency: regularity,
                sleepOverrideCaption: sleepOverrideCaption,
                pulseScores: pulseScores,
                animated: !hasCompletedArrival,
                onSelect: signalClient == nil ? nil : { openedSignal = $0 },
                onOpenNutrition: nutrition.map { store in { openNutrition(store.phase) } },
                onOpenRegularity: { router.openPlan(on: foldDay) }
            )
            .arrived(phase.showsGauges)

            VStack(alignment: .leading, spacing: SharpitSpacing.md) {
                evidenceSection
                    .arrived(phase.showsSession)

                if let freshReview {
                    WeekReviewHomeCard(review: freshReview) { router.open(.weeklyReview) }
                        .arrived(phase.showsSession)
                }

                if let proposal = fold.morningProposal {
                    MorningProposalCard(proposal: proposal, onCheckIn: onCheckIn, onAnswer: onAnswerProposal)
                        .transition(.opacity.combined(with: .move(edge: .top)))
                }

                if let horizon = fold.planHorizon {
                    PlanHorizonCard(horizon: horizon) { router.open(.planGenerator) }
                }

                if let conflict = fold.travelConflict {
                    TravelConflictCard(conflict: conflict) { router.openTravelConflict(conflict) }
                }

                if let tonight {
                    CliniqueDivider().padding(.horizontal, -SharpitSpacing.lg)
                    TonightSection(sleep: tonight) { openedSignal = .sleep }
                        .padding(.top, SharpitSpacing.xxs)
                        .arrived(phase.showsGauges)
                }

                if features.isOn(.nutrition), let nutrition {
                    CliniqueDivider().padding(.horizontal, -SharpitSpacing.lg)
                    ResumeNutritionSection(phase: nutrition.phase) { openNutrition(nutrition.phase) }
                        .padding(.top, SharpitSpacing.xxs)
                        .arrived(phase.showsGauges)
                }

                if !fold.timeline.isEmpty {
                    CliniqueDivider().padding(.horizontal, -SharpitSpacing.lg)
                    TodayTimelineStrip(events: fold.timeline)
                        .padding(.top, SharpitSpacing.xxs)
                        .arrived(phase.showsGauges)
                }
            }
            .padding(.horizontal, SharpitSpacing.lg)
            .padding(.top, 20)
            .padding(.bottom, SharpitSpacing.xl)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// The day's food log, once read.
    private var nutritionDay: V1NutritionDay? {
        if case .loaded(let day) = nutrition?.phase { return day }
        return nil
    }

    /// The week's regularity, when the athlete keeps that feature on.
    private var regularity: V1TodayConsistency? {
        guard features.isOn(.regularity), let consistency = fold.consistency, !consistency.days.isEmpty else { return nil }
        return consistency
    }

    @ViewBuilder
    private var evidenceSection: some View {
        if fold.isPlateOnly {
            // Unknown yet, not a rest day: hold the session's place until the day arrives.
            SessionPlate(session: .placeholder)
                .redacted(reason: .placeholder)
                .allowsHitTesting(false)
        } else if fold.sessions.isEmpty {
            RestDayPlate()
        } else {
            VStack(alignment: .leading, spacing: 0) {
                Text(fold.sessions.count > 1 ? "Séances du jour" : "Séance du jour")
                    .font(SharpitTypography.sectionTitle)
                    .tracking(SharpitTypography.sectionTitleTracking)
                    .foregroundStyle(SharpitColor.foreground)
                    .padding(.bottom, SharpitSpacing.xxs)
                ForEach(Array(fold.sessions.enumerated()), id: \.element.id) { index, session in
                    if index > 0 { CliniqueDivider() }
                    TodaySessionLink(
                        session: session,
                        showPriorityTag: SessionPriorityPolicy.showsTag(
                            sessionCount: fold.sessions.count,
                            priority: session.priority
                        ),
                        celebrateDone: sessionDoneCelebrations.contains(session.id),
                        tokenProvider: tokenProvider,
                        onOpenPreview: { selectedPreview = wholePreview($0) },
                        onOpenBrick: { selectedBrick = $0 },
                        onOpenDoneBrick: { selectedDoneBrick = $0 }
                    )
                }
            }
        }
    }
}


/// Today's session line, made openable.
///
/// The same rule as the plan, because it is the same object seen from another screen: a
/// session that was done opens its own record, a prescription opens the drawer. Today
/// carries no activity payload, so the detail screen loads it from the id.
private struct TodaySessionLink: View {
    let session: SessionCardModel
    let showPriorityTag: Bool
    let celebrateDone: Bool
    let tokenProvider: (() async throws -> String)?
    let onOpenPreview: (PlannedSessionPreview) -> Void
    let onOpenBrick: (PlannedBrickPreview) -> Void
    let onOpenDoneBrick: (DoneBrickPreview) -> Void

    private var plate: some View {
        SessionPlate(
            session: session,
            showPriorityTag: showPriorityTag,
            celebrateDone: celebrateDone
        )
    }

    /// A single done session opens its own record — only when the screen can actually fetch it.
    /// A fixture-backed Today has no token, and a link that dead-ends is worse than a plate that
    /// does not move.
    @ViewBuilder
    private var doneLink: some View {
        if let tokenProvider {
            NavigationLink {
                ActivityDetailView(
                    activity: session.id,
                    initialActivity: nil,
                    client: ActivityClient(),
                    tokenProvider: tokenProvider
                )
            } label: {
                plate
            }
            .buttonStyle(.sharpitPressable)
        } else {
            plate
        }
    }

    var body: some View {
        switch session.kind {
        case .done:
            // A brick opens as the chain it was, each leg beside its activity.
            if let brick = DoneBrickPreview(card: session) {
                Button { onOpenDoneBrick(brick) } label: { plate }
                    .buttonStyle(.sharpitPressable)
            } else {
                doneLink
            }
        case .planned:
            Button {
                // A brick opens as the chain it is, not as its first leg.
                if let brick = PlannedBrickPreview(card: session, date: nil) {
                    onOpenBrick(brick)
                } else {
                    onOpenPreview(PlannedSessionPreview(card: session))
                }
            } label: {
                plate
            }
            .buttonStyle(.sharpitPressable)
        }
    }
}

/// The race card, opening its session once there is one and the screen can fetch it.
private struct TodayRaceLink: View {
    let race: RaceMomentModel
    let tokenProvider: (() async throws -> String)?

    var body: some View {
        if let activityId = race.activityId, let tokenProvider {
            NavigationLink {
                ActivityDetailView(activity: activityId, client: ActivityClient(), tokenProvider: tokenProvider)
            } label: {
                RaceDayCard(race: race, opensSession: true)
            }
            .buttonStyle(.sharpitPressable)
        } else {
            RaceDayCard(race: race)
        }
    }
}

/// A day the server has nothing to read yet, on its mock-up: why, the scores as empty rings, and
/// the way to fill the page — a source to connect.
private struct TodayEmptyView: View {
    let empty: V1TodayEmpty
    /// Reads the plan's next session: a new account's first day has no data yet, but its plan.
    var tokenProvider: (() async throws -> String)?
    @Environment(ShellRouter.self) private var router: ShellRouter?
    @Environment(\.features) private var features
    @State private var nextSession: V1PlannedSessionItem?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                VStack(spacing: 10) {
                    CliniqueStatusPill(String(localized: "En attente de données"), status: .unknown)
                    Text(empty.title)
                        .font(SharpitTypography.system(size: 24, weight: .semibold, relativeTo: .title2))
                        .tracking(-0.5)
                        .foregroundStyle(SharpitColor.foreground)
                    if let message = empty.message {
                        Text(message)
                            .font(SharpitTypography.system(size: 16, weight: .regular, relativeTo: .callout))
                            .foregroundStyle(SharpitColor.slate)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, SharpitSpacing.lg)
                .padding(.top, SharpitSpacing.lg)
                .padding(.bottom, 20)
                ResumeScoreRow(gauges: OvernightGaugeModel.placeholders, showsNutrition: features.isOn(.nutrition))
                if let nextSession {
                    nextSessionCard(nextSession)
                        .padding(.horizontal, SharpitSpacing.lg)
                        .padding(.top, SharpitSpacing.lg)
                        .transition(.opacity)
                }
                VStack(alignment: .leading, spacing: 12) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Pour remplir cet écran")
                            .font(SharpitTypography.system(size: 14, weight: .regular, relativeTo: .footnote))
                            .foregroundStyle(SharpitColor.slate)
                        Text("Connecte ta montre")
                            .font(SharpitTypography.system(size: 17, weight: .semibold, relativeTo: .body))
                            .foregroundStyle(SharpitColor.foreground)
                        Text("Sommeil, récupération et séances arrivent seuls. Rien à saisir.")
                            .font(SharpitTypography.system(size: 15, weight: .regular, relativeTo: .subheadline))
                            .foregroundStyle(SharpitColor.slate)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    HStack(spacing: SharpitSpacing.md) {
                        if let router {
                            Button("Connecter") { router.openSettings(on: .sources) }
                                .buttonStyle(CliniqueButtonStyle(kind: .primary))
                        }
                        if let url = URL(string: empty.webURL) {
                            Link("Continuer sur le web", destination: url)
                                .font(SharpitTypography.system(size: 15, weight: .regular, relativeTo: .subheadline))
                                .foregroundStyle(SharpitColor.slate)
                        }
                    }
                }
                .cliniqueCard()
                .padding(.horizontal, SharpitSpacing.lg)
                .padding(.top, SharpitSpacing.lg)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.bottom, SharpitSpacing.lg)
            .cliniqueRisingSheet(wash: .neutral)
        }
        .cliniqueBackdropPage()
        .task { await loadNextSession() }
    }

    /// The first session ahead, what the plan holds before any night or activity is read.
    private func nextSessionCard(_ session: V1PlannedSessionItem) -> some View {
        Button {
            router?.openPlannedSession(id: session.id)
        } label: {
            HStack(spacing: SharpitSpacing.md) {
                Image(systemName: SharpitSportTone.symbolName(for: session.type ?? ""))
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(SharpitColor.foreground)
                    .frame(width: 44, height: 44)
                    .background(SharpitColor.tile, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                VStack(alignment: .leading, spacing: 3) {
                    Text(Self.nextLabel(session.date))
                        .font(SharpitTypography.system(size: 14, weight: .regular, relativeTo: .footnote))
                        .foregroundStyle(SharpitColor.slate)
                    Text(session.title ?? String(localized: "Séance prévue"))
                        .font(SharpitTypography.system(size: 17, weight: .semibold, relativeTo: .body))
                        .foregroundStyle(SharpitColor.foreground)
                        .lineLimit(2)
                    if let minutes = session.durationMin, minutes > 0 {
                        Text("\(minutes) min")
                            .font(SharpitTypography.meta)
                            .foregroundStyle(SharpitColor.slate)
                    }
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(SharpitTypography.label)
                    .foregroundStyle(SharpitColor.slate)
            }
            .cliniqueCard()
        }
        .buttonStyle(.sharpitPressable)
    }

    static func nextLabel(_ day: Date, calendar: Calendar = .current) -> String {
        if calendar.isDateInToday(day) { return String(localized: "Ta séance aujourd'hui") }
        if calendar.isDateInTomorrow(day) { return String(localized: "Ta première séance, demain") }
        return String(localized: "Ta première séance, \(PlanTimelineReadout.dayLabel(day, calendar: calendar))")
    }

    private func loadNextSession() async {
        guard let tokenProvider, let token = try? await tokenProvider() else { return }
        let today = Calendar.current.startOfDay(for: .now)
        // Two weeks: every session read is kept whole on the iPhone, so the next ones open offline.
        guard let end = Calendar.current.date(byAdding: .day, value: 14, to: today),
              let sessions = try? await PlannedSessionClient().plannedSessions(from: today, to: end, token: token)
        else { return }
        let next = sessions.filter { $0.completed != true }.min { $0.date < $1.date }
        SharpitMotion.run(SharpitMotion.reveal) { nextSession = next }
    }
}

/// Where Résumé's nutrition card leads.
private enum NutritionDestination: Hashable, Identifiable {
    case day
    /// Opened from the « Scanner un produit » widget: the day, its scanner already up.
    case scan
    /// Opened from Visual Intelligence: the day, « Décrire un repas » open on what it saw.
    case describe(String)

    var id: Self { self }
}

/// One read of a day's plan shared by everything Résumé's drawer asks of it at once (its steps,
/// its prescription, a brick's legs): they used to ask the same question two or three times.
actor PlannedDayRead {
    static let shared = PlannedDayRead()
    private var inFlight: [String: Task<[V1PlannedSessionItem]?, Never>] = [:]

    func sessions(on day: Date, token: String) async -> [V1PlannedSessionItem]? {
        let key = APIDate.dayString(day)
        if let running = inFlight[key] { return await running.value }
        let task = Task { try? await PlannedSessionClient().plannedSessions(from: day, to: day, token: token) }
        inFlight[key] = task
        let sessions = await task.value
        inFlight[key] = nil
        return sessions
    }
}
