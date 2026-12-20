import ClerkKit
import SwiftData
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
    /// The « + »: a card grown out of it over the keyboard, on its page.
    @State private var panel = CoachAttachPanelModel()
    /// A photographed meal's card whose « Ajouter au journal » opened the review (ADR-219).
    @State private var mealToLog: CoachMealToLog?
    /// A question sent travels from the box to its bubble (`CoachSendFlight`).
    @State private var flight = CoachSendFlight()
    /// Where the box's words and photo are, to launch the flight from them.
    @State private var fieldFrame: CGRect = .zero
    @State private var thumbnailFrame: CGRect?
    /// The meals logged from this thread's cards, by card id: the card then says where.
    @State private var loggedMeals: [String: FoodLogMeal] = [:]
    /// The one-time notice, asked before the card's camera or photos open.
    @State private var showsPhotoNotice = false
    /// The page the notice was asked for: opened once the athlete agreed.
    @State private var pageAfterNotice: CoachPanelPage?
    /// The sessions the pickers offer, read when the tab opens.
    @State private var subjects: CoachSubjectsStore
    /// The microphone held down: dictating until it is let go.
    @State private var isHoldingMic = false
    /// The held finger slid far enough left to drop what it said.
    @State private var holdCancels = false
    @State private var holdStarts: Task<Void, Never>?
    /// A hold just ended: the button's own tap, which follows on the lift, is not a new one.
    @State private var holdSwallowsTap = false
    @Environment(SharpitToastCenter.self) private var toastCenter: SharpitToastCenter?
    /// The camera or the library asked for from the « + »: opened behind the one-time notice.
    @State private var photoRequest: PhotoSource?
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
                if showsJumpToLatest, !store.isEmpty {
                    jumpToLatestButton
                        .padding(.bottom, SharpitSpacing.sm)
                }
            }
                // A bar rather than a stacked row: the system then knows the composer is
                // chrome and keeps the tab bar below it instead of over it.
                .safeAreaInset(edge: .bottom, spacing: 0) { composer }
                .overlay { CoachSendFlightLayer(flight: flight) }
                .coordinateSpace(.named(CoachSendFlightLayer.space))
                .environment(flight)
                .onDisappear { dictation.stop() }
                // The thread reads on one sheet under the coach's wash.
                .cliniqueSheet(wash: .coach)
                #if DEBUG
                .task { await askDemoQuestions() }
                #endif
            .photoPicking($photoRequest) { joinPhoto($0) }
            // The card comes back on the page asked for once the notice is gone and agreed to.
            .sheet(isPresented: $showsPhotoNotice, onDismiss: {
                guard let page = pageAfterNotice, PhotoSendingPreference.isAccepted() else { return }
                pageAfterNotice = nil
                openCard(on: page, fromLines: false)
            }) {
                PhotoSendingNoticeSheet()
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
                        putKeyboardAway()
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
            .onChange(of: panel.page) { _, page in
                if panel.isOpen { holdKeysIfTaken(by: page) }
            }
            .sheet(item: $mealToLog) { item in
                if let tokenProvider {
                    NavigationStack {
                        CoachMealLogSheet(item: item, tokenProvider: tokenProvider) { meal in
                            loggedMeals[item.key] = meal
                            mealToLog = nil
                        }
                    }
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
        .simultaneousGesture(TapGesture().onEnded { putKeyboardAway() })
        .simultaneousGesture(
            DragGesture(minimumDistance: 12).onChanged { drag in
                if store.isEmpty, composerIsFocused || panel.isOpen, drag.translation.height > 12 { putKeyboardAway() }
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
            if let id { flight.attach(to: id) }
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
            } : nil,
            onLogMeal: tokenProvider == nil ? nil : { key, meal in mealToLog = CoachMealToLog(key: key, meal: meal) },
            loggedMeals: loggedMeals,
            answersPhoto: store.messages.firstIndex(where: { $0.id == message.id }).map { index in
                index > 0 && store.messages[index - 1].photo != nil
            } ?? false
        )
        .id(message.id)
    }

    /// A suggestion under the last answer, sent as the athlete's question — not while a reply runs
    /// or a proposal waits, since a new question would refuse it.
    private func followUpHandler(for message: CoachMessage) -> ((String) -> Void)? {
        guard message.id == store.messages.last?.id, store.acceptsSuggestion, !dictation.isListening else { return nil }
        return { question in
            dictation.stop()
            putKeyboardAway()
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
            putKeyboardAway()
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
        // A picture on its way already has its room: the box opens while it is still held.
        dictation.isListening || store.pendingContext != nil || store.pendingPhoto != nil || panel.landing != nil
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
            if showsSuggestions {
                // An empty thread's ways in, low, where the thumb is: the whole list, so the « + »
                // stays away until a conversation runs.
                // Each as wide as its words: the space beside them stays the thread's, where a touch
                // puts the keyboard away (the athlete's remark, 2026-12-19).
                CoachQuickActionList(actions: panelActions, showsDividers: false, onPick: start, inset: SharpitSpacing.xs, hugsContent: true, isPlain: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .transition(.opacity)
            }
            SharpitGlassGroup { composerBox }
                // Unseen: it owns the window the « + »'s card is drawn in, over the keyboard.
                .background {
                    CoachAttachOverlay(isOpen: panel.isOpen, overKeyboard: panel.holdsKeyboard, card: attachCard)
                        .frame(width: 1, height: 1)
                        .accessibilityHidden(true)
                }
                // Unseen: the empty keyboard that holds the keys' place while the card is open.
                .background(alignment: .bottomLeading) {
                    CoachKeyboardHold(isHolding: $panel.holdsKeyboard)
                        .frame(width: 1, height: 1)
                        .opacity(0.01)
                        .accessibilityHidden(true)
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
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(CoachSendFlightLayer.space)) } action: { thumbnailFrame = $0 }
                .padding(.leading, SharpitSpacing.xs)
                .padding(.top, SharpitSpacing.xs)
                // Sent, it leaves at once: its copy is already flying to the bubble.
                .opacity(flight.isActive ? 0 : 1)
                .transition(.scale(scale: 0.9, anchor: .bottomLeading).combined(with: .opacity))
            } else if panel.landing != nil {
                // The picture's place, open before it lands: it shrinks into room already made.
                Color.clear
                    .frame(width: CoachAttachLayout.landingSide, height: CoachAttachLayout.landingSide)
                    .padding(.leading, SharpitSpacing.xs)
                    .padding(.top, SharpitSpacing.xs)
                    .transition(.identity)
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
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(CoachSendFlightLayer.space)) } action: { fieldFrame = $0 }
                // The words leave with the tap: their copy flies, the field never shows them twice.
                .opacity(flight.isActive && flight.wordsFly ? 0 : 1)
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
            openCard(on: .actions, fromLines: false)
        } label: {
            Image(systemName: "plus")
                .font(SharpitTypography.bodyEmphasis)
                .foregroundStyle(SharpitColor.foreground)
                .frame(width: Self.controlHeight, height: Self.controlHeight)
                .contentShape(.rect)
        }
        .buttonStyle(.sharpitPressable)
        .disabled(store.isReplying)
        .accessibilityLabel("Joindre au message")
        // Where the card grows from, on screen.
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { panel.anchor = $0 }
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

    /// The card « + » opens, drawn over the keyboard (`CoachAttachCard`).
    private var attachCard: some View {
        CoachAttachCard(
            model: panel,
            subjects: subjects,
            // The lines over the box leave once a conversation runs: here they stay reachable.
            asks: store.isEmpty ? [] : panelActions,
            hasCamera: CoachCamera.isAvailable,
            onAttachment: join,
            onAsk: start,
            onContext: attach,
            onPhoto: land,
            onAllPhotos: {
                closeCard(toKeyboard: false)
                photoRequest = .library
            },
            onBack: goBack,
            onClose: { closeCard(toKeyboard: panel.holdsKeyboard) }
        )
    }

    /// A line of the card: it turns into the camera or the photos, or asks which session.
    private func join(_ attachment: CoachAttachment) {
        switch attachment {
        case .camera: turn(to: .camera)
        case .library: turn(to: .photos)
        case .plannedSession, .doneSession:
            Task { await subjects.refresh() }
            panel.page = .subjects(.attachment(attachment))
        }
    }

    /// The camera or the photos — after the one-time notice, so neither opens until the
    /// athlete agreed that a photo leaves the iPhone (`docs/adr/0079`).
    private func turn(to page: CoachPanelPage) {
        guard PhotoSendingPreference.isAccepted() else {
            pageAfterNotice = page
            closeCard(toKeyboard: false)
            showsPhotoNotice = true
            return
        }
        panel.page = page
    }

    /// Opens the card; with the keyboard up, an empty keyboard takes the keys' place at once.
    private func openCard(on page: CoachPanelPage, fromLines: Bool) {
        panel.page = page
        panel.opensFromLines = fromLines
        panel.landing = nil
        panel.landingShrinks = false
        panel.landingFlashes = false
        panel.closesInstantly = false
        holdKeysIfTaken(by: page)
        panel.isOpen = true
    }

    /// The menu fits over the box and leaves the keys where they are; the camera, the photos and
    /// the pickers take the keyboard's place, so the keys give way to an empty keyboard of their
    /// height (the athlete's call, 2026-12-20: the keys vanished for a menu that did not need them).
    private func holdKeysIfTaken(by page: CoachPanelPage) {
        if page != .actions, composerIsFocused { panel.holdsKeyboard = true }
    }

    /// Closes the card: back to the keys when they were up, or down with the empty keyboard.
    private func closeCard(toKeyboard: Bool) {
        panel.isOpen = false
        if toKeyboard {
            composerIsFocused = true
        } else {
            panel.holdsKeyboard = false
        }
    }

    /// A picture taken or chosen: the card closes onto the thumbnail's place and hands over to
    /// it — the box shows the photo the moment the card is gone, never both at once.
    private func land(_ image: UIImage) {
        // The shot holds at the card's size an instant — the flash says it was taken — then
        // shrinks onto the thumbnail's place.
        panel.landingFlashes = panel.page == .camera
        // The box opens for it on the same spring, while the picture is still held.
        withAnimation(CoachAttachCard.landingSpring) { panel.landing = image }
        Task {
            async let prepared = Task.detached { CoachPhoto.prepared(image) }.value
            try? await Task.sleep(for: .milliseconds(panel.landingFlashes ? 180 : 60))
            panel.landingShrinks = true
            try? await Task.sleep(for: .milliseconds(380))
            guard let jpeg = await prepared else {
                closeCard(toKeyboard: true)
                panel.landing = nil
                panel.landingShrinks = false
                toastCenter?.show(String(localized: "Cette photo n'a pas pu être jointe."), symbol: "photo", tone: .error)
                return
            }
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) { store.pendingPhoto = jpeg }
            panel.closesInstantly = true
            closeCard(toKeyboard: true)
            // Handed over: the box's room is the photo's now, and goes when it is sent.
            withTransaction(transaction) {
                panel.landing = nil
                panel.landingShrinks = false
            }
        }
    }

    /// Made small off the main thread, then laid in the box; the keyboard comes back.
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

    /// Back to the card's lines; a starting point's picker, opened from a line over the box,
    /// simply closes.
    private func goBack() {
        if panel.opensFromLines {
            closeCard(toKeyboard: panel.holdsKeyboard)
            return
        }
        panel.page = .actions
    }

    /// The keyboard goes down, and the card with it.
    private func putKeyboardAway() {
        composerIsFocused = false
        panel.holdsKeyboard = false
        panel.isOpen = false
    }

    private var panelActions: [CoachQuickAction] {
        CoachQuickAction.offered(nutritionIsOn: features?.isOn(.nutrition) ?? true)
    }

    private func start(_ action: CoachQuickAction) {
        guard action.picksASession else {
            attach(action.context(trainingDayId: TrainingDayId.today()))
            return
        }
        // Which session first: the card turns to them, opened on them if it was not (the
        // empty thread's lines live outside it). Read already; refreshed behind.
        Task { await subjects.refresh() }
        if panel.isOpen {
            panel.page = .subjects(.quickAction(action))
        } else {
            openCard(on: .subjects(.quickAction(action)), fromLines: true)
        }
    }

    private func attach(_ context: CoachDiscussContext) {
        SharpitMotion.run(SharpitMotion.selection) { store.attach(context) }
        closeCard(toKeyboard: true)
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
        if ProcessInfo.processInfo.arguments.contains("-SharpitCoachMeal") {
            try? await Task.sleep(for: .seconds(1))
            let picture = UIGraphicsImageRenderer(size: CGSize(width: 1_600, height: 1_200)).image { context in
                UIColor.darkGray.setFill(); context.fill(CGRect(x: 0, y: 0, width: 1_600, height: 1_200))
                UIColor.brown.setFill(); context.cgContext.fillEllipse(in: CGRect(x: 300, y: 200, width: 1_000, height: 800))
            }
            store.pendingPhoto = CoachPhoto.prepared(picture)
            store.draft = "Décris moi mon repas"
            await store.send()
            // The recording's fault: words and a photo in the box, a suggestion under the answer.
            store.pendingPhoto = CoachPhoto.prepared(picture)
            store.draft = "Et ça ?"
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
            start(.adjustSession)
            return
        }
        if ProcessInfo.processInfo.arguments.contains("-SharpitCoachListening") {
            try? await Task.sleep(for: .seconds(1))
            dictation.startDemo { store.draft = $0 }
            return
        }
        if demoOpensQuickActions {
            // The keyboard, then the card over it: its lines, the photos, back, the camera.
            // With `-SharpitCoachOneQuestion` a conversation runs first: the card lists « Demander ».
            try? await Task.sleep(for: .seconds(1))
            for question in demoQuestions {
                store.draft = question
                await store.send()
            }
            composerIsFocused = true
            try? await Task.sleep(for: .seconds(1.6))
            openCard(on: .actions, fromLines: false)
            try? await Task.sleep(for: .seconds(1.6))
            PhotoSendingPreference.accept()
            join(.library)
            try? await Task.sleep(for: .seconds(2.4))
            goBack()
            try? await Task.sleep(for: .seconds(1.4))
            join(.camera)
            try? await Task.sleep(for: .seconds(1.6))
            let picture = UIGraphicsImageRenderer(size: CGSize(width: 900, height: 1_200)).image { context in
                UIColor.systemOrange.setFill(); context.fill(CGRect(x: 0, y: 0, width: 900, height: 1_200))
                UIColor.systemGreen.setFill(); context.cgContext.fillEllipse(in: CGRect(x: 150, y: 300, width: 600, height: 600))
            }
            land(picture)
            // Then the words, and the question flies to the thread with its photo.
            try? await Task.sleep(for: .seconds(2))
            store.draft = String(localized: "C'est bon avant ma course de ce soir ?")
            try? await Task.sleep(for: .seconds(1.2))
            submit()
            return
        }
        for question in demoQuestions {
            try? await Task.sleep(for: .seconds(1.5))
            store.draft = question
            try? await Task.sleep(for: .seconds(0.6))
            launchFlight()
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
        closeCard(toKeyboard: false)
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

    /// The words and the photo leave the box for their bubble; nothing flies under Reduce Motion.
    private func launchFlight() {
        guard !SharpitMotion.reduceMotion else { return }
        let photo = store.pendingPhoto.flatMap(UIImage.init(data:))
        flight.launch(
            text: store.draft.trimmingCharacters(in: .whitespacesAndNewlines),
            wordsFrom: fieldFrame,
            photo: photo,
            photoFrom: photo == nil ? nil : thumbnailFrame
        )
    }

    /// Return and the send button do the same thing: put the keyboard away, and send when
    /// there is something to send. Lowering it on an empty field is deliberate — the
    /// athlete asked to stop writing, and the thread is what they want to see.
    private func submit() {
        dictation.stop()
        putKeyboardAway()
        guard store.canSend else { return }
        launchFlight()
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
    @Environment(CoachSendFlight.self) private var flight: CoachSendFlight?

    private var isFlying: Bool { flight?.hides(message.id) ?? false }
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
    /// Opens the review of a photographed meal before it is logged (ADR-219); nil without a session.
    var onLogMeal: ((String, CoachMeal) -> Void)? = nil
    /// The meals logged from this thread's cards, by card id.
    var loggedMeals: [String: FoodLogMeal] = [:]
    /// The question this answers carried a photo.
    var answersPhoto = false

    var body: some View {
        switch message.role {
        case .user:
            VStack(alignment: .trailing, spacing: SharpitSpacing.xxs) {
                if let context = message.context {
                    CoachContextTag(context: context)
                }
                if let photo = message.photo {
                    CoachPhotoThumbnail(jpeg: photo, side: 148)
                        .opacity(isFlying ? 0 : 1)
                        .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(CoachSendFlightLayer.space)) } action: { frame in
                            flight?.photoLaidOut(frame, for: message.id)
                        }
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
                    // Hidden while its copy flies in from the box, and where the copy lands.
                    .opacity(isFlying ? 0 : 1)
                    .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(CoachSendFlightLayer.space)) } action: { frame in
                        flight?.bubbleLaidOut(frame, for: message.id)
                    }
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
                    case .meal(let id, let meal):
                        let key = "\(message.id)-\(id)"
                        CoachMealCard(
                            meal: meal,
                            onLog: loggedMeals[key] == nil ? onLogMeal.map { log in { log(key, meal) } } : nil,
                            loggedIn: loggedMeals[key]
                        )
                        .sharpitStreamArrival(isStreaming: isStreaming)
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
                    if let activity = CoachActivity.current(parts: message.parts ?? [], afterPhoto: answersPhoto) {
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
            .animation(SharpitMotion.fade, value: isStreaming ? CoachActivity.current(parts: message.parts ?? [], afterPhoto: answersPhoto) == nil : true)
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
    case meal(id: String, CoachMeal)

    var id: String {
        switch self {
        case .text(let id, _): id
        case .proposal(let proposal): "proposal-\(proposal.id)"
        case .foodLog(let proposal): "food-\(proposal.id)"
        case .workout(let id, _): "workout-\(id)"
        case .followUps(let id, _): "follow-ups-\(id)"
        case .questions(let id, _): "questions-\(id)"
        case .dataCard(let id, _): "data-card-\(id)"
        case .meal(let id, _): "meal-\(id)"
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
            } else if let meal = CoachMeal(part: part) {
                flush()
                segments.append(.meal(id: part["id"]?.string ?? "\(segments.count)", meal))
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
                segments.append(.dataCard(id: part["toolCallId"]?.string ?? part["id"]?.string ?? "\(segments.count)", card))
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
