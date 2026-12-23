import SwiftUI

/// The first questions, one page after the other: the rail on top takes its colour as they are answered,
/// and each page is a sentence to complete.
struct SteelFirstPage: View {
    @Bindable var store: OnboardingStore
    /// Called once the last page is left.
    let finished: () -> Void

    @State private var links: SteelLinks
    @State private var isAskingPro = false
    @State private var isAskingReset = false
    @State private var isLeaving = false
    @Environment(ProStore.self) private var pro: ProStore?

    init(
        store: OnboardingStore, appleHealth: AppleHealthSource,
        appleCalendar: AppleCalendarSource = AppleCalendarSource(client: SharpitClient()),
        tokenProvider: @escaping () async throws -> String, finished: @escaping () -> Void
    ) {
        (self.store, self.finished) = (store, finished)
        _links = State(initialValue: SteelLinks(
            appleHealth: appleHealth, appleCalendar: appleCalendar, isGuest: !store.hasAccount,
            tokenProvider: store.hasAccount ? tokenProvider : { try await store.token() }
        ))
    }

    private var stage: SteelFirstStage { SteelFirstStage(store.step) }

    var body: some View {
        Group {
            switch store.phase {
            case .loading: Color.clear
            case .steps: page
            case .bootstrap: Color.clear.task { finished() }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .steelPage()
        .task { await store.load() }
        // Shaken, on any of these pages and nowhere else: start over, after a yes.
        .onReceive(NotificationCenter.default.publisher(for: .sharpitDeviceShaken)) { _ in if store.phase == .steps { isAskingReset = true } }
        .alert("Réinitialiser le parcours ?", isPresented: $isAskingReset) {
            Button("Réinitialiser", role: .destructive) { store.resetJourney() }
            Button("Annuler", role: .cancel) {}
        } message: {
            Text("Toutes tes réponses gardées sur cet iPhone sont effacées et tu reviens à l'accueil.")
        }
        .onChange(of: store.firstWeekNeedsPro) { _, needs in if needs { isAskingPro = true } }
        .sheet(isPresented: $isAskingPro) {
            if let pro { SteelProPage(store: pro, isForFirstWeek: true) { Task { await store.advance(from: .firstWeek) } } }
        }
        .task {
            links.linked = { store.pullLinkedSources() }
            // The coach waits for the history Apple Santé is still sending.
            store.settleSources = { [health = links.appleHealth] in await health.waitForSend() }
        }
    }

    private var page: some View {
        VStack(spacing: 0) {
            head.steelColumn()
            ScrollView {
                content.steelColumn().padding(.top, 14).padding(.bottom, 30)
            }
            .steelOverFoot()
            .id(stage)
            .transition(.opacity)
            // Its button never scrolls away.
            foot.steelColumn().padding(.top, 10)
        }
        .animation(.smooth(duration: 0.32), value: stage)
    }

    // MARK: - Around the question

    private var head: some View {
        let path = SteelFirstStage.path(of: store.path)
        return HStack(spacing: 14) {
            Button {
                // With an account, leaving from the first page signs out: never on one touch.
                if store.backLeavesWizard, store.hasAccount { isLeaving = true } else { back() }
            } label: {
                Image(systemName: "chevron.left").font(.system(size: 18, weight: .semibold)).frame(width: 44, height: 44, alignment: .leading).contentShape(.rect)
            }
            .buttonStyle(.plain)
            .opacity(store.canGoBack ? 1 : 0)
            .disabled(!store.canGoBack || store.isBusy)
            .accessibilityLabel("Retour")
            .confirmationDialog("Te déconnecter ?", isPresented: $isLeaving, titleVisibility: .visible) {
                Button("Se déconnecter", role: .destructive) { back() }
            } message: {
                Text("Tes réponses restent sur l'iPhone : tu reprendras ici en te reconnectant.")
            }
            SteelFirstRail(share: stage.share(in: path))
                .accessibilityElement()
                .accessibilityLabel("Étape \((path.firstIndex(of: stage) ?? 0) + 1) sur \(path.count)")
            Group {
                if store.step.allowsSkip {
                    Button { skip() } label: { Text("Passer").font(SteelType.note).opacity(0.82).frame(minHeight: 44).contentShape(.rect) }
                        .buttonStyle(.plain).disabled(store.isBusy).accessibilityLabel("Passer cette étape")
                }
            }
            .frame(minWidth: 52, alignment: .trailing)
        }
        .padding(.top, 6)
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }

    @ViewBuilder
    private var content: some View {
        switch stage {
        case .sports: SteelFirstSports(store: store)
        case .level: SteelFirstLevel(store: store)
        case .aim: SteelFirstAim(store: store)
        case .you: SteelFirstYou(draft: $store.identity)
        case .week: SteelFirstDays(store: store)
        case .body: SteelFirstBody(store: store)
        case .data: SteelFirstData(consents: $store.consents)
        case .sources: SteelFirstSources(store: store, links: links)
        case .ready: SteelFirstWeekPage(store: store)
        }
    }

    private var foot: some View {
        VStack(spacing: 0) {
            // What went wrong, else what is still missing: said over the button it holds.
            if let said = store.error ?? links.error ?? missing {
                Text(said).font(SteelType.note).opacity(0.86).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                    .padding(.bottom, 12).transition(.opacity)
            }
            Group {
                if isTempered {
                    Button(action: go) { label }.buttonStyle(.steelTempered)
                } else {
                    Button(action: go) { label }.buttonStyle(.steelCold)
                }
            }
            .disabled(isHeld || store.isBusy)
            if stage == .data, store.consents.health, !store.consents.ai {
                plain(String(localized: "Continuer sans le coach IA")) { Task { await store.advance(from: .privacy) } }
            }
            if canLeaveWithoutWeek { plain(String(localized: "Plus tard")) { Task { await store.finishWithoutFirstWeek() } } }
        }
        .padding(.bottom, 8)
        .animation(.smooth(duration: 0.2), value: missing)
    }

    private func plain(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { Text(title).font(SteelType.font(17, weight: .medium)).frame(maxWidth: .infinity, minHeight: 50).contentShape(.rect) }
            .buttonStyle(.plain).disabled(store.isBusy)
    }

    @ViewBuilder
    private var label: some View {
        if store.isBusy { ProgressView() } else { Text(title) }
    }

    // MARK: - What the button says and does

    /// The two pages that write the plan; every other one only goes on.
    private var isTempered: Bool { stage == .sources || stage == .ready }

    private var title: String {
        switch stage {
        case .body where store.injuries.isEmpty && store.healthGrounds.isEmpty: String(localized: "Rien à signaler, continuer")
        case .data: store.consents.health && store.consents.ai ? String(localized: "Continuer") : String(localized: "Tout accepter et continuer")
        case .sources: String(localized: "Écrire ma semaine")
        case .ready:
            switch store.firstWeek {
            case .generating: String(localized: "Ton coach écrit…")
            case .ready: String(localized: "Garder ma semaine")
            default: String(localized: "Continuer")
            }
        default: String(localized: "Continuer")
        }
    }

    private var isHeld: Bool {
        switch stage {
        case .aim: !store.intention.isValid
        case .you: !store.identity.isValid
        case .data: false
        default: !store.canAdvance
        }
    }

    private var missing: String? {
        guard isHeld else { return nil }
        return switch stage {
        case .sports: store.sports.isEmpty ? nil : String(localized: "Ajoute un sport d'endurance ou la musculation")
        case .level: store.practiceSports.contains { store.practice[$0]?.isAnswered == true } ? String(localized: "Dis depuis quand et combien de temps sans t'arrêter") : nil
        case .aim: store.intention.missingHint
        case .you: store.identity.missing.count < 3 ? String(localized: "Il manque \(store.identity.missing.formatted(.list(type: .and).locale(AppLanguage.locale)))") : nil
        case .week: String(localized: "Choisis au moins un jour")
        default: nil
        }
    }

    private var canLeaveWithoutWeek: Bool {
        guard stage == .ready else { return false }
        switch store.firstWeek {
        case .ready, .generating, .failed: return true
        default: return false
        }
    }

    private func go() {
        let stage = stage
        Task {
            switch stage {
            case .ready where store.firstWeekNeedsPro && pro?.isPro != true: isAskingPro = true
            case .data:
                if !(store.consents.health && store.consents.ai) { withAnimation(.smooth) { store.consents.acceptAll() } }
                await store.advance(from: .privacy)
            case .aim: await SteelAimSteps.keep(store)
            // The two halves of the page, one after the other.
            case .you:
                if store.step == .identity { await store.advance(from: .identity) }
                if store.step == .measures { await store.advance(from: .measures) }
            default: await store.advance(from: store.step)
            }
        }
    }

    private func skip() {
        if stage == .aim { SteelAimSteps.settle(store) }
        Task { await store.skip(from: store.step) }
    }

    private func back() {
        if stage == .aim { return SteelAimSteps.back(store) }
        let (left, step) = (stage, store.step)
        store.goBack()
        // The first half of the same page is not a page to stop on.
        if stage == left, store.step != step { store.goBack() }
    }
}

/// One page here, two steps in the store: the kind of goal, then what it needs.
@MainActor
enum SteelAimSteps {
    static func keep(_ store: OnboardingStore) async {
        settle(store)
        store.chooseGoal(store.intention.kind)
        await store.advance(from: .goal)
        if store.step == .goalDetail { await store.advance(from: .goalDetail) }
    }

    static func back(_ store: OnboardingStore) {
        settle(store)
        store.goBack()
    }

    /// Back on the kind. « Garder la forme » has no detail step: standing on it, the store would no longer
    /// know where it is.
    static func settle(_ store: OnboardingStore) {
        guard store.step == .goalDetail else { return }
        let kind = store.intention.kind
        store.intention.kind = .race
        store.goBack()
        store.intention.kind = kind
    }
}

extension View {
    /// A page that scrolls over a foot of its own fades out before it.
    func steelOverFoot() -> some View {
        scrollIndicators(.hidden)
            .scrollBounceBehavior(.basedOnSize)
            .scrollDismissesKeyboard(.interactively)
            .mask {
                VStack(spacing: 0) {
                    Color.black
                    LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom).frame(height: 28)
                }
                .padding(.horizontal, -24)
            }
    }
}

/// The way through the questions, a rail that takes its colour.
private struct SteelFirstRail: View {
    let share: Double

    var body: some View { Rail(share: share).animation(.smooth(duration: 0.7), value: share) }

    private struct Rail: View, Animatable {
        var share: Double
        var animatableData: Double {
            get { share }
            set { share = newValue }
        }

        var body: some View { SteelTrack(parts: [.init(amount: share, color: SteelColor.fill)], total: 1, height: 17) }
    }
}

/// A page's question, and one line under it when the page cannot say it by itself.
struct SteelQuestion: View {
    let title: String
    var note: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            SteelSentence(title, size: 34).accessibilityAddTraits(.isHeader)
            if let note { Text(note).font(SteelType.label).opacity(0.82).fixedSize(horizontal: false, vertical: true) }
        }
    }
}
