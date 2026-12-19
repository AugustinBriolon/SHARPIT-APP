import ClerkKit
import SwiftData
import PhotosUI
import SwiftUI
import UIKit

/// The coach conversation.
///
/// A thread and a composer — the shape every chat has, because the athlete already knows
/// how to read it. What is not borrowed from a generic chat: no avatars, no typing dots
/// pretending to be a person, no sparkle chrome. The coach is an instrument that answers
/// in prose, and the design law keeps chatbot decoration off product surfaces. While it works,
/// one line says what it is doing (`CoachActivityLine`), read from the stream; its words then
/// come up in a fade (`sharpitStreamFade`) rather than being typed.
struct CoachView: View {
    @Environment(ShellRouter.self) private var router
    @Environment(CoachInboxStore.self) private var inbox: CoachInboxStore?
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.features) private var features
    @Environment(\.modelContext) private var modelContext
    /// Who to greet; absent in the Debug demos, which have no account.
    @Environment(Clerk.self) private var clerk: Clerk?
    /// The athlete just came to the tab and has not been shown the inbox's news yet.
    @State private var owesInbox = false
    @State private var store: CoachStore
    @State private var showingHistory = false
    /// The past conversations, held for the tab: reopened, the list is there and refreshes behind.
    @State private var history: CoachHistoryStore?
    /// What the coach keeps about the athlete — free context, trips, constraints — moved here
    /// from Moi, beside the conversation that reads it.
    @State private var showingMemory = false
    /// The coach budget in full; the bar's gauge carries a dot once it runs low.
    @State private var showingUsage = false
    @FocusState private var composerIsFocused: Bool
    @State private var showsJumpToLatest = false
    @State private var showsQuickActions = false
    /// The « + » card's page: the starting points, or the sessions a starting point asks to pick.
    @State private var panelPage = CoachPanelPage.actions
    /// The sessions the pickers offer, read when the tab opens.
    @State private var subjects: CoachSubjectsStore
    /// The picker page followed under the finger while it is swiped back.
    @State private var backSwipe: CGFloat = 0
    /// The microphone held down: dictating until it is let go.
    @State private var isHoldingMic = false
    /// The held finger slid far enough left to drop what it said.
    @State private var holdCancels = false
    @State private var holdStarts: Task<Void, Never>?
    /// A hold just ended: the button's own tap, which follows on the lift, is not a new one.
    @State private var holdSwallowsTap = false
    @Environment(SharpitToastCenter.self) private var toastCenter: SharpitToastCenter?
    @State private var showsCamera = false
    @State private var showsLibrary = false
    @State private var pickedPhoto: PhotosPickerItem?
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var scrollPosition = ScrollPosition(idType: String.self)
    @State private var dictation = CoachDictation()
    /// Set by a send, so only a question just asked rises to the top.
    @State private var risesOnSend = false
    /// The first moments on screen, while the composer is laid out: nothing moves then.
    @State private var hasOpened = false

    private let conversations: any CoachConversationServing
    private let tokenProvider: (() async throws -> String)?
    #if DEBUG
    /// Questions asked by themselves, one after the other — the simulator demo only.
    var demoQuestions: [String] = []
    var demoOpensQuickActions = false
    #endif

    init(
        client: any CoachChatServing,
        conversations: any CoachConversationServing,
        quota: (any CoachQuotaServing)? = nil,
        sessions: (any PlannedSessionServing)? = nil,
        activities: (any ActivityServing)? = nil,
        tokenProvider: (() async throws -> String)?
    ) {
        self.conversations = conversations
        _subjects = State(initialValue: CoachSubjectsStore(sessions: sessions, activities: activities, tokenProvider: tokenProvider))
        self.tokenProvider = tokenProvider
        _store = State(
            initialValue: CoachStore(
                client: client,
                conversations: conversations,
                quota: quota,
                // A cut answer is read back from the server's thread (ADR-156).
                turns: CoachTurnClient(),
                feedback: CoachAnswerFeedbackClient(),
                tokenProvider: tokenProvider
            )
        )
    }

    var body: some View {
        NavigationStack {
            ZStack(alignment: .bottom) {
                thread
                if showsJumpToLatest, !showsQuickActions, !store.isEmpty {
                    jumpToLatestButton
                        .padding(.bottom, SharpitSpacing.sm)
                }
            }
                // A bar rather than a stacked row: the system then knows the composer is
                // chrome and keeps the tab bar below it instead of over it.
                .safeAreaInset(edge: .bottom, spacing: 0) { composer }
                .onDisappear { dictation.stop() }
                // The thread reads on one sheet under the coach's wash.
                .cliniqueSheet(wash: .coach)
                #if DEBUG
                .task { await askDemoQuestions() }
                #endif
            .photosPicker(isPresented: $showsLibrary, selection: $pickedPhoto, matching: .images)
            .onChange(of: pickedPhoto) { _, item in
                guard let item else { return }
                pickedPhoto = nil
                Task {
                    let data = try? await item.loadTransferable(type: Data.self)
                    joinPhoto(data.flatMap(UIImage.init(data:)))
                }
            }
            .fullScreenCover(isPresented: $showsCamera) {
                CoachCamera { image in
                    showsCamera = false
                    joinPhoto(image)
                }
                .ignoresSafeArea()
            }
            .navigationTitle("Coach")
            .navigationBarTitleDisplayMode(.inline)
            .modifier(LiquidNavChrome())
            .toolbar {
                // No name in the bar (the athlete's call, 2026-11-24): the tab says where this is.
                // The conversations on the left — the past ones, a new one — what the coach
                // keeps and spends on the right. Each side is one group, two in all: four
                // separate circles ran past the three groups a bar should hold (HIG, Toolbars).
                ToolbarItem(placement: .principal) { Text("") }
                ToolbarItem(placement: .topBarLeading) {
                    barButton("Conversations", symbol: "clock.arrow.circlepath") {
                        _ = historyStore()
                        showingHistory = true
                    }
                }
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        store.startNewConversation()
                    } label: {
                        Label("Nouvelle conversation", systemImage: "square.and.pencil")
                    }
                    // Nothing to leave when the thread is empty, and an answer arriving
                    // would land in the conversation the athlete just walked out of.
                    .disabled(store.isEmpty || store.isReplying)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    barButton("Mémoire", symbol: "brain.head.profile") { showingMemory = true }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        composerIsFocused = false
                        showingUsage = true
                    } label: {
                        CoachUsageBarIcon(level: CoachQuotaReadout.level(store.quota))
                    }
                    .disabled(tokenProvider == nil)
                }
            }
            .sheet(isPresented: $showingMemory) {
                if let tokenProvider {
                    NavigationStack {
                        CoachMemoryView(client: CoachMemoryClient(), tokenProvider: tokenProvider)
                            .toolbar {
                                ToolbarItem(placement: .cancellationAction) {
                                    Button("OK") { showingMemory = false }
                                }
                            }
                    }
                    .presentationDetents([.large])
                    .presentationDragIndicator(.visible)
                    .sharpitSheet()
                }
            }
            .sheet(isPresented: $showingUsage) {
                CoachUsageSheet(quota: store.quota) {
                    showingUsage = false
                    router.openSettings(on: .pro)
                }
                .task { await store.refreshQuota(force: true) }
            }
            .sheet(isPresented: $showingHistory) {
                if let history {
                    CoachHistoryView(
                        store: history,
                        currentConversationId: store.conversationId
                    ) { summary in
                        Task { await store.open(conversationId: summary.id) }
                    }
                }
            }
        }
        // The subject travels from wherever the athlete pressed "discuter", and is taken
        // once so returning later cannot silently re-attach a stale one.
        // A change the coach carried out reloads Plan and Résumé, as the web invalidates its
        // planned-session queries after a coach turn.
        .onAppear {
            store.onCalendarChanged = { [router] in router.noteCalendarChanged() }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background {
                CoachReplyLiveActivityController.shared.startIfNeeded(
                    conversationId: store.conversationId ?? "",
                    question: store.messages.last(where: { $0.role == .user })?.text,
                    isReplying: store.isReplying
                )
            }
        }
        .task {
            await store.refreshQuota()
        }
        .task {
            try? await Task.sleep(for: .milliseconds(600))
            hasOpened = true
            // Read ahead, behind the thread: the history and the pickers' sessions are there
            // when a button is tapped.
            async let pickers: Void = subjects.refresh()
            await historyStore()?.load()
            await pickers
        }
        .task(id: router.pendingCoachContext) {
            if let context = router.consumeCoachContext() {
                store.attach(context)
            }
            // A starter tapped on a screen goes as the athlete's question — not over a reply or
            // a proposal still waiting, which it would refuse: then it is left in the composer.
            if let question = router.consumeCoachQuestion() {
                store.draft = question
                guard !store.isReplying, !store.hasPendingApproval else { return }
                risesOnSend = true
                // Not tied to this task: leaving the tab must not cancel the reply.
                Task { await store.send() }
            }
        }
        // Something new in the coach's inbox: an empty thread opens on it (web ADR-155), and the
        // inbox on screen is read.
        .task(id: inbox?.unreadCount) { await openInboxIfNew() }
        // Arriving on the tab is what the badge invites: it shows what it counted.
        .onChange(of: router.selectedTab, initial: true) { _, tab in
            guard tab == .coach else { return }
            owesInbox = true
            Task { await openInboxIfNew() }
        }
        .onChange(of: store.conversationId) { _, id in
            if let inbox, id != nil, id == inbox.conversationId { inbox.markSeen() }
        }
    }

    private func openInboxIfNew() async {
        // Not read yet (a tap right after launch): the arrival stays owed until it is.
        guard let inbox, let id = inbox.conversationId else { return }
        let isArriving = owesInbox
        owesInbox = false
        let opening = CoachInboxOpening.decide(
            unread: inbox.unreadCount,
            isInboxOnScreen: store.conversationId == id,
            isThreadEmpty: store.messages.isEmpty,
            // An answer arriving, a proposal waiting, words being typed or a subject brought
            // from another screen: the athlete's exchange comes first.
            isBusy: store.isReplying || store.hasPendingApproval
                || !store.draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                || router.pendingCoachContext != nil || router.pendingCoachQuestion != nil,
            isArriving: isArriving
        )
        guard opening != .nothing else { return }
        if await store.open(conversationId: id) { inbox.markSeen() }
    }

    /// The history's store, made once: kept on the iPhone, refreshed when the Coach tab opens.
    @discardableResult
    private func historyStore() -> CoachHistoryStore? {
        if history == nil, let tokenProvider {
            history = CoachHistoryStore(
                conversations: conversations,
                tokenProvider: tokenProvider,
                modelContext: modelContext,
                onDeleted: { store.forget(conversationId: $0) }
            )
        }
        return history
    }

    /// The thread reads like a conversation, not a log: a question sent rises to the top of the
    /// screen and its answer unrolls below it, the view never moving on its own while the coach
    /// writes. Once the answer runs past the bottom, an arrow above the composer takes the
    /// athlete down, when they choose to follow.
    private var thread: some View {
        ScrollView {
            let turns = CoachThreadLayout(messages: store.messages)
            // Not lazy: a thread is a few dozen turns, and a lazy stack lost the position it
            // was scrolled to whenever a row it had not laid out changed.
            VStack(alignment: .leading, spacing: SharpitSpacing.md) {
                if store.isEmpty {
                    CoachEmptyState(greeting: CoachGreeting.text(now: .now, firstName: clerk?.user?.firstName))
                }
                ForEach(turns.earlier) { message in
                    messageRow(message)
                }
                // The turn under way fills at least the screen, so its question can rise
                // to the top even while its answer is still one line.
                ZStack(alignment: .top) {
                    if !turns.current.isEmpty {
                        Color.clear
                            .containerRelativeFrame(.vertical) { length, _ in
                                max(0, length - SharpitSpacing.md * 2)
                            }
                    }
                    VStack(alignment: .leading, spacing: SharpitSpacing.md) {
                        ForEach(turns.current) { message in
                            messageRow(message)
                        }
                        if let failure = store.failure {
                            Text(failure)
                                .font(SharpitTypography.meta)
                                .foregroundStyle(SharpitColor.statusWatchForeground)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                }
                // Every child of the layout carries an id, the turn under way included: the
                // scroll position is kept by id, and a child without one sent it back to the top.
                .id(CoachThreadLayout.turnId(turns.current.first?.id))
                Color.clear
                    .frame(height: 1)
                    .id(CoachThreadLayout.endId)
            }
            .scrollTargetLayout()
            .padding(.horizontal, SharpitSpacing.pageInset)
            .padding(.vertical, SharpitSpacing.md)
        }
        .scrollPosition($scrollPosition)
        // A thumb dragging down the thread takes the keyboard with it, the composer riding on
        // it, as in Messages. `.immediately` dropped the keyboard outside SwiftUI's transaction:
        // the composer fell in one frame (the athlete's remark, 2026-12-19).
        .scrollDismissesKeyboard(.interactively)
        // An empty thread does not move: bouncing it to catch the gesture dragged the greeting
        // with the thumb (the athlete's remark, 2026-12-19). There a touch, or a thumb moving
        // down, puts the keyboard away with its own slide.
        .simultaneousGesture(TapGesture().onEnded { composerIsFocused = false })
        .simultaneousGesture(
            DragGesture(minimumDistance: 12).onChanged { drag in
                if store.isEmpty, composerIsFocused, drag.translation.height > 12 { composerIsFocused = false }
            }
        )
        // Before the glass modifier, whose size-based bounce would otherwise win.
        .scrollBounceBehavior(store.isEmpty ? .basedOnSize : .always, axes: .vertical)
        .modifier(ScrollUnderGlass())
        // Opens at the latest turn, and only then: anchored for size changes too, the view
        // followed every word the coach wrote.
        .defaultScrollAnchor(store.isEmpty ? .top : .bottom, for: .initialOffset)
        .onScrollGeometryChange(for: Bool.self) { geometry in
            CoachThreadLayout.showsJumpToLatest(
                contentHeight: geometry.contentSize.height,
                visibleBottom: geometry.visibleRect.maxY - geometry.contentInsets.bottom
            )
        } action: { _, shows in
            withAnimation(SharpitMotion.selection) { showsJumpToLatest = shows }
        }
        // A question just sent rises to the top; an opened conversation stays at its end.
        .onChange(of: store.messages.last(where: { $0.role == .user })?.id) { _, id in
            guard risesOnSend, let id else { return }
            risesOnSend = false
            // Once the new turn is laid out at its full height: scrolled before, the view
            // stopped at the old end of the thread, halfway up.
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(60))
                withAnimation(SharpitMotion.reveal) {
                    scrollPosition.scrollTo(id: CoachThreadLayout.turnId(id), anchor: .top)
                }
            }
        }
        // The Coach tab tapped again: the system scrolls to the top, the thread goes to its latest.
        .onChange(of: router.coachReselectTick) { _, _ in
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(60))
                withAnimation(SharpitMotion.reveal) {
                    scrollPosition.scrollTo(id: CoachThreadLayout.endId, anchor: .bottom)
                }
            }
        }
        // History open and post-interrupt resync: jump to the latest turn. `initialOffset`
        // alone never fires again once the ScrollView has already laid out empty.
        .onChange(of: store.endAnchorRevision) { _, _ in
            guard !store.isEmpty else { return }
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(60))
                withAnimation(SharpitMotion.reveal) {
                    scrollPosition.scrollTo(id: CoachThreadLayout.endId, anchor: .bottom)
                }
            }
        }
    }

    private func messageRow(_ message: CoachMessage) -> some View {
        CoachMessageRow(
            message: message,
            isStreaming: isStreaming(message),
            isRecovering: store.isRecovering && message.id == store.messages.last?.id,
            isReplying: store.isReplying,
            onAnswer: answerHandler,
            onRetry: retryHandler,
            onOpenNutrition: { router.openToday(.nutrition) },
            onOpenPlan: { router.openPlan(on: $0) },
            onFollowUp: followUpHandler(for: message),
            feedback: store.answerFeedback[message.id],
            onFeedback: store.canRate(message) ? { reason in
                Task { await store.markNotHelpful(messageId: message.id, reason: reason) }
            } : nil
        )
        .id(message.id)
    }

    /// A suggestion under the last answer, sent as the athlete's question — not while a reply runs
    /// or a proposal waits, since a new question would refuse it.
    private func followUpHandler(for message: CoachMessage) -> ((String) -> Void)? {
        guard message.id == store.messages.last?.id, !store.isReplying, !store.hasPendingApproval else { return nil }
        return { question in
            dictation.stop()
            composerIsFocused = false
            store.draft = question
            risesOnSend = true
            Task { await store.send() }
        }
    }

    /// Answers a proposal card. Always available — `respond` stops an in-flight stream first,
    /// so Ajouter stays tappable while the SSE is still closing.
    private var answerHandler: ((String, Bool, JSONValue?, String?) -> Void)? {
        let store = store
        return { approvalId, approved, input, reason in
            Task {
                await store.respond(
                    to: approvalId,
                    approved: approved,
                    replacingInput: input,
                    reasonOverride: reason
                )
            }
        }
    }

    /// Re-sends a failed food-log (or other) approval after clearing its fingerprint.
    private var retryHandler: ((String, JSONValue?) -> Void)? {
        let store = store
        return { approvalId, input in
            Task { await store.retry(approvalId: approvalId, replacingInput: input) }
        }
    }

    /// The last assistant turn, while it is still filling in.
    private func isStreaming(_ message: CoachMessage) -> Bool {
        store.isReplying && message.role == .assistant && message.id == store.messages.last?.id
    }

    /// The composer's one height — the smallest tappable size, for the field and both circles.
    private static let controlHeight = SharpitSpacing.minimumTouchTarget

    /// A bar button that opens one of the coach's sheets, the keyboard put away first.
    private func barButton(_ title: LocalizedStringKey, symbol: String, open: @escaping () -> Void) -> some View {
        Button {
            composerIsFocused = false
            open()
        } label: {
            Label(title, systemImage: symbol)
        }
        .disabled(tokenProvider == nil)
    }

    @ViewBuilder
    private var composer: some View {
        if store.needsPro {
            SharpitProTeaser(
                title: String(localized: "Coach"),
                message: String(localized: "Pose tes questions à un coach qui voit ton sommeil, ta charge et ton plan. Tes séances et ta santé restent ouvertes sans abonnement.")
            )
            .padding(.horizontal, SharpitSpacing.pageInset)
            .padding(.top, SharpitSpacing.xs)
            .padding(.bottom, SharpitSpacing.sm)
        } else {
            questionComposer
        }
    }

    /// Only while nothing is said or being said: an empty thread, an empty field, nothing joined.
    private var showsSuggestions: Bool {
        store.isEmpty && store.draft.isEmpty && store.pendingContext == nil && store.pendingPhoto == nil && !dictation.isListening
    }

    /// The field opens into two floors — the words over the whole width, the controls on a row
    /// under them — as soon as it is written in, carries a subject or listens. At rest it is one line.
    ///
    /// Focus never changes it (ChatGPT's box, the athlete's call, 2026-12-19): the keyboard comes
    /// and the box rides it, the same shape — only words past a line, a subject or dictation
    /// open it.
    private var composerIsExpanded: Bool {
        dictation.isListening || store.pendingContext != nil || store.pendingPhoto != nil
            || store.draft.count > 22 || store.draft.contains("\n")
    }

    private var questionComposer: some View {
        VStack(spacing: SharpitSpacing.xs) {
            if let failure = dictation.failure {
                Text(failure)
                    .font(SharpitTypography.meta)
                    .foregroundStyle(SharpitColor.statusWatchForeground)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            // Gone under the open card: seen through it as it faded in, the two lists crossed.
            if showsSuggestions, !showsQuickActions {
                // An empty thread's ways in, low, where the thumb is: the whole list, so the « + »
                // stays away until a conversation runs.
                // Each as wide as its words: the space beside them stays the thread's, where a touch
                // puts the keyboard away (the athlete's remark, 2026-12-19).
                CoachQuickActionList(actions: panelActions, showsDividers: false, onPick: start, inset: SharpitSpacing.xs, hugsContent: true, isPlain: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .transition(.opacity)
            }
            SharpitGlassGroup { composerBox }
                // Over the box and whatever stands above it, never between them: the card
                // opening must not push the suggestions up (the athlete's remark, 2026-11-24).
                .overlay(alignment: .top) {
                    // A line on the box's top edge: the card hangs from it, upward.
                    Color.clear.frame(height: 0).overlay(alignment: .bottom) {
                        if showsQuickActions, !dictation.isListening {
                            quickActionsPanel
                                .fixedSize(horizontal: false, vertical: true)
                                .padding(.bottom, SharpitSpacing.xs)
                        }
                    }
                }
        }
        .padding(.horizontal, SharpitSpacing.pageInset)
        .padding(.top, SharpitSpacing.xs)
        .padding(.bottom, SharpitSpacing.sm)
        .animation(SharpitMotion.reveal, value: composerIsExpanded)
        .animation(SharpitMotion.fade, value: showsSuggestions)
        .animation(SharpitMotion.reveal, value: dictation.isListening)
        .transaction { transaction in
            guard !hasOpened else { return }
            transaction.animation = nil
            transaction.disablesAnimations = true
        }
        .onChange(of: store.draft) { _, draft in
            if !draft.isEmpty, showsQuickActions { SharpitMotion.run(SharpitMotion.selection) { showsQuickActions = false } }
        }
    }

    /// One glass box. The field is one view whatever the floor it is on — only its insets move —
    /// so opening the box never drops the keyboard; the controls sit on its bottom corners.
    private var composerBox: some View {
        let expanded = composerIsExpanded
        return VStack(alignment: .leading, spacing: 0) {
            if let context = store.pendingContext {
                // Inside the box: the subject leaves with the question.
                CoachContextTag(context: context, isInline: true) {
                    SharpitMotion.run { store.dropContext() }
                }
                .padding(.leading, SharpitSpacing.xs)
                .padding(.top, SharpitSpacing.xxs)
                .transition(.opacity)
            }

            if let photo = store.pendingPhoto {
                // Inside the box, over the words: the photo leaves with the question.
                CoachPhotoThumbnail(jpeg: photo) {
                    SharpitMotion.run(SharpitMotion.selection) { store.pendingPhoto = nil }
                }
                .padding(.leading, SharpitSpacing.xs)
                .padding(.top, SharpitSpacing.xs)
                .transition(.scale(scale: 0.9, anchor: .bottomLeading).combined(with: .opacity))
            }

            TextField(
                isHoldingMic
                    ? (holdCancels ? String(localized: "Relâche pour annuler") : String(localized: "Relâche pour envoyer, glisse à gauche pour annuler"))
                    : dictation.isListening
                    ? String(localized: "Je t'écoute…")
                    : store.hasPendingApproval
                    ? String(localized: "Réponds à la proposition, ou écris pour l'ignorer")
                    : store.pendingContext?.prompt
                        ?? (store.pendingPhoto != nil ? String(localized: "Ta question sur cette photo") : String(localized: "Écris au coach")),
                text: $store.draft,
                axis: .vertical
            )
                .font(SharpitTypography.body)
                .foregroundStyle(SharpitColor.foreground)
                .lineLimit(1...6)
                .focused($composerIsFocused)
                // Return at end of a clean line = send. Paste with newlines stays editable.
                .onChange(of: store.draft) { old, new in
                    guard new.contains("\n") else { return }
                    if CoachComposerDraft.shouldSendOnNewline(old: old, new: new) {
                        store.draft = String(new.dropLast())
                        submit()
                    }
                }
                .padding(.vertical, SharpitSpacing.xs + 2)
                .frame(minHeight: Self.controlHeight)
                // One line: « + » before the words, the microphone and the round button after them.
                .padding(.leading, expanded ? SharpitSpacing.sm : Self.controlHeight)
                .padding(.trailing, expanded ? SharpitSpacing.sm : Self.controlHeight * 2)
                .padding(.bottom, expanded ? Self.controlHeight : 0)
                .animation(SharpitMotion.selection, value: store.draft.count / 40)
                .submitLabel(.send)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .bottomLeading) {
            if dictation.isListening { listeningMark } else { quickActionsButton }
        }
        .overlay(alignment: .bottomTrailing) {
            HStack(spacing: 0) {
                if !dictation.isListening, !store.isReplying { micButton.transition(.opacity) }
                composerButton
            }
        }
        .padding(6)
        .sharpitGlassControl(
            in: RoundedRectangle(cornerRadius: 28, style: .continuous),
            fallback: SharpitColor.tile
        )
        // One quiet edge, focused or not: nothing about the box changes as the keyboard comes.
        .overlay {
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .strokeBorder(SharpitColor.outline, lineWidth: 1)
                .allowsHitTesting(false)
        }
        .accessibilityElement(children: .contain)
    }

    /// « + », opposite the ink button: starting points that tag the conversation and open
    /// the question, for the asks the coach answers best (adjusting a session or the week).
    private var quickActionsButton: some View {
        Button {
            // The card always opens on its starting points.
            if !showsQuickActions { panelPage = .actions }
            SharpitMotion.run(SharpitMotion.selection) { showsQuickActions.toggle() }
        } label: {
            Image(systemName: "plus")
                .font(SharpitTypography.bodyEmphasis)
                .foregroundStyle(SharpitColor.foreground)
                .rotationEffect(.degrees(showsQuickActions ? 45 : 0))
                .frame(width: Self.controlHeight, height: Self.controlHeight)
                .contentShape(.rect)
        }
        .buttonStyle(.sharpitPressable)
        .disabled(store.isReplying)
        .accessibilityLabel(showsQuickActions ? "Fermer" : "Joindre au message")
        .transition(.opacity)
    }

    /// While the coach listens the « + » gives its corner to the microphone's level, a dot a
    /// moment, and the words land in the field as they are heard.
    private var listeningMark: some View {
        HStack(spacing: 0) {
            // A tap drops what was heard; while the microphone is held its own slide does that.
            if !isHoldingMic {
                Button(action: cancelDictation) {
                    Image(systemName: "xmark")
                        .font(SharpitTypography.label.weight(.semibold))
                        .foregroundStyle(SharpitColor.slate)
                        .frame(width: Self.controlHeight, height: Self.controlHeight)
                        .contentShape(.rect)
                }
                .buttonStyle(.sharpitPressable)
                .accessibilityLabel("Annuler la dictée")
                .transition(.scale(scale: 0.6).combined(with: .opacity))
            }
            DictationLevelDots(meter: dictation.meter)
                .padding(.leading, isHoldingMic ? SharpitSpacing.sm : 0)
                .accessibilityHidden(true)
        }
        .padding(.trailing, Self.controlHeight + SharpitSpacing.sm)
        .frame(maxWidth: .infinity)
        .frame(height: Self.controlHeight)
        .transition(.opacity)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Dictée en cours")
    }

    /// The starting points as one card over the box, growing from the « + »; a pick closes it.
    /// « Ajuster une séance » turns the card to its sessions, pushed in from the trailing edge
    /// as a navigation step is, the card's height following; back returns the same way.
    private var quickActionsPanel: some View {
        ZStack(alignment: .top) {
            switch panelPage {
            // Each page keeps its side: the starting points on the left, the sessions on the
            // right, so going in and coming back retrace one path.
            case .actions: actionsPage.transition(.move(edge: .leading).combined(with: .opacity))
            case .subjects(let pick): subjectsPage(for: pick).transition(.move(edge: .trailing).combined(with: .opacity))
            }
        }
        .padding(.vertical, SharpitSpacing.xxs)
        // Opaque: glass let the thread's text show through the choices.
        .background(SharpitColor.card, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        // The page leaving and the one arriving slide inside the card, never past its edge.
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(SharpitColor.outline, lineWidth: 1)
        }
        .sharpitShadow(.control)
        // Grows a little out of the « + », leaves by fading: faster out than in, never sucked back.
        .transition(.asymmetric(
            insertion: .scale(scale: 0.96, anchor: .bottomLeading).combined(with: .opacity),
            removal: .opacity
        ))
    }

    private var actionsPage: some View {
        // Capped and scrolled: at the largest text the choices ran past the top of the screen.
        Group {
            if typeSize.isAccessibilitySize {
                ScrollView { CoachAttachmentList(attachments: panelAttachments, onPick: join) }
                    .frame(height: 320)
            } else {
                CoachAttachmentList(attachments: panelAttachments, onPick: join)
            }
        }
    }

    private var panelAttachments: [CoachAttachment] {
        CoachAttachment.offered(hasCamera: CoachCamera.isAvailable)
    }

    /// A pick in the « + »: the camera, the library, or first which session.
    private func join(_ attachment: CoachAttachment) {
        switch attachment {
        case .camera, .library:
            composerIsFocused = false
            SharpitMotion.run(SharpitMotion.selection) { showsQuickActions = false }
            if attachment == .camera { showsCamera = true } else { showsLibrary = true }
        case .plannedSession, .doneSession:
            Task { await subjects.refresh() }
            SharpitMotion.run(SharpitMotion.reveal) { panelPage = .subjects(.attachment(attachment)) }
        }
    }

    /// Made small off the main thread, then laid in the box; the field takes the hand.
    private func joinPhoto(_ image: UIImage?) {
        guard let image else { return }
        Task {
            let jpeg = await Task.detached { CoachPhoto.prepared(image) }.value
            guard let jpeg else {
                toastCenter?.show(String(localized: "Cette photo n'a pas pu être jointe."), symbol: "photo", tone: .error)
                return
            }
            SharpitMotion.run(SharpitMotion.reveal) { store.pendingPhoto = jpeg }
            composerIsFocused = true
        }
    }

    private func subjectsPage(for pick: CoachSubjectPick) -> some View {
        var none: (() -> Void)?
        if case .quickAction(let action) = pick {
            none = { attach(action.context(trainingDayId: TrainingDayId.today())) }
        }
        return CoachSubjectPicker(
            title: pick.title,
            sections: subjects.sections(for: pick),
            onBack: goBack,
            onPick: { attach(pick.context(for: $0)) },
            onNone: none
        )
        // Swiped back as a navigation step is: the page follows the finger, and a flick past a
        // third of the card — projected from its speed — goes back; short of it, it settles home.
        .offset(x: backSwipe)
        .opacity(1 - min(Double(backSwipe) / 320, 1) * 0.4)
        .simultaneousGesture(backSwipeGesture)
    }

    private var backSwipeGesture: some Gesture {
        DragGesture(minimumDistance: 14)
            .onChanged { drag in
                let horizontal = drag.translation.width > 0 && abs(drag.translation.width) > abs(drag.translation.height) * 1.5
                guard backSwipe != 0 || horizontal else { return }
                backSwipe = CoachSwipe.offset(for: drag.translation.width)
            }
            .onEnded { drag in
                guard backSwipe != 0 else { return }
                if CoachSwipe.commits(offset: backSwipe, velocity: drag.velocity.width, width: 340) {
                    goBack()
                } else {
                    withAnimation(SharpitMotion.gated(.interpolatingSpring(
                        mass: 1, stiffness: 300, damping: 34.6, initialVelocity: CoachSwipe.relativeVelocity(drag.velocity.width, from: backSwipe)
                    ))) { backSwipe = 0 }
                }
            }
    }

    /// Back to the « + »'s list when the picker came from it; a starting point's picker, opened
    /// from the lines over the box, simply closes.
    private func goBack() {
        if case .subjects(.quickAction) = panelPage {
            SharpitMotion.run(SharpitMotion.selection) {
                showsQuickActions = false
                backSwipe = 0
            }
            return
        }
        SharpitMotion.run(SharpitMotion.reveal) {
            panelPage = .actions
            backSwipe = 0
        }
    }

    private var panelActions: [CoachQuickAction] {
        CoachQuickAction.offered(nutritionIsOn: features?.isOn(.nutrition) ?? true)
    }

    private func start(_ action: CoachQuickAction) {
        guard action.picksASession else {
            attach(action.context(trainingDayId: TrainingDayId.today()))
            return
        }
        // Which session first: the card turns to them, opened if it was not (the empty
        // thread's lines live outside it). The lines are already read; they refresh behind.
        Task { await subjects.refresh() }
        SharpitMotion.run(SharpitMotion.reveal) {
            showsQuickActions = true
            panelPage = .subjects(.quickAction(action))
        }
    }

    private func attach(_ context: CoachDiscussContext) {
        SharpitMotion.run(SharpitMotion.selection) {
            store.attach(context)
            showsQuickActions = false
        }
        composerIsFocused = true
    }

    /// Small, and glass as the composer under it. Plain glass: interactive glass, on the label
    /// or through the system's glass button, kept the tap for itself here.
    private var jumpToLatestButton: some View {
        Button {
            withAnimation(SharpitMotion.reveal) {
                scrollPosition.scrollTo(id: CoachThreadLayout.endId, anchor: .bottom)
            }
        } label: {
            Image(systemName: "arrow.down")
                .font(SharpitTypography.label.weight(.semibold))
                .foregroundStyle(SharpitColor.foreground)
                .frame(width: 30, height: 30)
                .sharpitGlassCircle()
                .contentShape(Circle())
        }
        .buttonStyle(.sharpitPressable)
        .accessibilityLabel("Aller à la fin de la réponse")
        .transition(.scale(scale: 0.6).combined(with: .opacity))
    }

    #if DEBUG
    private func askDemoQuestions() async {
        if ProcessInfo.processInfo.arguments.contains("-SharpitCoachPhotoPending") {
            try? await Task.sleep(for: .seconds(1))
            joinPhoto(UIGraphicsImageRenderer(size: CGSize(width: 800, height: 600)).image { context in
                UIColor.systemOrange.setFill(); context.fill(CGRect(x: 0, y: 0, width: 800, height: 600))
            })
            return
        }
        if ProcessInfo.processInfo.arguments.contains("-SharpitCoachPhoto") {
            try? await Task.sleep(for: .seconds(1))
            let picture = UIGraphicsImageRenderer(size: CGSize(width: 1_600, height: 1_200)).image { context in
                UIColor.systemOrange.setFill(); context.fill(CGRect(x: 0, y: 0, width: 1_600, height: 1_200))
                UIColor.systemGreen.setFill(); context.cgContext.fillEllipse(in: CGRect(x: 300, y: 200, width: 1_000, height: 800))
            }
            // Sent through the demo client, so the bubble shows its photo; then one waits in the box.
            store.pendingPhoto = CoachPhoto.prepared(picture)
            store.draft = "C'est bon pour ce soir ?"
            await store.send()
            joinPhoto(picture)
            return
        }
        if ProcessInfo.processInfo.arguments.contains("-SharpitCoachSessions") {
            try? await Task.sleep(for: .seconds(1.5))
            SharpitMotion.run(SharpitMotion.selection) { showsQuickActions = true }
            try? await Task.sleep(for: .seconds(1.5))
            start(.adjustSession)
            try? await Task.sleep(for: .seconds(2))
            SharpitMotion.run(SharpitMotion.reveal) { panelPage = .actions }
            return
        }
        if ProcessInfo.processInfo.arguments.contains("-SharpitCoachListening") {
            try? await Task.sleep(for: .seconds(1))
            dictation.startDemo { store.draft = $0 }
            return
        }
        if demoOpensQuickActions {
            try? await Task.sleep(for: .seconds(1))
            SharpitMotion.run(SharpitMotion.selection) { showsQuickActions = true }
            return
        }
        for question in demoQuestions {
            try? await Task.sleep(for: .seconds(1.5))
            store.draft = question
            risesOnSend = true
            await store.send()
        }
    }
    #endif

    /// The box's one trailing control: the microphone while the field is empty — a plain glyph —
    /// then the ink button, send once there are words, stop while listening or while the coach
    /// answers. The ink arrives under the glyph; the symbol morphs from one to the other.
    /// The round button, always there as ChatGPT's: send once there are words (a quiet disc
    /// before), stop while the coach answers or while it listens.
    private var roundAction: CoachComposerAction {
        if store.isReplying { return .waiting }
        if dictation.isListening { return .stopDictation }
        return .send
    }

    private var composerButton: some View {
        let action = roundAction
        let isInk = action != .send || store.canSend
        let waits = action == .send && store.isOutOfQuota
        return Button { perform(action) } label: {
            Image(systemName: action == .send ? action.symbol : "stop.fill")
                .font(SharpitTypography.bodyEmphasis)
                .foregroundStyle(isInk ? SharpitColor.primaryForeground : SharpitColor.slate)
                .contentTransition(.symbolEffect(.replace.magic(fallback: .downUp.byLayer)))
                // As large as the box allows, ChatGPT's: the one control the thumb aims for.
                .frame(width: Self.controlHeight, height: Self.controlHeight)
                .background(isInk ? SharpitColor.primary : SharpitColor.tile, in: Circle())
                .contentShape(.rect)
        }
        .buttonStyle(.sharpitPressable)
        // Nothing to send yet, or a spent budget: the button waits.
        .disabled(waits || (action == .send && !store.canSend))
        .opacity(waits ? 0.35 : 1)
        .accessibilityLabel(action.accessibilityLabel)
        .animation(SharpitMotion.selection, value: isInk)
        .animation(SharpitMotion.selection, value: action)
    }

    /// The microphone, a plain glyph beside the round button: a tap dictates, a hold dictates
    /// until let go and sends — the ink grows under the finger, slid left it turns to the risk
    /// ink and the lift drops what was said.
    private var micButton: some View {
        Button {
            if holdSwallowsTap { holdSwallowsTap = false; return }
            startDictation()
        } label: {
            Image(systemName: isHoldingMic ? (holdCancels ? "xmark" : "arrow.up") : "mic")
                .font(SharpitTypography.bodyEmphasis)
                .foregroundStyle(isHoldingMic ? SharpitColor.primaryForeground : SharpitColor.foreground)
                .contentTransition(.symbolEffect(.replace.magic(fallback: .downUp.byLayer)))
                .frame(width: Self.controlHeight, height: Self.controlHeight)
                .background {
                    Circle()
                        .fill(holdCancels ? SharpitColor.signalRisk : SharpitColor.primary)
                        .scaleEffect(isHoldingMic ? 1.25 : 0.5)
                        .opacity(isHoldingMic ? 1 : 0)
                }
                .contentShape(.rect)
        }
        .buttonStyle(.sharpitPressable)
        .simultaneousGesture(holdToTalk)
        .accessibilityLabel(CoachComposerAction.dictate.accessibilityLabel)
        .accessibilityHint("Maintiens pour dicter et envoyer en relâchant")
    }

    private func perform(_ action: CoachComposerAction) {
        switch action {
        case .dictate:
            startDictation()
        case .stopDictation:
            dictation.stop()
        case .send:
            submit()
        case .waiting:
            store.stopReply()
        }
    }

    private func startDictation() {
        let store = store
        Task {
            await dictation.start(typed: store.draft) { text in store.draft = text }
        }
    }

    /// The cross beside the dots, or a held microphone slid away: nothing said is kept.
    private func cancelDictation() {
        let typed = dictation.cancel()
        SharpitMotion.run(SharpitMotion.selection) { store.draft = typed ?? store.draft }
    }

    /// Held, the microphone dictates until let go, and sends; slid left past the stop, it drops
    /// what it heard (a voice memo's gesture). A tap still opens and closes dictation.
    private var holdToTalk: some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { drag in
                if holdStarts == nil, !isHoldingMic, !dictation.isListening, !store.isReplying {
                    holdSwallowsTap = false
                    holdStarts = Task {
                        try? await Task.sleep(for: .milliseconds(350))
                        guard !Task.isCancelled else { return }
                        holdSwallowsTap = true
                        SharpitMotion.run(SharpitMotion.selection) { isHoldingMic = true }
                        startDictation()
                    }
                }
                guard isHoldingMic else { return }
                let cancels = drag.translation.width < -CoachHoldToTalk.cancelDistance
                if cancels != holdCancels { SharpitMotion.run(SharpitMotion.selection) { holdCancels = cancels } }
            }
            .onEnded { _ in
                holdStarts?.cancel()
                holdStarts = nil
                guard isHoldingMic else { return }
                let cancels = holdCancels
                SharpitMotion.run(SharpitMotion.selection) {
                    isHoldingMic = false
                    holdCancels = false
                }
                if cancels {
                    cancelDictation()
                } else {
                    dictation.stop()
                    submit()
                }
            }
    }

    /// Return and the send button do the same thing: put the keyboard away, and send when
    /// there is something to send. Lowering it on an empty field is deliberate — the
    /// athlete asked to stop writing, and the thread is what they want to see.
    private func submit() {
        dictation.stop()
        composerIsFocused = false
        guard store.canSend else { return }
        risesOnSend = true
        Task { await store.send() }
    }
}

/// A turn. The athlete's is a chip on the right; the coach's is prose on the canvas.
///
/// Only one side gets a bubble on purpose: the coach's answers are the content of this
/// screen, and wrapping them in a container would make them look like remarks.
///
/// Copy: each turn is one selectable block prefixed with « Moi » / « Coach » so a drag can
/// cross messages as one text. Long-press copies the labeled turn (not one markdown fragment).
/// Proposal / food cards stay outside the selection path — a menu over them stole field taps.
private struct CoachMessageRow: View {
    @Environment(ShellRouter.self) private var router: ShellRouter?
    let message: CoachMessage
    let isStreaming: Bool
    /// The stream was cut and the answer is being read back once saved (ADR-156).
    var isRecovering = false
    let isReplying: Bool
    let onAnswer: ((String, Bool, JSONValue?, String?) -> Void)?
    let onRetry: ((String, JSONValue?) -> Void)?
    let onOpenNutrition: (() -> Void)?
    var onOpenPlan: ((Date) -> Void)? = nil
    /// Nil unless this is the thread's last answer, settled: older suggestions are spent.
    var onFollowUp: ((String) -> Void)? = nil
    /// « Pas utile » already given on this answer.
    var feedback: CoachAnswerFeedbackReason? = nil
    /// Nil where the answer cannot be rated (a conversation not saved yet).
    var onFeedback: ((CoachAnswerFeedbackReason) -> Void)? = nil

    var body: some View {
        switch message.role {
        case .user:
            VStack(alignment: .trailing, spacing: SharpitSpacing.xxs) {
                if let context = message.context {
                    CoachContextTag(context: context)
                }
                if let photo = message.photo {
                    CoachPhotoThumbnail(jpeg: photo, side: 148)
                } else if message.hadPhoto {
                    CoachPhotoMark()
                }
                // A question is copied whole, on a long press: no selection handles on one's own words.
                // The mock-up's bubble: ink, its corner toward the speaker tightened.
                Text(message.text)
                    .font(SharpitTypography.system(size: 15, weight: .regular, relativeTo: .subheadline))
                    .lineSpacing(3)
                    .foregroundStyle(SharpitColor.inkSurfaceForeground)
                    .multilineTextAlignment(.leading)
                    .padding(.horizontal, 15)
                    .padding(.vertical, 11)
                    .background(
                        SharpitColor.inkSurface,
                        in: UnevenRoundedRectangle(
                            topLeadingRadius: 20, bottomLeadingRadius: 20, bottomTrailingRadius: 6, topTrailingRadius: 20,
                            style: .continuous
                        )
                    )
                    .frame(maxWidth: 280, alignment: .trailing)
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
            .coachCopyMenu(CoachMessageCopy.plainText(of: message))

        case .assistant:
            VStack(alignment: .leading, spacing: SharpitSpacing.xs) {
                ForEach(CoachSegment.segments(of: message)) { segment in
                    switch segment {
                    case .text(_, let text):
                        // One Text (AttributedString) so a selection can take any part of it;
                        // no context menu here, it would take the long press from the selection.
                        coachProse(text)
                    case .proposal(let proposal):
                        CoachProposalCard(proposal: proposal, onAnswer: answer(for: proposal), onOpenPlan: onOpenPlan)
                            .sharpitStreamArrival(isStreaming: isStreaming)
                    case .foodLog(let proposal):
                        CoachFoodLogCard(
                            proposal: proposal,
                            onAnswer: answer(for: proposal),
                            onRetry: retry(for: proposal),
                            onOpenNutrition: onOpenNutrition,
                            isReplying: isReplying
                        )
                        .sharpitStreamArrival(isStreaming: isStreaming)
                    case .workout(_, let workout):
                        CoachWorkoutCard(workout: workout, onAdd: addToPlan(workout))
                            .sharpitStreamArrival(isStreaming: isStreaming)
                    case .dataCard(_, let card):
                        CoachDataCardView(card: card)
                    case .questions(let id, let questions):
                        // Answerable on the thread's last answer only, as the follow-ups.
                        CoachQuestionsCard(id: id, questions: questions, onAnswer: onFollowUp.map { send in
                            { answers in questions.reply(answers).map(send) }
                        })
                            .sharpitStreamArrival(isStreaming: isStreaming)
                    case .followUps(_, let suggestions):
                        if let onFollowUp {
                            CoachFollowUpsView(suggestions: suggestions, onSelect: onFollowUp)
                                .sharpitStreamArrival(isStreaming: isStreaming)
                        }
                    }
                }
                // A message the coach sent on its own opens what its push opens (web ADR-155).
                if let action = CoachInboxAction(message: message), let router {
                    CoachInboxActionLine(action: action) { router.open($0) }
                }
                if isRecovering {
                    CoachActivityLine(activity: .finishing)
                        .transition(.opacity)
                } else if isStreaming {
                    // What the coach is doing while no words come; gone once they do.
                    if let activity = CoachActivity.current(parts: message.parts ?? []) {
                        CoachActivityLine(activity: activity)
                            .transition(.opacity)
                    }
                } else if !CoachMessageCopy.plainText(of: message).trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    HStack(spacing: 0) {
                        CoachCopyButton(text: CoachMessageCopy.plainText(of: message))
                        if let onFeedback {
                            CoachNotHelpfulButton(given: feedback, onPick: onFeedback)
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .animation(SharpitMotion.fade, value: isStreaming ? CoachActivity.current(parts: message.parts ?? []) == nil : true)
        }
    }

    /// « Ajouter au plan » on a session the coach drew: asked as the athlete's own question, so
    /// the coach answers with a proposal. Only on the thread's last answer, as the follow-ups.
    private func addToPlan(_ workout: CoachWorkout) -> (() -> Void)? {
        guard let onFollowUp else { return nil }
        return { onFollowUp(String(localized: "Ajoute « \(workout.title) » à mon plan.")) }
    }

    private func coachProse(_ markdown: String) -> some View {
        SharpitMarkdownText(markdown: markdown, isStreaming: isStreaming)
    }
}

/// Copies a whole reply: a quiet glyph at its end that turns into a check for a moment, so the
/// tap is confirmed where it was made, then settles back.
private struct CoachCopyButton: View {
    let text: String
    @State private var copied = false

    var body: some View {
        Button {
            UIPasteboard.general.string = text
            withAnimation(SharpitMotion.selection) { copied = true }
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(1.6))
                withAnimation(SharpitMotion.selection) { copied = false }
            }
        } label: {
            Image(systemName: copied ? "checkmark" : "doc.on.doc")
                .font(.system(size: 14, weight: .regular))
                .foregroundStyle(copied ? SharpitColor.foreground : SharpitColor.slate)
                .contentTransition(.symbolEffect(.replace))
                .frame(width: SharpitSpacing.minimumTouchTarget, height: SharpitSpacing.minimumTouchTarget, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.top, -SharpitSpacing.xs)
        .accessibilityLabel(copied ? String(localized: "Copié") : String(localized: "Copier la réponse"))
    }
}

/// « Pas utile » beside « Copier »: why it missed, in one tap (SHARPIT ADR-161). Filled once given;
/// a second choice replaces the first.
private struct CoachNotHelpfulButton: View {
    let given: CoachAnswerFeedbackReason?
    let onPick: (CoachAnswerFeedbackReason) -> Void
    @State private var asking = false

    var body: some View {
        Button {
            asking = true
        } label: {
            Image(systemName: given == nil ? "hand.thumbsdown" : "hand.thumbsdown.fill")
                .font(.system(size: 14, weight: .regular))
                .foregroundStyle(given == nil ? SharpitColor.slate : SharpitColor.foreground)
                .contentTransition(.symbolEffect(.replace))
                .frame(width: SharpitSpacing.minimumTouchTarget, height: SharpitSpacing.minimumTouchTarget, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.top, -SharpitSpacing.xs)
        .accessibilityLabel(String(localized: "Pas utile"))
        .accessibilityValue(given?.label ?? "")
        .confirmationDialog(String(localized: "Qu’est-ce qui n’allait pas ?"), isPresented: $asking, titleVisibility: .visible) {
            ForEach(CoachAnswerFeedbackReason.allCases, id: \.self) { reason in
                Button(reason.label) { onPick(reason) }
            }
        }
    }
}

/// Text put on the pasteboard — labeled turns so a paste reads as a conversation.
enum CoachMessageCopy {
    static func plainText(of message: CoachMessage) -> String {
        let assembled = message.text.trimmingCharacters(in: .whitespacesAndNewlines)
        if !assembled.isEmpty { return message.text }
        return CoachSegment.segments(of: message).compactMap { segment -> String? in
            if case .text(_, let text) = segment {
                let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
                return trimmed.isEmpty ? nil : text
            }
            return nil
        }.joined(separator: "\n\n")
    }

    static func roleLabel(for message: CoachMessage) -> String {
        message.role == .user ? String(localized: "Moi") : String(localized: "Coach")
    }

    /// « Coach\n… » / « Moi\n… » — what selection and long-press put on the pasteboard.
    static func labeledTurn(_ message: CoachMessage) -> String {
        let body = plainText(of: message).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !body.isEmpty else { return "" }
        return "\(roleLabel(for: message))\n\(body)"
    }

    static func labeledTranscript(messages: [CoachMessage]) -> String {
        messages.compactMap { turn -> String? in
            let labeled = labeledTurn(turn)
            return labeled.isEmpty ? nil : labeled
        }.joined(separator: "\n\n")
    }

}

private extension View {
    @ViewBuilder
    func coachCopyMenu(_ text: String) -> some View {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            self
        } else {
            contextMenu {
                Button {
                    UIPasteboard.general.string = text
                } label: {
                    Label("Copier", systemImage: "doc.on.doc")
                }
            }
        }
    }
}

extension CoachMessageRow {
    private func answer(for proposal: CoachProposal) -> ((Bool, String?) -> Void)? {
        guard case .awaiting(let approvalId) = proposal.status, let onAnswer else { return nil }
        return { approved, reason in onAnswer(approvalId, approved, nil, reason) }
    }

    private func answer(for proposal: CoachFoodLogProposal) -> ((Bool, JSONValue?) -> Void)? {
        guard case .awaiting = proposal.status, let onAnswer else { return nil }
        let approvalId = proposal.approvalId
        return { approved, input in onAnswer(approvalId, approved, input, nil) }
    }

    private func retry(for proposal: CoachFoodLogProposal) -> ((JSONValue?) -> Void)? {
        guard case .failed = proposal.status, let onRetry else { return nil }
        let approvalId = proposal.approvalId
        return { input in onRetry(approvalId, input) }
    }
}

/// A coach turn read in order: its prose, its proposals and its cards where the coach made them.
/// Consecutive text parts read as one; reasoning, steps and read-only tools are not shown.
nonisolated enum CoachSegment: Identifiable, Equatable {
    case text(id: String, String)
    case proposal(CoachProposal)
    case foodLog(CoachFoodLogProposal)
    case workout(id: String, CoachWorkout)
    case followUps(id: String, [String])
    case questions(id: String, CoachQuestions)
    case dataCard(id: String, CoachDataCard)

    var id: String {
        switch self {
        case .text(let id, _): id
        case .proposal(let proposal): "proposal-\(proposal.id)"
        case .foodLog(let proposal): "food-\(proposal.id)"
        case .workout(let id, _): "workout-\(id)"
        case .followUps(let id, _): "follow-ups-\(id)"
        case .questions(let id, _): "questions-\(id)"
        case .dataCard(let id, _): "data-card-\(id)"
        }
    }

    static func segments(of message: CoachMessage) -> [CoachSegment] {
        guard let parts = message.parts else {
            return message.text.isEmpty ? [] : [.text(id: "text-0", message.text)]
        }
        var segments: [CoachSegment] = []
        var pending: [String] = []
        func flush() {
            guard !pending.isEmpty else { return }
            segments.append(.text(id: "text-\(segments.count)", pending.joined(separator: "\n\n")))
            pending = []
        }
        for part in parts {
            if part["type"]?.string == "text", let text = part["text"]?.string, !text.isEmpty {
                pending.append(text)
            } else if let food = CoachFoodLogProposal(part: part) {
                flush()
                segments.append(.foodLog(food))
            } else if let proposal = CoachProposal(part: part) {
                flush()
                segments.append(.proposal(proposal))
            } else if let workout = CoachWorkout(part: part) {
                flush()
                segments.append(.workout(id: part["toolCallId"]?.string ?? "\(segments.count)", workout))
            } else if let card = CoachDataCard(part: part) {
                flush()
                segments.append(.dataCard(id: part["toolCallId"]?.string ?? "\(segments.count)", card))
            } else if let questions = CoachQuestions(part: part) {
                flush()
                segments.append(.questions(id: part["toolCallId"]?.string ?? "\(segments.count)", questions))
            } else if let followUps = CoachFollowUps(part: part) {
                flush()
                segments.append(.followUps(id: part["toolCallId"]?.string ?? "\(segments.count)", followUps.suggestions))
            }
        }
        flush()
        return segments
    }
}

/// A new conversation opens on a greeting and nothing else: the ways in stand above the box.
private struct CoachEmptyState: View {
    let greeting: String

    var body: some View {
        Text(greeting)
            .font(SharpitTypography.system(size: 30, weight: .semibold, relativeTo: .title))
            .tracking(-0.6)
            .foregroundStyle(SharpitColor.foreground)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// « Bonjour, Léa » by day, « Bonsoir, Léa » from 18:00 until 5:00; the word alone without a name.
nonisolated enum CoachGreeting {
    static func text(now: Date, firstName: String?, calendar: Calendar = .current) -> String {
        let hour = calendar.component(.hour, from: now)
        let isEvening = hour >= 18 || hour < 5
        let name = firstName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        switch (isEvening, name.isEmpty) {
        case (false, true): return String(localized: "Bonjour")
        case (true, true): return String(localized: "Bonsoir")
        case (false, false): return String(localized: "Bonjour, \(name)")
        case (true, false): return String(localized: "Bonsoir, \(name)")
        }
    }
}

/// The coach's starting points as lines: split by hairlines in the « + » card, bare above the
/// box of an empty thread.
struct CoachQuickActionList: View {
    var actions: [CoachQuickAction] = CoachQuickAction.allCases
    var showsDividers = true
    let onPick: (CoachQuickAction) -> Void
    var inset: CGFloat = SharpitSpacing.md
    /// Lines only as wide as their words, laid from the leading edge.
    var hugsContent = false
    /// ChatGPT's empty-thread lines: the glyph bare, the words at reading size, taller rows.
    var isPlain = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(actions.enumerated()), id: \.element) { index, action in
                if showsDividers, index > 0 { CliniqueDivider().padding(.leading, inset + 44) }
                Button { onPick(action) } label: {
                    HStack(spacing: SharpitSpacing.sm) {
                        Image(systemName: action.symbol)
                            .font(.system(size: isPlain ? 19 : 15, weight: isPlain ? .regular : .medium))
                            .foregroundStyle(isPlain ? SharpitColor.slate : SharpitColor.foreground)
                            .frame(width: 32, height: 32)
                            .background(isPlain ? Color.clear : SharpitColor.tile, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                            .accessibilityHidden(true)
                        Text(action.label)
                            .font(SharpitTypography.body)
                            .foregroundStyle(SharpitColor.foreground)
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                        if !hugsContent { Spacer(minLength: 0) }
                    }
                    .padding(.horizontal, inset)
                    .frame(maxWidth: hugsContent ? nil : .infinity, minHeight: SharpitSpacing.minimumTouchTarget + (isPlain ? 10 : 4), alignment: .leading)
                    .contentShape(.rect)
                }
                .buttonStyle(.sharpitPressable)
            }
        }
    }
}

/// How the coach thread is laid out: the turns before, and the one under way — from the last
/// question on — which fills the screen so the question can rise to its top.
struct CoachThreadLayout {
    let earlier: [CoachMessage]
    let current: [CoachMessage]

    init(messages: [CoachMessage]) {
        guard let lastQuestion = messages.lastIndex(where: { $0.role == .user }) else {
            earlier = messages
            current = []
            return
        }
        earlier = Array(messages[..<lastQuestion])
        current = Array(messages[lastQuestion...])
    }

    /// The id of the turn under way, from its question's: the container a sent question rises with.
    static func turnId(_ questionId: String?) -> String {
        "turn-\(questionId ?? "none")"
    }

    /// The id of the thread's last line, which the arrow down scrolls to.
    static let endId = "thread-end"

    /// Past this many points below the screen, the answer has run out of sight.
    static let jumpThreshold: CGFloat = 24

    /// Whether the arrow down shows: the thread goes on below what the screen shows.
    static func showsJumpToLatest(contentHeight: CGFloat, visibleBottom: CGFloat) -> Bool {
        contentHeight - visibleBottom > jumpThreshold
    }
}
