import SwiftUI

/// The coach: a thread and what the athlete says. A question sent rises to the top and its answer unrolls
/// under it, the page never moving by itself.
struct SteelCoachPage: View {
    let store: SteelCoachStore
    let facts: SteelCoachFacts
    let food: SteelFoodStore
    /// The open pains and injuries, told to the body.
    let pains: [V1SensitiveZone]
    let open: SteelOpener
    /// Today's proposal, live.
    var day = SteelCoachDay()
    /// The bar folded into one button; nil where the bar stays.
    var wayBack: SteelWayBack?

    private enum Leaf: Hashable, Identifiable { case talks, memory

        var id: Self { self }
    }

    @State private var leaf: Leaf?
    @State private var scroll = ScrollPosition(idType: String.self)
    @State private var showsEnd = false
    /// Set by a question sent, so that only it rises.
    @State private var rises = false
    @State private var owesInbox = true
    @State private var isAskingPro = false
    /// False while another tab is shown: the page puts itself together each time it is come to.
    @State private var isHere = false
    /// Counts the times the page has come to rest: what it reads waits for that, or it would redraw as it moves.
    @State private var visits = 0
    /// Whether the system's bar is hidden here. Changed only while the page is shown: asked for from behind another
    /// tab, as a strength session ended, it hid the bar of that tab for good.
    @State private var hidesBar: Bool?
    /// False while the page arrives: a second touch on the coach's button fell on the field, and brought the keyboard up.
    @State private var isSettled = false
    @State private var arriving: Task<Void, Never>?
    /// On the way back the bar opens out first, and the words begin to go: gone at once, the page stood blank.
    @State private var unfolds = false
    /// The coach's own button, at the foot of the screen, where the page comes from.
    @State private var button = CGPoint(x: 350, y: 822)
    @State private var dictation = CoachDictation()
    @FocusState private var isWriting: Bool
    @Environment(ShellRouter.self) private var router
    @Environment(ProStore.self) private var pro: ProStore?
    @Environment(CoachInboxStore.self) private var inbox: CoachInboxStore?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private struct BarAsk: Equatable { var folds, isShown: Bool }

    private var talk: CoachStore { store.talk }

    var body: some View {
        thread
            .safeAreaBar(edge: .bottom, spacing: 0) {
                VStack(spacing: 10) {
                    // While the athlete writes, the thread's end is under the words anyway.
                    if showsEnd, !talk.isEmpty, !isWriting { toEnd }
                    SteelCoachBar(store: store, dictation: dictation, isWriting: $isWriting, send: send, askPro: { isAskingPro = true }, wayBack: wayBack.map { way in SteelWayBack(tab: way.tab, tabs: way.tabs) { fold(then: way.go) } }, isHere: isHere && !unfolds, takesTouches: isSettled)
                }
            }
            // Laid from the edge of the screen, never from the system's bar: that one leaves when it pleases, and
            // the pieces jumped as it did. The keyboard still pushes them up.
            .ignoresSafeArea(.container, edges: wayBack == nil ? [] : .bottom)
            .onGeometryChange(for: CGPoint.self) { proxy in
                let frame = proxy.frame(in: .global)
                return CGPoint(x: frame.maxX - 52, y: frame.maxY + proxy.safeAreaInsets.bottom - 52)
            } action: { button = $0 }
            .onChange(of: router.selectedTab, initial: true) { _, tab in arrive(on: tab) }
            .steelBar(talk.isEmpty ? "Coach" : title)
            .toolbar {
                ToolbarItemGroup(placement: .topBarLeading) {
                    Button("Tes conversations", systemImage: "clock") { leave(for: .talks) }
                    Button("Ce que je retiens", systemImage: "brain") { leave(for: .memory) }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Nouvelle conversation", systemImage: "square.and.pencil") { withAnimation(.smooth(duration: 0.3)) { talk.startNewConversation() } }
                        .disabled(talk.isEmpty || talk.isReplying)
                }
            }
            .steelPage()
            .toolbarVisibility(hidesBar ?? (wayBack != nil) ? .hidden : .automatic, for: .tabBar)
            .onChange(of: BarAsk(folds: wayBack != nil, isShown: router.selectedTab == .coach), initial: true) { _, ask in
                if ask.isShown || hidesBar == nil { hidesBar = ask.folds }
            }
            .steelPush(item: $leaf) { leaf in
                Group {
                    switch leaf {
                    case .talks: SteelTalksPage(store: store)
                    case .memory: SteelMemoryPage(store: store, pains: pains, openZones: { away(.zones) })
                    }
                }
            }
            .sheet(isPresented: $isAskingPro, onDismiss: { Task { await talk.refreshQuota(force: true) } }) { if let pro { SteelProPage(store: pro) } }
            .task(id: visits) {
                guard visits > 0 else { return }
                showOffer(isArriving: true)
                await store.readAhead()
            }
            .onChange(of: day.offer?.proposal.decisionId) { showOffer(isArriving: false) }
            .task(id: router.pendingCoachContext) { takeSubject() }
            .task(id: [visits, inbox?.unreadCount ?? 0]) { if visits > 0 { await openInbox() } }
            // Its tab touched again: the thread goes to its latest.
            .onChange(of: router.coachReselectTick) { if !talk.isEmpty { go(to: CoachThreadLayout.endId, anchor: .bottom) } }
            .onChange(of: talk.conversationId) { _, id in if let inbox, id != nil, id == inbox.conversationId { inbox.markSeen() } }
            .onDisappear { dictation.stop() }
    }

    /// The mark leaves the button it was touched on and lands at the head of the page, the field opens out of
    /// the same corner, and the words follow.
    private func arrive(on tab: ShellTab) {
        arriving?.cancel()
        (unfolds, isSettled) = (false, false)
        guard tab == .coach else {
            // Brought by the page it was opened from, and nothing asked: the next visit is about something else.
            if talk.draft.isEmpty, talk.pendingPhoto == nil { talk.dropContext() }
            return isHere = false
        }
        guard !reduceMotion else {
            (isHere, isSettled) = (true, true)
            visits += 1
            return
        }
        arriving = Task {
            // One frame where everything still stands on the button.
            guard (try? await Task.sleep(for: .milliseconds(20))) != nil else { return }
            withAnimation(.spring(duration: 0.42, bounce: 0.12)) { isHere = true }
            guard (try? await Task.sleep(for: .milliseconds(350))) != nil else { return }
            isSettled = true
            guard (try? await Task.sleep(for: .milliseconds(250))) != nil else { return }
            visits += 1
        }
    }

    /// The same way back: the two pieces open out into the bar, which takes their place.
    private func fold(then go: @escaping () -> Void) {
        isWriting = false
        guard !reduceMotion else { return go() }
        guard !unfolds else { return }
        arriving?.cancel()
        // Left once the pieces have landed, whatever it took: a moment sooner, two bars showed side by side.
        withAnimation(.easeOut(duration: 0.14), completionCriteria: .removed) { unfolds = true } completion: { go() }
    }

    // MARK: - Head

    /// The conversation's own name once the server gave it one.
    private var title: String {
        if case .loaded(let talks) = store.history.phase, let name = talks.first(where: { $0.id == talk.conversationId })?.title, !name.isEmpty { return name }
        return String(localized: "Aujourd’hui")
    }

    private func leave(for next: Leaf) {
        isWriting = false
        leaf = next
    }

    /// Another place of the app: the page over this one goes first.
    private func away(_ opening: SteelOpening) {
        leaf = nil
        open(opening)
    }

    // MARK: - Thread

    private var thread: some View {
        let turns = CoachThreadLayout(messages: talk.messages)
        return ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                if talk.isEmpty {
                    SteelCoachStart(facts: facts, day: day, isHere: isHere, button: button, ask: ask, open: open).transition(.opacity)
                        // Dimmed, not gone: under the next page two texts are not read at once, and nothing stands blank.
                        .opacity(unfolds ? 0.2 : 1).animation(unfolds ? .easeOut(duration: 0.12) : nil, value: unfolds)
                }
                Group {
                ForEach(turns.earlier) { turn($0) }
                // Room enough that the turn before leaves the head once a question has risen.
                if !turns.earlier.isEmpty, !turns.current.isEmpty { Color.clear.frame(height: 20) }
                ZStack(alignment: .top) {
                    // The turn under way fills at least the screen, so that its question can rise to the top.
                    if !turns.current.isEmpty { Color.clear.containerRelativeFrame(.vertical) { length, _ in max(0, length - 40) } }
                    VStack(alignment: .leading, spacing: 18) {
                        ForEach(turns.current) { turn($0) }
                        if !talk.isReplying, SteelCoachReading.speaksOfOffer(talk.messages, on: TrainingDayId.today()) { offered }
                        if let failure = talk.failure {
                            VStack(alignment: .leading, spacing: 8) {
                                Text(failure).font(SteelType.label).foregroundStyle(SharpitColor.slate).fixedSize(horizontal: false, vertical: true)
                                // Not tied to the page: closing it must not cut the answer.
                                if talk.canAskAgain { GlassWord(String(localized: "réessayer ?"), size: 16) { Task { await talk.askAgain() } } }
                            }
                            .transition(.opacity.animation(SharpitMotion.gated(.easeOut(duration: SharpitMotion.fadeDuration))))
                        }
                    }
                }
                .id(CoachThreadLayout.turnId(turns.current.first?.id))
                }
                .modifier(SteelComesIn(isHere: isHere, order: 1))
                Color.clear.frame(height: 1).id(CoachThreadLayout.endId)
            }
            .scrollTargetLayout()
            .steelColumn(.reading)
            .padding(.top, SharpitSpacing.xs)
            .padding(.bottom, 12)
        }
        .scrollPosition($scroll)
        // The mark flies in from under the field.
        .scrollClipDisabled(!isHere)
        .scrollDismissesKeyboard(.interactively)
        .simultaneousGesture(TapGesture().onEnded { isWriting = false })
        .scrollBounceBehavior(talk.isEmpty ? .basedOnSize : .always, axes: .vertical)
        .defaultScrollAnchor(talk.isEmpty ? .top : .bottom, for: .initialOffset)
        .scrollIndicators(.hidden)
        .scrollEdgeEffectStyle(.soft, for: .all)
        .onScrollGeometryChange(for: Bool.self) {
            CoachThreadLayout.showsJumpToLatest(contentHeight: $0.contentSize.height, visibleBottom: $0.visibleRect.maxY - $0.contentInsets.bottom)
        } action: { _, shows in
            withAnimation(.smooth(duration: 0.25)) { showsEnd = shows }
        }
        .onChange(of: talk.messages.last { $0.role == .user }?.id) { _, id in
            guard rises, let id else { return }
            rises = false
            go(to: CoachThreadLayout.turnId(id), anchor: .top)
        }
        .onChange(of: talk.endAnchorRevision) { if !talk.isEmpty { go(to: CoachThreadLayout.endId, anchor: .bottom) } }
    }

    /// Today's proposal under the talk about it, still to be answered; then what was decided, here or on Jour.
    @ViewBuilder
    private var offered: some View {
        if let offer = day.offer {
            SteelDecisionCard(offer: offer, suggested: SteelMorningChoice.suggested(in: talk.messages), settle: day.settle)
            .transition(.opacity)
        } else if let decided = day.decided {
            SteelDecidedRow(decided: decided, open: open).transition(.opacity)
        }
    }

    private func turn(_ message: CoachMessage) -> some View {
        SteelTurn(
            store: store, food: food, message: message,
            answersPhoto: talk.messages.firstIndex { $0.id == message.id }.map { $0 > 0 && talk.messages[$0 - 1].photo != nil } ?? false,
            ask: message.id == talk.messages.last?.id && talk.acceptsSuggestion && !dictation.isListening ? { ask($0, about: nil) } : nil,
            isLast: message.id == talk.messages.last?.id, open: away, follow: follow
        )
        .equatable()
        .id(message.id)
    }

    /// Once the new turn is laid out at its full height: scrolled before, it stops at the old end.
    private func go(to id: String, anchor: UnitPoint) {
        Task {
            try? await Task.sleep(for: .milliseconds(60))
            withAnimation(reduceMotion ? nil : .smooth(duration: 0.45)) { scroll.scrollTo(id: id, anchor: anchor) }
        }
    }

    private var toEnd: some View {
        Button { withAnimation(reduceMotion ? nil : .smooth(duration: 0.4)) { scroll.scrollTo(id: CoachThreadLayout.endId, anchor: .bottom) } } label: {
            Image(systemName: "arrow.down").font(.system(size: 14, weight: .semibold)).frame(width: 44, height: 44).contentShape(.circle)
        }
        .buttonStyle(.plain)
        .glassEffect(.regular, in: .circle)
        .accessibilityLabel("Aller à la fin de la réponse")
        .transition(.scale(scale: 0.6).combined(with: .opacity))
    }

    // MARK: - Asking

    private func send() {
        dictation.stop()
        isWriting = false
        guard talk.canSend else { return }
        // Asked in front of the proposal, a question is about it: the coach reads it, and it stays in the thread.
        if talk.isEmpty, day.offer != nil, talk.pendingContext == nil { talk.attach(brief) }
        rises = true
        // Not tied to the page: closing it must not cut the answer.
        Task { await talk.send() }
    }

    private func ask(_ question: String, about context: CoachDiscussContext?) {
        guard !talk.needsPro else { return isAskingPro = true }
        if let context { talk.attach(context) }
        talk.draft = question
        send()
    }

    /// Brought from another page: its subject, and the question already touched there.
    private func takeSubject() {
        if let context = router.consumeCoachContext() {
            // The morning's notification opens on the day itself, not at the foot of an older talk.
            if context == brief, !isBusy, !SteelCoachReading.speaksOfOffer(talk.messages, on: TrainingDayId.today()) { talk.startNewConversation() }
            talk.attach(context)
        }
        guard let question = router.consumeCoachQuestion() else { return }
        talk.draft = question
        // Over an answer or a proposal waiting it stays in the field: sent, it would refuse the proposal.
        if !talk.isReplying, !talk.hasPendingApproval { send() }
    }

    private var brief: CoachDiscussContext { CoachDiscuss.describe(.morningBrief(trainingDayId: TrainingDayId.today())) }

    private var isBusy: Bool {
        talk.isReplying || talk.hasPendingApproval || !talk.draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || talk.pendingContext != nil
            || router.pendingCoachContext != nil || router.pendingCoachQuestion != nil
    }

    /// A new proposal opens a thread of its own on arriving, the last one kept in the history; never under the eyes.
    private func showOffer(isArriving: Bool) {
        guard router.selectedTab == .coach, day.isNew else { return }
        if !talk.isEmpty, !SteelCoachReading.speaksOfOffer(talk.messages, on: TrainingDayId.today()) {
            guard isArriving, !isBusy else { return }
            talk.startNewConversation()
        }
        day.seen()
    }

    /// The bar's mark promised them: arriving shows them, but never over an exchange under way.
    private func openInbox() async {
        guard let inbox, let id = inbox.conversationId else { return }
        let isArriving = owesInbox
        owesInbox = false
        let opening = CoachInboxOpening.decide(
            unread: inbox.unreadCount, isInboxOnScreen: talk.conversationId == id, isThreadEmpty: talk.messages.isEmpty,
            // Today's proposal goes first: the mark stays on for the rest.
            isBusy: isBusy || day.offer != nil,
            isArriving: isArriving
        )
        if opening != .nothing, await talk.open(conversationId: id) { inbox.markSeen() }
    }

    /// A message the coach sent by itself opens what its notification opens.
    private func follow(_ destination: NotificationDestination) { open(.notification(destination)) }
}

/// What follows the mark onto the page: up a little, one after the other. Never a blur: redrawn at each frame.
private struct SteelComesIn: ViewModifier {
    let isHere: Bool
    let order: Int

    func body(content: Content) -> some View {
        content
            .offset(y: isHere ? 0 : 22)
            .opacity(isHere ? 1 : 0)
            .animation(SharpitMotion.gated(isHere ? .spring(duration: 0.4, bounce: 0).delay(0.16 + 0.035 * Double(order)) : .easeOut(duration: 0.12)), value: isHere)
    }
}

/// An empty thread: the one thing worth bringing up, and a few ways in.
private struct SteelCoachStart: View {
    let facts: SteelCoachFacts
    let day: SteelCoachDay
    let isHere: Bool
    let button: CGPoint
    let ask: (String, CoachDiscussContext?) -> Void
    let open: SteelOpener

    var body: some View {
        let opening = SteelCoachReading.opening(facts)
        VStack(alignment: .leading, spacing: 0) {
            SteelKnot(size: 60, isStill: true)
                .visualEffect { [isHere, button] mark, proxy in
                    let place = proxy.frame(in: .global)
                    return mark.rotationEffect(.degrees(isHere ? 0 : -360)).scaleEffect(isHere ? 1 : 0.6).offset(x: isHere ? 0 : button.x - place.midX, y: isHere ? 0 : button.y - place.midY)
                }
                .padding(.leading, -8)
            if let offer = day.offer { asking(offer) } else { usual(opening) }
        }
        .padding(.top, SharpitSpacing.xl)
    }

    /// Today's change of plan, still to be answered: nothing else is brought up beside it.
    private func asking(_ offer: SteelDayOffer) -> some View {
        VStack(alignment: .leading, spacing: 24) {
            SteelMorningReason(offer: offer, size: 26).modifier(SteelComesIn(isHere: isHere, order: 0))
            SteelDecisionCard(offer: offer, settle: day.settle).modifier(SteelComesIn(isHere: isHere, order: 1))
            SteelMorningWords(isEasier: offer.isEasier) { ask($0, CoachDiscuss.describe(.morningBrief(trainingDayId: TrainingDayId.today()))) }
                .modifier(SteelComesIn(isHere: isHere, order: 2))
        }
        .padding(.top, SharpitSpacing.md)
        .transition(.opacity)
    }

    private func usual(_ opening: SteelCoachOpening) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            SteelWordFlow {
                SteelSentence(opening.lead)
                if let word = opening.word, let question = opening.question { GlassWord(word, size: 26) { ask(question, opening.context) } }
            }
            .padding(.top, SharpitSpacing.md)
            .modifier(SteelComesIn(isHere: isHere, order: 0))
            if let why = opening.why { Text(why).font(SteelType.label).lineSpacing(2).foregroundStyle(SharpitColor.slate).fixedSize(horizontal: false, vertical: true).padding(.top, SharpitSpacing.sm).modifier(SteelComesIn(isHere: isHere, order: 1)) }
            if let ends = opening.curveEnds {
                VStack(spacing: 4) {
                    SteelCurve(values: opening.curve, ink: .moss).frame(height: 84)
                    SteelEnds(from: ends.from, to: ends.to)
                }
                .padding(.top, SharpitSpacing.lg)
                .modifier(SteelComesIn(isHere: isHere, order: 1))
            }
            if let decided = day.decided {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Décidé aujourd’hui").font(SteelType.note).foregroundStyle(SharpitColor.slate)
                    SteelDecidedRow(decided: decided, open: open)
                }
                .padding(.top, SharpitSpacing.xl)
                .modifier(SteelComesIn(isHere: isHere, order: 1))
            }
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(SteelCoachReading.hints(facts).enumerated()), id: \.element.id) { index, hint in
                    Button { ask(hint.text, hint.context) } label: {
                        SteelItem(hint.text, mark: SteelEngraving(mark: .symbol(hint.symbol), ink: hint.ink, isLit: true, size: 28)).frame(minHeight: 54)
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint("Envoie cette question au coach")
                    .modifier(SteelComesIn(isHere: isHere, order: 2 + index))
                }
            }
            .padding(.top, SharpitSpacing.xl)
        }
        .transition(.opacity)
    }
}
