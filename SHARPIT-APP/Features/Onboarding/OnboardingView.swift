import SwiftUI

/// The first-login wizard, shown full screen after sign-up and before the tabs.
///
/// The dial and the docked actions stay put; the title and the step's body push/pop together
/// like a NavigationStack page (forward ← from the trailing edge, back → from the leading).
struct OnboardingView: View {
    @Bindable var store: OnboardingStore
    @State private var scrollProxy: ScrollViewProxy?
    @State private var isShowingProPaywall = false
    @State private var isAskingReset = false
    /// Its own toast: signed out, the wizard stands under no root that has one.
    @State private var toasts = SharpitToastCenter()
    @Environment(ProStore.self) private var pro: ProStore?
    let appleHealth: AppleHealthSource
    let appleCalendar: AppleCalendarSource
    let tokenProvider: () async throws -> String
    /// Called once the wizard is finished — the gate then shows Résumé.
    let onFinished: () -> Void

    init(
        store: OnboardingStore,
        appleHealth: AppleHealthSource,
        appleCalendar: AppleCalendarSource = AppleCalendarSource(client: SharpitClient()),
        tokenProvider: @escaping () async throws -> String,
        onFinished: @escaping () -> Void
    ) {
        self.store = store
        self.appleHealth = appleHealth
        self.appleCalendar = appleCalendar
        self.tokenProvider = tokenProvider
        self.onFinished = onFinished
    }

    var body: some View {
        ZStack {
            Group {
                switch store.phase {
                case .loading:
                    // Only the files on the iPhone are read here: the gate's splash has just
                    // gone, a second one would flash for nothing.
                    Color.clear
                case .steps:
                    steps
                        .transition(.opacity)
                case .bootstrap:
                    // Finished: straight to Résumé, whose own arrival is the welcome.
                    Color.clear
                        .task { onFinished() }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .sharpitRegularColumn()
            // The week stays behind the paywall, out of reach until Pro.
            .blur(radius: isShowingProPaywall ? 12 : 0)
            .animation(SharpitMotion.reveal, value: isShowingProPaywall)
        }
        .cliniqueSheet(wash: .good, height: 220)
        .overlay(alignment: .top) { SharpitToastHost(center: toasts) }
        // The steps say their own failures there too (`OnboardingSourcesStep`).
        .environment(toasts)
        // A failure is the wizard's toast, never a line added above the button.
        .onChange(of: store.error) { _, error in
            guard let error else { return }
            toasts.show(error, symbol: "exclamationmark.triangle", tone: .error, autoDismissAfter: 4)
        }
        .animation(SharpitMotion.reveal, value: store.phase)
        .task { await store.load() }
        // Shaken, on any page of the wizard and nowhere else: start over, after a yes.
        .onReceive(NotificationCenter.default.publisher(for: .sharpitDeviceShaken)) { _ in
            if store.phase == .steps { isAskingReset = true }
        }
        .alert(String(localized: "Réinitialiser le parcours ?"), isPresented: $isAskingReset) {
            Button(String(localized: "Réinitialiser"), role: .destructive) { store.resetJourney() }
            Button(String(localized: "Annuler"), role: .cancel) {}
        } message: {
            Text("Toutes tes réponses gardées sur cet iPhone sont effacées et tu reviens à l'accueil.")
        }
        .onChange(of: store.firstWeekNeedsPro) { _, needsPro in
            if needsPro { isShowingProPaywall = true }
        }
        .sheet(isPresented: $isShowingProPaywall) {
            if let pro {
                SharpitProPaywallSheet(
                    store: pro,
                    sessions: store.firstWeekSessions,
                    onSubscribed: {
                        isShowingProPaywall = false
                        Task { await store.advance(from: .firstWeek) }
                    }
                )
            }
        }
    }

    private var steps: some View {
        VStack(spacing: 0) {
            OnboardingHeader(store: store)

            ZStack {
                VStack(spacing: 0) {
                    OnboardingTitle(title: store.title, intro: store.intro)
                    OnboardingPage(onScrollProxyChange: { scrollProxy = $0 }) { stepContent }
                }
                .id(store.step)
                .transition(OnboardingStepSlide(store: store))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .clipped()
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 0) {
                // « Où tu en es » docks its one staircase over the button.
                if store.step == .practice {
                    OnboardingPracticeDock(store: store)
                }
                // A page answered by one tap has no button to dock.
                if !store.step.advancesOnChoice {
                    OnboardingActionBar(
                        store: store,
                        onOpenProModal: { isShowingProPaywall = true },
                        onHeldTap: { missing in
                            toasts.show(missing, symbol: "exclamationmark.circle", tone: .info, autoDismissAfter: 2)
                        }
                    )
                }
            }
        }
    }

    @ViewBuilder
    private var stepContent: some View {
        switch store.step {
        case .identity: OnboardingIdentityStep(draft: $store.identity)
        case .sports: OnboardingSportsStep(store: store)
        case .practice: OnboardingPracticeStep(store: store)
        case .week: OnboardingWeekStep(store: store)
        case .goal: OnboardingGoalStep(store: store)
        case .goalDetail: OnboardingGoalDetailStep(draft: $store.intention, sports: Set(store.sports))
        case .measures: OnboardingMeasuresStep(draft: $store.identity)
        case .account, .motivation, .equipment: EmptyView()
        case .injuries: OnboardingInjuriesStep(store: store)
        case .privacy: OnboardingPrivacyStep(consents: $store.consents)
        case .sources:
            OnboardingSourcesStep(
                appleHealth: appleHealth,
                appleCalendar: appleCalendar,
                tokenProvider: store.hasAccount ? tokenProvider : { try await store.token() },
                hasAccount: store.hasAccount,
                hasGuest: store.hasGuest,
                onAccountNeeded: store.requestAccount,
                onLinked: store.pullLinkedSources
            )
            .task {
                // The coach waits for the history Apple Santé is still sending.
                store.settleSources = { [appleHealth] in await appleHealth.waitForSend() }
            }
        case .firstWeek: OnboardingFirstWeekStep(store: store)
        }
    }
}

/// Horizontal page push/pop — edge is read for both views at animation time (not baked at insert).
/// Forward: new from the right, old exits left. Back: active exits right, previous from the left.
struct OnboardingStepSlide: Transition {
    var isMovingForward: () -> Bool

    init(forward: Bool) {
        self.isMovingForward = { forward }
    }

    init(store: OnboardingStore) {
        self.isMovingForward = { store.isMovingForward }
    }

    init(direction: @escaping () -> Bool) {
        self.isMovingForward = direction
    }

    func body(content: Content, phase: TransitionPhase) -> some View {
        let forward = isMovingForward()
        let distance: CGFloat = 440
        let offset: CGFloat = switch phase {
        case .willAppear:
            forward ? distance : -distance
        case .didDisappear:
            forward ? -distance : distance
        default:
            0
        }
        return content.offset(x: offset)
    }
}

/// The step's title and intro — slides with the page body.
private struct OnboardingTitle: View {
    let title: String
    let intro: String

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(SharpitTypography.system(size: 30, weight: .semibold, relativeTo: .largeTitle))
                .tracking(-0.6)
                .foregroundStyle(SharpitColor.foreground)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            if !intro.isEmpty {
                Text(intro)
                    .font(SharpitTypography.system(size: 17, weight: .regular, relativeTo: .body))
                    .foregroundStyle(SharpitColor.slate)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 24)
        .padding(.top, SharpitSpacing.md)
        .padding(.bottom, SharpitSpacing.md)
    }
}

/// What the step asks, scrolling between the title and the docked actions.
private struct OnboardingPage<Content: View>: View {
    var onScrollProxyChange: ((ScrollViewProxy) -> Void)? = nil
    @ViewBuilder let content: Content

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                content
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 24)
                    .padding(.bottom, SharpitSpacing.xl)
            }
            .scrollDismissesKeyboard(.interactively)
            .scrollIndicators(.hidden)
            .onAppear {
                onScrollProxyChange?(proxy)
            }
        }
    }
}

// MARK: - Header

/// Back, the way done as dashes — ink, done and current alike — and the position, or « Passer »
/// where a step can be skipped.
private struct OnboardingHeader: View {
    let store: OnboardingStore
    @State private var isConfirmingSignOut = false

    var body: some View {
        HStack(alignment: .center, spacing: 14) {
            Button {
                // With an account, leaving from the first step signs out: never on one tap.
                if store.backLeavesWizard, store.hasAccount {
                    isConfirmingSignOut = true
                } else {
                    store.goBack()
                }
            } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(SharpitColor.foreground)
                    .frame(width: 44, height: 44)
                    .sharpitGlassControl(in: Circle(), fallback: SharpitColor.tile)
            }
            .buttonStyle(.plain)
            .opacity(store.canGoBack ? 1 : 0.35)
            .disabled(!store.canGoBack || store.isBusy)
            .accessibilityLabel(String(localized: "Retour"))
            .confirmationDialog(
                String(localized: "Te déconnecter ?"),
                isPresented: $isConfirmingSignOut,
                titleVisibility: .visible
            ) {
                Button(String(localized: "Se déconnecter"), role: .destructive) { store.goBack() }
            } message: {
                Text("Tes réponses restent sur l'iPhone : tu reprendras ici en te reconnectant.")
            }

            HStack(spacing: 4) {
                ForEach(1...max(store.path.count, 1), id: \.self) { index in
                    Capsule()
                        .fill(index <= store.position ? SharpitColor.foreground : SharpitColor.divider)
                        .frame(height: 4)
                }
            }
            .animation(SharpitMotion.gaugeFill, value: store.position)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Étape \(store.position) sur \(store.path.count), \(store.step.label)")

            if store.step.allowsSkip {
                Button("Passer") { [step = store.step] in Task { await store.skip(from: step) } }
                    .font(SharpitTypography.system(size: 15, weight: .regular, relativeTo: .subheadline))
                    .foregroundStyle(SharpitColor.slate)
                    .frame(minHeight: 44)
                    .disabled(store.isBusy)
                    .accessibilityLabel("Passer cette étape")
            } else {
                Text("\(store.position) / \(store.path.count)")
                    .font(SharpitTypography.system(size: 14, weight: .regular, relativeTo: .footnote, digits: true))
                    .foregroundStyle(SharpitColor.slate)
                    .contentTransition(.numericText(value: Double(store.position)))
                    .accessibilityHidden(true)
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, SharpitSpacing.xs)
        .padding(.bottom, SharpitSpacing.xxs)
        .animation(SharpitMotion.selection, value: store.step)
    }
}

// MARK: - Actions

/// The step's primary action, docked over a fade, with the reason it is held when it is.
private struct OnboardingActionBar: View {
    let store: OnboardingStore
    var onOpenProModal: (() -> Void)? = nil
    /// The held button touched anyway: what is missing, said once in a toast.
    var onHeldTap: ((String) -> Void)? = nil
    @Environment(ProStore.self) private var pro: ProStore?

    var body: some View {
        // The generator's dock and button: a fade to the bottom edge, a button a touch taller.
        SharpitBareActions {
            Button { [step = store.step] in
                // The server decides: a Free athlete keeps one week a month (SHARPIT-WEBAPP ADR-193),
                // so the offer shows only once it refused this one.
                if step == .firstWeek, store.firstWeekNeedsPro, pro?.isPro != true {
                    onOpenProModal?()
                } else if step == .privacy, !acceptsAll {
                    // « Tout accepter et continuer »: the switches turn on, then the page is left.
                    store.consents.acceptAll()
                    Task { await store.advance(from: step) }
                } else {
                    Task { await store.advance(from: step) }
                }
            } label: {
                Group {
                    // The week being written says so on the page: the held button only names it.
                    if store.isBusy {
                        HStack(spacing: 8) {
                            ProgressView().tint(SharpitColor.primaryForeground)
                            Text(primaryLabel)
                        }
                    } else {
                        Text(primaryLabel)
                    }
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(CliniqueButtonStyle(kind: .primary, isLarge: true))
            .disabled(isHeld || store.isBusy)
            .accessibilityHint(isHeld ? (missingField ?? "") : "")
            // A disabled button hears no tap: this layer, outside it, does.
            .overlay {
                if isHeld, !store.isBusy, let missingField {
                    Color.clear
                        .contentShape(Rectangle())
                        .onTapGesture { onHeldTap?(missingField) }
                        .accessibilityHidden(true)
                }
            }

            if store.step == .privacy, store.consents.health, !store.consents.ai {
                Button("Continuer sans le coach IA") { Task { await store.advance(from: .privacy) } }
                    .buttonStyle(CliniqueButtonStyle(kind: .plain))
                    .frame(maxWidth: .infinity)
                    .disabled(store.isBusy)
            }

            if showsFinishWithout {
                Button(finishWithoutLabel) { Task { await store.finishWithoutFirstWeek() } }
                    .buttonStyle(CliniqueButtonStyle(kind: .plain))
                    .frame(maxWidth: .infinity)
                    .disabled(store.isBusy)
            }
        }
        .animation(SharpitMotion.selection, value: store.step)
    }

    /// Both decisions already given: the button only continues.
    private var acceptsAll: Bool { store.consents.health && store.consents.ai }

    private var finishWithoutLabel: String { String(localized: "Plus tard") }

    private var isHeld: Bool { !(store.canAdvance || store.step == .privacy) }

    /// What holds the button, in a few words: said only when the held button is touched.
    private var missingField: String? {
        switch store.step {
        case .identity where !store.identity.missingWho.isEmpty:
            String(localized: "Il manque \(store.identity.missingWho.formatted(.list(type: .and)))")
        case .measures where !store.identity.missingMeasures.isEmpty: String(localized: "Il manque ta taille")
        case .goalDetail where !store.intention.isValid: store.intention.missingHint
        case .sports where !store.canContinueFromSports: String(localized: "Ajoute un sport d'endurance ou la musculation")
        case .week where !store.canContinueFromWeek: String(localized: "Choisis au moins un jour")
        case .practice where !store.practiceIsAnswered: String(localized: "Dis depuis quand et combien de temps sans t'arrêter")
        default: nil
        }
    }

    private var showsFinishWithout: Bool {
        guard store.step == .firstWeek else { return false }
        switch store.firstWeek {
        case .ready, .generating, .failed: return true
        default: return false
        }
    }

    private var primaryLabel: String {
        switch store.step {
        case .injuries where store.injuries.isEmpty && store.healthGrounds.isEmpty: String(localized: "Rien à signaler, continuer")
        case .privacy: acceptsAll ? String(localized: "Continuer") : String(localized: "Tout accepter et continuer")
        case .firstWeek:
            switch store.firstWeek {
            case .generating: String(localized: "Ton coach écrit…")
            case .ready:
                store.isBusy ? String(localized: "Enregistrement…") : String(localized: "Garder ma semaine")
            default: String(localized: "Continuer")
            }
        case .sources: String(localized: "Écrire ma semaine")
        default: store.isBusy ? String(localized: "Enregistrement…") : String(localized: "Continuer")
        }
    }
}
