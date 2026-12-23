import ClerkKit
import Network
import SwiftData
import SwiftUI

struct RootView: View {
    @Environment(Clerk.self) private var clerk
    @Environment(\.modelContext) private var modelContext

    /// Owned here so a surface can send the athlete to another tab — the regularity strip
    /// opening Plan, any "Discuter avec le coach" button opening Coach with its subject.
    @State private var router = ShellRouter()

    /// One client for reading the plan and for linking, so both share a session.
    private let plannedSessionClient = PlannedSessionClient()
    private let activityStatusClient = ActivityStatusClient()
    private let journalClient = JournalClient()
    private let wellnessClient = WellnessClient()
    private let sharpitClient = SharpitClient()
    /// One client for Profil, Seuils, Corps and the reading density, so they share a session.
    private let profileClient = AthleteProfileClient()
    /// Shared by Today, which sends on each sync, and Moi, where it is switched on.
    @State private var appleHealth = AppleHealthSource(reader: HealthKitReader(), client: SharpitClient())
    @State private var appleCalendar = AppleCalendarSource(client: SharpitClient())
    /// The reading density, read once and handed to every surface through the environment.
    @State private var displayMode = DisplayModeStore(client: AthleteProfileClient())
    /// The parts of SharpIt the athlete uses: a feature off has no tab, card or widget.
    @State private var features = FeatureStore(client: AthleteProfileClient())
    /// The app's one toast slot — a sync starting or failing, wherever the athlete is.
    @State private var toastCenter = SharpitToastCenter()
    /// The guided strength session running, reduced or not, across every tab.
    @State private var workoutDock = GuidedWorkoutDock()
    /// Push notification manager for Moment 1 (Wake / Morning verdict) APNs registration and routing.
    @State private var pushManager = PushNotificationManager.shared
    /// iOS asks once and never again: the athlete first reads what the notifications are for.
    @State private var showsNotificationPrimer = false
    @AppStorage("sharpit.notificationPrimerShown") private var notificationPrimerShown = false
    /// SharpIt Pro: the tier as the web states it, and every App Store transaction handed to
    /// the web to verify — listened to for as long as the app runs.
    @State private var pro: ProStore?
    /// The coach's inbox (web ADR-155): its messages since the athlete last read it badge Coach.
    @State private var coachInbox = CoachInboxStore()
    @Environment(\.scenePhase) private var scenePhase
    /// Nil in previews and demo hosts, which open no links.
    @Environment(IncomingLinkInbox.self) private var linkInbox: IncomingLinkInbox?
    @Environment(LaunchCurtain.self) private var launchCurtain: LaunchCurtain?
    #if DEBUG
    @AppStorage(SteelPreview.key) private var showsSteel = SteelPreview.isOnAtFirst
    #endif

    var body: some View {
        shell
        // A tab turned off while showing, or a link to it, lands on Résumé.
        .onChange(of: router.selectedTab, initial: true) { _, tab in
            if tab == .body, !features.isOn(.health) { router.select(.today) }
            // A link or a notification opened another tab: Résumé is not what the splash waits on.
            if tab != .today { launchCurtain?.markReady() }
        }
        .onChange(of: features.prefs) { _, _ in
            if router.selectedTab == .body, !features.isOn(.health) { router.select(.today) }
            // The Journal hidden or shown again: its reminders follow at once.
            Task { await refreshDayCheckIns() }
        }
        .background(SharpitCanvasBackground())
        // Paramètres is a sheet over whichever tab is showing, opened from the avatar.
        // The sheet sits above this view's overlay, so the toast host is mounted again
        // inside it — otherwise sync / connect toasts hide behind Paramètres.
        // The next-morning check, over whichever tab is showing (web ADR-181).
        .sheet(item: $router.pendingMorningCheck) { check in
            MorningZoneCheckSheet(check: check, tokenProvider: liveToken) { focus in
                router.open(.adapt(focus: focus))
            }
        }
        .sheet(isPresented: settingsSheet) {
            SettingsView(
                appleHealth: appleHealth,
                appleCalendar: appleCalendar,
                syncClient: sharpitClient,
                profileClient: profileClient,
                displayMode: displayMode,
                features: features,
                tokenProvider: liveToken,
                modelContext: modelContext,
                openingOn: router.settingsRoute
            )
            .environment(toastCenter)
            .overlay(alignment: .top) { SharpitToastHost(center: toastCenter) }
        }
        .overlay(alignment: .top) { SharpitToastHost(center: toastCenter) }
        // A write retried in the background and still refused: said once, wherever the athlete is.
        .onChange(of: SharpitWriteFailures.shared.latest) { _, failure in
            guard let failure else { return }
            toastCenter.show(failure.message, symbol: "exclamationmark.triangle.fill", tone: .error, autoDismissAfter: 4)
        }
        .onChange(of: PushNotificationManager.shared.foregroundNotice) { _, notice in
            guard let notice else { return }
            toastCenter.show(notice.line, symbol: "bell", tone: .info, autoDismissAfter: 4)
        }
        .onChange(of: SharpitWriteFailures.shared.kept) { _, _ in
            toastCenter.show(
                String(localized: "Hors ligne : c'est gardé, l'envoi se fera tout seul."),
                symbol: "iphone.and.arrow.forward", tone: .info, autoDismissAfter: 3
            )
        }
        .task { await sendKeptWrites() }
        .tint(SharpitColor.primary)
        .environment(router)
        .environment(toastCenter)
        // Read once for the whole app: every surface that shows a technical figure asks this
        // rather than the profile (ADR 0006).
        .environment(\.displayMode, displayMode)
        .environment(\.features, features)
        .environment(pro)
        // A session's activity left by a launch that died mid-session would stay on the lock screen.
        .onAppear {
            ExerciseMotionLibrary.warmUp()
            // A session the app was killed in comes back in the bar, its sets kept.
            workoutDock.restore(finish: GuidedStrengthFinishContext(
                client: ActivityClient(),
                linker: PlannedSessionClient(),
                tokenProvider: liveToken,
                onFinished: { _ in router.noteActivitiesChanged() }
            ))
            GuidedStrengthRestLiveActivityController.shared.endOrphans(sessionIsActive: workoutDock.active != nil)
        }
        .sheet(isPresented: $showsNotificationPrimer, onDismiss: { notificationPrimerShown = true }) {
            NotificationPrimerSheet {
                notificationPrimerShown = true
                showsNotificationPrimer = false
                Task {
                    _ = await pushManager.requestAuthorization()
                    await pushManager.syncDeviceTokenIfNeeded(tokenProvider: liveToken, client: sharpitClient)
                }
            } onLater: {
                notificationPrimerShown = true
                showsNotificationPrimer = false
            }
        }
        .task {
            let store = pro ?? ProStore(tokenProvider: liveToken)
            pro = store
            await store.load()
            await store.listenForTransactions()
        }
        .task(id: clerk.user?.id) {
            appleHealth.bind(userId: clerk.user?.id)
            appleCalendar.bind(userId: clerk.user?.id)
            if let token = try? await liveToken(),
               await AppleCalendarSync.shared.migrateLegacyPlanCalendarSync(
                   calendarLinker: sharpitClient,
                   token: token
               ) {
                appleCalendar.adoptLegacyMigration()
            }
        }
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active else { return }
            ReviewPrompt.noteUse()
            Task { await SharpitOutbox.shared.flush() }
            Task(priority: .utility) { await ProductEventClient.send(.appOpened, tokenProvider: liveToken) }
            pushManager.clearIconBadge()
            Task { await PlanDayLiveActivityTokens.endStartedSessions() }
            Task { await refreshSessionReminders() }
            Task { await refreshDayCheckIns() }
            Task { await refreshWindDown() }
            // The tier too: a purchase made on the web, a renewal or an expiry while away.
            Task {
                await pro?.drainUnfinished()
                await pro?.load()
            }
            Task(priority: .utility) { await WidgetSnapshotPublisher.refreshLatestActivity(tokenProvider: liveToken) }
            Task { await coachInbox.refresh(token: liveToken) }
            // The pages too: one hidden or shown on the web while away.
            Task { await features.load(tokenProvider: liveToken) }
        }
        .task {
            // Open a cold-launch tap before any network work — otherwise the athlete sits on
            // the default tab while prefs load and thinks the notification did nothing.
            openPendingNotificationIfNeeded()
            Task(priority: .utility) { await WidgetSnapshotPublisher.refreshLatestActivity(tokenProvider: liveToken) }
            Task(priority: .utility) { await ProductEventClient.send(.appOpened, tokenProvider: liveToken) }

            // Read here, on the main actor: the `async let` below runs off it.
            // Only while the athlete has not switched SharpIt's notifications off.
            let pushEnabled = pushManager.isEnabledByAthlete
            let notificationStatus = await pushManager.authorizationStatus()
            let needsPrimer = pushEnabled && !notificationPrimerShown && notificationStatus == .notDetermined
            async let modeLoad: () = displayMode.load(tokenProvider: liveToken)
            async let featuresLoad: () = features.load(tokenProvider: liveToken)
            async let languageSync: () = AppLanguage.syncToProfile(client: AthleteProfileClient(), tokenProvider: liveToken)
            async let pushSetup: () = {
                // Never asked yet: the primer asks, once Résumé has arrived.
                guard pushEnabled, !needsPrimer else { return }
                _ = await pushManager.requestAuthorization()
                await pushManager.syncDeviceTokenIfNeeded(tokenProvider: liveToken, client: sharpitClient)
            }()
            _ = await (modeLoad, featuresLoad, languageSync, pushSetup)
            if needsPrimer {
                try? await Task.sleep(for: .seconds(1.5))
                showsNotificationPrimer = true
            }

            openPendingNotificationIfNeeded()
            await coachInbox.refresh(token: liveToken)
            await refreshSessionReminders()
            await refreshDayCheckIns()
            await refreshWindDown()
        }
        // The plan changed elsewhere (a coach proposal carried out): the reminders follow it.
        .onChange(of: router.calendarRevision) { _, _ in
            Task { await refreshSessionReminders() }
            Task { await refreshWindDown() }
        }
        // Just linked: the plan lands in the calendar now, not at the next return to the app.
        .onChange(of: appleCalendar.linkRevision) { _, _ in Task { await refreshAppleCalendar() } }
        .onChange(of: pushManager.deviceToken) { _, newToken in
            if newToken != nil {
                Task {
                    await pushManager.syncDeviceTokenIfNeeded(tokenProvider: liveToken, client: sharpitClient)
                }
            }
        }
        // Token, not destination: two identical taps (e.g. `/plan`) must each open again.
        .onChange(of: pushManager.pendingDeliveryToken, initial: true) { _, _ in
            openPendingNotificationIfNeeded()
            // A push the coach sent also lands in its inbox.
            Task { await coachInbox.refresh(token: liveToken) }
        }
        // Heard by the app, so a link that arrived before the tabs did is still followed.
        .onChange(of: linkInbox?.pending, initial: true) { _, _ in
            if let url = linkInbox?.take() { handleIncomingURL(url) }
        }
        // Dates follow the app's language, not the device's: left to the device locale the
        // date strips rendered "M T W T F S S" under French copy.
        .environment(\.locale, AppLanguage.locale)
        .environment(coachInbox)
        .modifier(LiquidTabBarModifier())
    }

    /// Paramètres, unless the steel design is on: its shell has its own page for them.
    private var settingsSheet: Binding<Bool> {
        #if DEBUG
        if showsSteel { return .constant(false) }
        #endif
        return Bindable(router).isShowingSettings
    }

    /// The app's own shape: five tabs, or the steel design while it is being built (`docs/adr/0085`).
    @ViewBuilder
    private var shell: some View {
        #if DEBUG
        if showsSteel {
            SteelShell(
                sharpit: sharpitClient, sessions: plannedSessionClient, activities: ActivityClient(),
                status: activityStatusClient, wellness: wellnessClient, trips: CoachMemoryClient(),
                me: SteelMeServices(appleHealth: appleHealth, appleCalendar: appleCalendar, displayMode: displayMode, features: features),
                syncing: sharpitClient, appleHealth: appleHealth,
                tokenProvider: liveToken, modelContext: modelContext, shipped: page(of:)
            )
            .modifier(SteelWorkoutHost(dock: workoutDock))
        } else {
            tabs
        }
        #else
        tabs
        #endif
    }

    #if DEBUG
    @ViewBuilder
    private func page(of tab: ShellTab) -> some View {
        switch tab {
        case .today: todayPage
        case .plan: planPage
        case .coach: coachPage
        case .activity: activityPage
        case .body: bodyPage
        }
    }
    #endif

    private var tabs: some View {
        TabView(selection: Binding(get: { router.selectedTab }, set: { router.tabBarSelected($0) })) {
            Tab(value: ShellTab.today) {
                todayPage
            } label: {
                SharpitTabLabel(String(localized: "Résumé"), systemImage: "house")
            }
            Tab(value: ShellTab.plan) {
                planPage
            } label: {
                SharpitTabLabel(ShellDestination.plan.title, systemImage: ShellDestination.plan.systemImage)
            }
            Tab(value: ShellTab.coach) {
                coachPage
            } label: {
                SharpitTabLabel(ShellDestination.coach.title, systemImage: ShellDestination.coach.systemImage)
            }
            .badge(coachInbox.unreadCount)
            Tab(value: ShellTab.activity) {
                activityPage
            } label: {
                SharpitTabLabel(ShellDestination.activity.title, systemImage: ShellDestination.activity.systemImage)
            }
            if features.isOn(.health) {
                Tab(value: ShellTab.body) {
                    bodyPage
                } label: {
                    SharpitTabLabel(ShellDestination.body.title, systemImage: ShellDestination.body.systemImage)
                }
            }
        }
        .tabViewStyle(.sidebarAdaptable)
        .modifier(GuidedWorkoutDockHost(dock: workoutDock))
    }

    private var todayPage: some View {
        TodayView(
            client: SharpitClient(),
            tokenProvider: liveToken,
            modelContext: modelContext,
            activityStatusClient: activityStatusClient,
            journalClient: journalClient,
            wellnessClient: wellnessClient,
            signalClient: sharpitClient,
            nutritionClient: sharpitClient,
            syncClient: sharpitClient,
            appleHealth: appleHealth
        )
        .sharpitRegularColumn()
        .sharpitWideBackdrop()
    }

    private var planPage: some View {
        PlanView(
            client: plannedSessionClient,
            linker: plannedSessionClient,
            activityClient: ActivityClient(),
            tokenProvider: liveToken
        )
    }

    private var coachPage: some View {
        CoachView(
            client: CoachChatClient(),
            conversations: CoachConversationClient(),
            quota: CoachQuotaClient(),
            sessions: plannedSessionClient,
            activities: ActivityClient(),
            tokenProvider: liveToken
        )
        .sharpitRegularColumn()
    }

    private var activityPage: some View {
        ActivityView(
            client: ActivityClient(),
            tokenProvider: liveToken
        )
        .sharpitRegularColumn()
    }

    private var bodyPage: some View {
        SanteView(
            profileClient: profileClient,
            recoveryClient: sharpitClient,
            tokenProvider: liveToken,
            modelContext: modelContext
        )
        .sharpitRegularColumn()
    }

    @MainActor
    private func liveToken() async throws -> String {
        try await AuthSession.liveToken()
    }

    /// What was changed without a network goes out when it comes back; the screens then read again
    /// what the server made of it.
    private func sendKeptWrites() async {
        let toast = toastCenter
        let router = router
        SharpitOutbox.shared.connect(
            token: { try await AuthSession.liveToken() },
            onKept: {
                Task { @MainActor in
                    SharpitWriteFailures.shared.reportKept()
                }
            },
            onOutcome: { outcome in
                Task { @MainActor in
                    router.noteActivitiesChanged()
                    toast.show(
                        Self.outboxMessage(outcome),
                        symbol: outcome.refused > 0 ? "exclamationmark.triangle.fill" : "checkmark.circle.fill",
                        tone: outcome.refused > 0 ? .error : .success,
                        autoDismissAfter: 3
                    )
                }
            }
        )
        for await path in NWPathMonitor() where path.status == .satisfied {
            await SharpitOutbox.shared.flush()
        }
    }

    nonisolated static func outboxMessage(_ outcome: SharpitOutbox.Outcome) -> String {
        if outcome.refused > 0 { return String(localized: "Un changement fait hors ligne n'a pas pu être gardé.") }
        return outcome.sent == 1
            ? String(localized: "Ton changement fait hors ligne est envoyé.")
            : String(localized: "Tes \(outcome.sent) changements faits hors ligne sont envoyés.")
    }

    /// Session reminders are local: rescheduled from the plan on launch, on each return and
    /// whenever the plan changes, so a session moved or done never rings.
    private func refreshSessionReminders() async {
        await SessionReminderScheduler.shared.refresh(
            isEnabledOnPhone: pushManager.isEnabledByAthlete,
            profiles: profileClient,
            plan: plannedSessionClient,
            tokenProvider: liveToken
        )
        await refreshAppleCalendar()
    }

    /// Apple Calendar: busy when enabled; plan sessions written as soon as it is linked (ADR 0016).
    private func refreshAppleCalendar() async {
        await AppleCalendarSync.shared.refresh(
            plan: plannedSessionClient,
            tokenProvider: liveToken,
            sourcePrefsClient: sharpitClient,
            sessionWriter: plannedSessionClient,
            busyClient: sharpitClient,
            calendarLinker: sharpitClient
        )
    }

    /// Callers: RootView. API: dayCheckIns prefs. User: fix all — P2 check-ins.
    private func refreshDayCheckIns() async {
        await DayCheckInReminderScheduler.shared.refresh(
            isEnabledOnPhone: pushManager.isEnabledByAthlete,
            profiles: profileClient,
            tokenProvider: liveToken,
            journalIsOn: features.isOn(.journal)
        )
    }

    /// Tonight's wind-down reminder, from the server's bedtime and tomorrow's session.
    private func refreshWindDown() async {
        await WindDownReminderScheduler.shared.refresh(
            isEnabledOnPhone: pushManager.isEnabledByAthlete,
            profiles: profileClient,
            tokenProvider: liveToken
        )
    }

    private func openPendingNotificationIfNeeded() {
        if let destination = pushManager.consumePendingDestination() {
            router.open(destination)
        }
    }

    private func handleIncomingURL(_ url: URL) {
        switch IncomingLink.parse(url) {
        case .oauthCallback(let provider, let status):
            handleOAuthCallback(provider: provider, status: status)
        case .tab(let tab):
            router.open(.tab(tab))
        case .settings(let route):
            router.openSettings(on: route)
        case .activity(let id):
            router.openActivity(id: id)
        case .plannedSession(let id):
            router.openPlannedSession(id: id)
        case .goals:
            router.open(.goals)
        case .today(let page):
            router.openToday(page)
        case nil:
            break
        }
    }

    /// Universal-link return when the OAuth sheet did not swallow the callback (Safari / cold open).
    private func handleOAuthCallback(provider: String, status: String?) {
        guard let source = DisconnectableSource(rawValue: provider), source.connectsViaOAuthHandoff else {
            return
        }
        let outcome = ProviderOAuthConnectOutcome(status: status)
        toastCenter.show(
            outcome.message(for: source),
            symbol: outcome.symbol,
            tone: outcome.tone,
            autoDismissAfter: outcome.toastDuration
        )
        guard outcome == .connected else { return }
        Task {
            do {
                let token = try await liveToken()
                _ = try await sharpitClient.sync(token: token)
            } catch {
                toastCenter.show(
                    SharpitErrorGuidance.message(for: error, subject: String(localized: "La synchronisation")),
                    symbol: "exclamationmark.triangle",
                    tone: .error,
                    autoDismissAfter: 4
                )
            }
        }
    }
}

private struct LiquidTabBarModifier: ViewModifier {
    @ViewBuilder
    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content.tabBarMinimizeBehavior(.onScrollDown)
        } else {
            content
                .toolbarBackground(.thinMaterial, for: .tabBar)
                .toolbarBackground(.visible, for: .tabBar)
        }
    }
}

/// What SharpIt's notifications are for, before iOS's own question — asked once.
private struct NotificationPrimerSheet: View {
    let onEnable: () -> Void
    let onLater: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: SharpitSpacing.md) {
            Text("Je te préviens au bon moment")
                .font(SharpitTypography.sectionTitle)
                .tracking(SharpitTypography.sectionTitleTracking)
                .foregroundStyle(SharpitColor.foreground)
                .accessibilityAddTraits(.isHeader)
            Text("La décision du matin et un rappel avant ta séance. Tu choisis lesquelles dans Paramètres.")
                .font(SharpitTypography.body)
                .foregroundStyle(SharpitColor.slate)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Button(action: onEnable) {
                Text("Activer les notifications").frame(maxWidth: .infinity)
            }
            .buttonStyle(CliniqueButtonStyle(kind: .primary, isLarge: true))
            Button(action: onLater) {
                Text("Plus tard").frame(maxWidth: .infinity)
            }
            .buttonStyle(CliniqueButtonStyle(kind: .plain))
        }
        .padding(SharpitSpacing.pageInset)
        .presentationDetents([.height(300)])
        .presentationDragIndicator(.visible)
        .sharpitSheet()
    }
}
