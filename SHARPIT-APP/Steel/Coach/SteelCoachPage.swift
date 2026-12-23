import SwiftUI

/// The coach: a thread and what the athlete says. A question sent rises to the top and its answer unrolls
/// under it, the page never moving by itself.
struct SteelCoachPage: View {
    let store: SteelCoachStore
    let facts: SteelCoachFacts
    let food: SteelFoodStore
    /// The open pains and injuries, told to the body.
    let pains: [V1SensitiveZone]
    let back: String
    let open: SteelOpener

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
    @State private var dictation = CoachDictation()
    @FocusState private var isWriting: Bool
    @Namespace private var doors
    @Environment(ShellRouter.self) private var router
    @Environment(ProStore.self) private var pro: ProStore?
    @Environment(CoachInboxStore.self) private var inbox: CoachInboxStore?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dismiss) private var dismiss

    private var talk: CoachStore { store.talk }

    var body: some View {
        thread
            .safeAreaBar(edge: .top, spacing: 0) { head }
            .safeAreaBar(edge: .bottom, spacing: 0) {
                VStack(spacing: 10) {
                    // While the athlete writes, the thread's end is under the words anyway.
                    if showsEnd, !talk.isEmpty, !isWriting { toEnd }
                    SteelCoachBar(store: store, dictation: dictation, isWriting: $isWriting, back: back, close: { dismiss() }, send: send, askPro: { isAskingPro = true })
                }
            }
            .steelPage()
            .fullScreenCover(item: $leaf) { leaf in
                Group {
                    switch leaf {
                    case .talks: SteelTalksPage(store: store)
                    case .memory: SteelMemoryPage(store: store, pains: pains, openZones: { away(.zones) })
                    }
                }
                .navigationTransition(.zoom(sourceID: leaf, in: doors))
            }
            .sheet(isPresented: $isAskingPro, onDismiss: { Task { await talk.refreshQuota(force: true) } }) { if let pro { SharpitProPaywallSheet(store: pro) } }
            .task { await store.readAhead() }
            .task(id: router.pendingCoachContext) { takeSubject() }
            .task(id: inbox?.unreadCount) { await openInbox() }
            .onChange(of: talk.conversationId) { _, id in if let inbox, id != nil, id == inbox.conversationId { inbox.markSeen() } }
            .onDisappear { dictation.stop() }
    }

    // MARK: - Head

    private var head: some View {
        HStack(spacing: 8) {
            Text(talk.isEmpty ? SteelWords.moment(.now, hour: facts.hour) : title).font(SteelType.note).opacity(0.78).lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading).accessibilityAddTraits(.isHeader)
            GlassEffectContainer(spacing: 8) {
                HStack(spacing: 8) {
                    if !talk.isEmpty {
                        round("square.and.pencil", String(localized: "Nouvelle conversation")) { withAnimation(.smooth(duration: 0.3)) { talk.startNewConversation() } }
                            .disabled(talk.isReplying)
                    }
                    round("clock", String(localized: "Tes conversations")) { leave(for: .talks) }.matchedTransitionSource(id: Leaf.talks, in: doors)
                    round("bookmark", String(localized: "Ce que je retiens")) { leave(for: .memory) }.matchedTransitionSource(id: Leaf.memory, in: doors)
                }
            }
        }
        .steelColumn()
        .padding(.bottom, 8)
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }

    /// The conversation's own name once the server gave it one.
    private var title: String {
        if case .loaded(let talks) = store.history.phase, let name = talks.first(where: { $0.id == talk.conversationId })?.title, !name.isEmpty { return name }
        return String(localized: "Aujourd’hui")
    }

    private func round(_ symbol: String, _ name: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { Image(systemName: symbol).font(.system(size: 17, weight: .medium)).frame(width: 46, height: 46).contentShape(.circle) }
            .buttonStyle(.plain)
            .glassEffect(.regular.interactive(), in: .circle)
            .accessibilityLabel(name)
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
                    SteelCoachStart(facts: facts, ask: ask).transition(.opacity)
                }
                ForEach(turns.earlier) { turn($0) }
                // Room enough that the turn before leaves the head once a question has risen.
                if !turns.earlier.isEmpty, !turns.current.isEmpty { Color.clear.frame(height: 20) }
                ZStack(alignment: .top) {
                    // The turn under way fills at least the screen, so that its question can rise to the top.
                    if !turns.current.isEmpty { Color.clear.containerRelativeFrame(.vertical) { length, _ in max(0, length - 40) } }
                    VStack(alignment: .leading, spacing: 18) {
                        ForEach(turns.current) { turn($0) }
                        if let failure = talk.failure { Text(failure).font(SteelType.label).opacity(0.86).fixedSize(horizontal: false, vertical: true) }
                    }
                }
                .id(CoachThreadLayout.turnId(turns.current.first?.id))
                Color.clear.frame(height: 1).id(CoachThreadLayout.endId)
            }
            .scrollTargetLayout()
            .steelColumn()
            .padding(.top, 8)
            .padding(.bottom, 12)
        }
        .scrollPosition($scroll)
        .scrollDismissesKeyboard(.interactively)
        .simultaneousGesture(TapGesture().onEnded { isWriting = false })
        .scrollBounceBehavior(talk.isEmpty ? .basedOnSize : .always, axes: .vertical)
        .defaultScrollAnchor(talk.isEmpty ? .top : .bottom, for: .initialOffset)
        .scrollIndicators(.hidden)
        .scrollEdgeEffectStyle(.soft, for: .bottom)
        .scrollEdgeEffectHidden(true, for: .top)
        // Gone before the head: blurred under it, large words still crossed the conversation's name.
        .mask {
            VStack(spacing: 0) {
                LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom).frame(height: 18)
                Color.black
            }
            .padding(.top, -10)
            .ignoresSafeArea(edges: .bottom)
        }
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

    private func turn(_ message: CoachMessage) -> some View {
        SteelTurn(
            store: store, food: food, message: message,
            answersPhoto: talk.messages.firstIndex { $0.id == message.id }.map { $0 > 0 && talk.messages[$0 - 1].photo != nil } ?? false,
            ask: message.id == talk.messages.last?.id && talk.acceptsSuggestion && !dictation.isListening ? { ask($0, about: nil) } : nil,
            open: away, follow: follow
        )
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
        if let context = router.consumeCoachContext() { talk.attach(context) }
        guard let question = router.consumeCoachQuestion() else { return }
        talk.draft = question
        // Over an answer or a proposal waiting it stays in the field: sent, it would refuse the proposal.
        if !talk.isReplying, !talk.hasPendingApproval { send() }
    }

    /// The bar's mark promised them: arriving shows them, but never over an exchange under way.
    private func openInbox() async {
        guard let inbox, let id = inbox.conversationId else { return }
        let isArriving = owesInbox
        owesInbox = false
        let opening = CoachInboxOpening.decide(
            unread: inbox.unreadCount, isInboxOnScreen: talk.conversationId == id, isThreadEmpty: talk.messages.isEmpty,
            isBusy: talk.isReplying || talk.hasPendingApproval || !talk.draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || talk.pendingContext != nil
                || router.pendingCoachContext != nil || router.pendingCoachQuestion != nil,
            isArriving: isArriving
        )
        if opening != .nothing, await talk.open(conversationId: id) { inbox.markSeen() }
    }

    /// A message the coach sent by itself opens what its notification opens.
    private func follow(_ destination: NotificationDestination) { open(.notification(destination)) }
}

/// An empty thread: the one thing worth bringing up, and a few ways in.
private struct SteelCoachStart: View {
    let facts: SteelCoachFacts
    let ask: (String, CoachDiscussContext?) -> Void

    var body: some View {
        let opening = SteelCoachReading.opening(facts)
        VStack(alignment: .leading, spacing: 0) {
            SteelEngraving(mark: .drawing(.steelKnotMark), ink: .copper, isLit: true, size: 34)
            SteelWordFlow {
                SteelSentence(opening.lead)
                if let word = opening.word, let question = opening.question { GlassWord(word, size: 30) { ask(question, opening.context) } }
            }
            .padding(.top, 14)
            if let why = opening.why { Text(why).font(SteelType.label).lineSpacing(2).opacity(0.82).fixedSize(horizontal: false, vertical: true).padding(.top, 10) }
            if let ends = opening.curveEnds {
                SteelCurve(values: opening.curve, ink: .moss).frame(height: 84).padding(.top, 22)
                SteelEnds(from: ends.from, to: ends.to).padding(.top, 4)
            }
            VStack(alignment: .leading, spacing: 0) {
                ForEach(SteelCoachReading.hints(facts)) { hint in
                    Button { ask(hint.text, hint.context) } label: {
                        SteelItem(hint.text, mark: SteelEngraving(mark: .symbol(hint.symbol), ink: hint.ink, isLit: true, size: 28)).frame(minHeight: 54)
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint("Envoie cette question au coach")
                }
            }
            .padding(.top, 32)
        }
        .padding(.top, 34)
    }
}
