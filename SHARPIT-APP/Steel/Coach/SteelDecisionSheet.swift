import SwiftUI

/// The coach come to where the question was asked: why it proposes a change, the change itself, and a word
/// back. Its thread is the coach's own, so what is said here is found again in its tab.
struct SteelDecisionSheet: View {
    let offer: SteelDayOffer
    let store: SteelCoachStore
    let food: SteelFoodStore
    let settle: (MorningAnswer) -> Void
    let open: SteelOpener

    @State private var dictation = CoachDictation()
    @State private var isAskingPro = false
    /// What the page asks for at its first look: the sheet is as high as that, no more.
    @State private var height: CGFloat = 560
    @State private var detent = PresentationDetent.height(560)
    @FocusState private var isWriting: Bool
    @Environment(\.dismiss) private var dismiss
    @Environment(ProStore.self) private var pro: ProStore?

    private var talk: CoachStore { store.talk }
    private var isTalking: Bool { SteelCoachReading.speaksOfOffer(talk.messages, on: TrainingDayId.today()) && talk.messages.contains { $0.role == .user } }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                if isTalking { exchange } else { reason }
                if !(isTalking && talk.isReplying) {
                    SteelDecisionCard(offer: offer, suggested: isTalking ? SteelMorningChoice.suggested(in: talk.messages) : nil) { answer in
                        settle(answer)
                        dismiss()
                    }
                    .transition(.opacity)
                }
                if !isTalking { SteelMorningWords(isEasier: offer.isEasier, ask: ask) }
            }
            .padding(.horizontal, 24)
            .padding(.top, SharpitSpacing.xl)
            .padding(.bottom, 10)
            .animation(SharpitMotion.gated(.smooth(duration: 0.3)), value: talk.isReplying)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { fit($0) }
        }
        .scrollIndicators(.hidden)
        .scrollBounceBehavior(.basedOnSize)
        .scrollDismissesKeyboard(.interactively)
        .defaultScrollAnchor(isTalking ? .bottom : .top, for: .sizeChanges)
        .safeAreaBar(edge: .bottom, spacing: 0) {
            SteelCoachBar(store: store, dictation: dictation, isWriting: $isWriting, send: send, askPro: { isAskingPro = true }).padding(.top, SharpitSpacing.xs)
        }
        .foregroundStyle(SharpitColor.foreground)
        .tint(SharpitColor.foreground)
        .presentationDetents([.height(height), .large], selection: $detent)
        .presentationDragIndicator(.visible)
        // Plain, not glass: Jour's ring glowed behind the words.
        .presentationBackground(SharpitColor.card)
        .sheet(isPresented: $isAskingPro, onDismiss: { Task { await talk.refreshQuota(force: true) } }) { if let pro { SteelProPage(store: pro) } }
        .task { await talk.refreshQuota() }
        .onDisappear { dictation.stop() }
    }

    private var reason: some View {
        HStack(alignment: .top, spacing: 12) {
            SteelKnot(size: 28, isStill: true)
            SteelMorningReason(offer: offer)
        }
    }

    /// The last thing said and its answer: what was before is in the coach's tab.
    private var exchange: some View {
        ForEach(CoachThreadLayout(messages: talk.messages).current) { message in
            SteelTurn(
                store: store, food: food, message: plain(message), answersPhoto: false, ask: nil, isLast: message.id == talk.messages.last?.id,
                open: { away($0) }, follow: { away(.notification($0)) }
            )
            .equatable()
        }
    }

    /// What it is about stands under it: the tag that says so is left to the coach's tab.
    private func plain(_ message: CoachMessage) -> CoachMessage {
        var message = message
        message.context = nil
        return message
    }

    private func away(_ opening: SteelOpening) {
        dismiss()
        open(opening)
    }

    /// The sheet opens as high as its words and card, and grows once with the talk.
    private func fit(_ content: CGFloat) {
        guard !isTalking, !isWriting else { return }
        let next = (content + 92).rounded()
        guard abs(next - height) > 2 else { return }
        let follows = detent != .large
        height = next
        if follows { detent = .height(next) }
    }

    private func ask(_ words: String) {
        guard !talk.needsPro else { return isAskingPro = true }
        talk.draft = words
        send()
    }

    private func send() {
        dictation.stop()
        isWriting = false
        guard talk.canSend else { return }
        // A talk about something else is left as it is, in the history.
        if !talk.isEmpty, !isTalking {
            let words = talk.draft
            talk.startNewConversation()
            talk.draft = words
        }
        if talk.isEmpty { talk.attach(CoachDiscuss.describe(.morningBrief(trainingDayId: TrainingDayId.today()))) }
        detent = .large
        // Not tied to the sheet: closing it must not cut the answer.
        Task { await talk.send() }
    }
}
