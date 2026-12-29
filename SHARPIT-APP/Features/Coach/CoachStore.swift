import Foundation
import Observation

/// One coach conversation.
///
/// The context is a property of the *next* message, not of the conversation: the athlete
/// attaches a subject, sends, and the tag travels with that turn. Attaching a new one
/// later moves the topic, which is the web's rule (ADR-030).
@MainActor
@Observable
final class CoachStore {
    private(set) var messages: [CoachMessage] = []
    private(set) var isReplying = false
    /// The stream was cut while the coach was writing; its answer is being read back from the
    /// conversation once it is saved (SHARPIT ADR-156).
    private(set) var isRecovering = false
    private(set) var failure: String? { didSet { isQuestionLost = false } }
    /// The last question got no whole answer, for a reason another try may not meet.
    private var isQuestionLost = false
    /// The server's id for this conversation, once it has been saved. Nil for a new one.
    private(set) var conversationId: String?
    /// Bumped when the thread should jump to its end — opening history. The view scrolls; the
    /// store only signals.
    private(set) var endAnchorRevision = 0

    /// What the next message will carry. Set when the athlete arrives from another screen,
    /// and droppable before sending.
    var pendingContext: CoachDiscussContext?
    /// A photo joined to the question being written, ready to send (`CoachPhoto.prepared`).
    var pendingPhoto: Data?

    var draft = ""

    /// What is left of the coach budget, read on open and after each answer. Nil until read,
    /// and kept as it was when a read fails.
    private(set) var quota: V1CoachQuota?
    /// When `quota` was read, so its wait counts from then.
    private(set) var quotaReadAt: Date?
    /// The coach is SharpIt Pro (SHARPIT ADR-097): the quota says so on open, a refusal on send.
    /// The view then shows the Pro teaser where the composer was.
    private(set) var needsPro = false
    /// « Pas utile » given on an answer, by message id: shown at once, sent behind (SHARPIT ADR-161).
    private(set) var answerFeedback: [String: CoachAnswerFeedbackReason] = [:]

    /// Called when the server carried out an approved change, so Plan and Résumé reload.
    var onCalendarChanged: (() -> Void)?

    /// The answers already sent back, so a continuation that fails is not re-sent in a loop
    /// (the web's `lastStepApprovalResponseFingerprint`).
    private var sentApprovals: Set<String> = []

    private let client: any CoachChatServing
    /// Nil where nothing is kept, in previews: the conversation then lives only on screen.
    private let conversations: (any CoachConversationServing)?
    private let tokenProvider: (() async throws -> String)?
    private let quotaClient: (any CoachQuotaServing)?
    private let turns: (any CoachTurnServing)?
    private let feedbackClient: (any CoachAnswerFeedbackServing)?
    /// How often, and how long, a cut answer is waited for: the route's own limit is 300 s.
    private let recoveryPoll: Duration
    private let recoveryLimit: Duration
    /// The in-flight SSE consume task — cancelled by the stop control on the composer.
    private var replyTask: Task<Void, Never>?
    /// Proposals answered while the coach was still writing: laid over what goes on arriving.
    private var earlyAnswers: [([JSONValue]) -> [JSONValue]] = []
    /// True only when the athlete pressed stop.
    private var userStoppedReply = false
    private let quotaGate = LoadGate()

    init(
        client: any CoachChatServing,
        conversations: (any CoachConversationServing)? = nil,
        quota: (any CoachQuotaServing)? = nil,
        turns: (any CoachTurnServing)? = nil,
        feedback: (any CoachAnswerFeedbackServing)? = nil,
        recoveryPoll: Duration = .seconds(2),
        recoveryLimit: Duration = .seconds(300),
        tokenProvider: (() async throws -> String)?
    ) {
        self.client = client
        self.conversations = conversations
        self.quotaClient = quota
        self.turns = turns
        self.feedbackClient = feedback
        self.recoveryPoll = recoveryPoll
        self.recoveryLimit = recoveryLimit
        self.tokenProvider = tokenProvider
    }

    /// Only an answer of a saved conversation can be rated: the server finds it there.
    func canRate(_ message: CoachMessage) -> Bool {
        feedbackClient != nil && conversationId != nil && message.role == .assistant
    }

    /// « Pas utile » on one answer: marked at once, sent behind, unmarked if it fails for good.
    func markNotHelpful(messageId: String, reason: CoachAnswerFeedbackReason) async {
        guard let feedbackClient, let conversationId, let tokenProvider else { return }
        let previous = answerFeedback[messageId]
        answerFeedback[messageId] = reason
        do {
            try await feedbackClient.send(
                conversationId: conversationId, messageId: messageId, reason: reason, token: try await tokenProvider()
            )
        } catch {
            answerFeedback[messageId] = previous
            SharpitWriteFailures.shared.report(String(localized: "Ton avis n’a pas pu partir."))
        }
    }

    func refreshQuota(force: Bool = false) async {
        guard let quotaClient, let tokenProvider else { return }
        await quotaGate.run(force: force) {
            guard let fresh = try? await quotaClient.quota(token: try await tokenProvider()) else {
                return false
            }
            self.quota = fresh
            self.quotaReadAt = .now
            if fresh.isPro {
                self.needsPro = false
            } else if fresh.remainingQuestions > 0 {
                self.needsPro = false
            } else if fresh.dailyQuestions > 0 && fresh.retryAfterSeconds != nil {
                // Free daily quota exhausted for rolling 24h window; isOutOfQuota stops send
                // and shows retry wait in gauge, rather than locking behind Pro teaser.
                self.needsPro = false
            } else {
                self.needsPro = true
            }
            return true
        }
    }

    /// Cuts the live coach stream and the server request. Keeps any partial bubble already shown.
    func stopReply() {
        userStoppedReply = true
        replyTask?.cancel()
        // Closing the connection no longer ends the answer on the server (ADR-156): say it.
        if let turns, let conversationId, let tokenProvider {
            Task { try? await turns.stop(conversationId: conversationId, token: try await tokenProvider()) }
        }
    }

    var canSend: Bool {
        let hasWords = !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        return (hasWords || pendingPhoto != nil) && !isReplying && !isOutOfQuota && !needsPro
    }

    var isOutOfQuota: Bool { CoachQuotaReadout.isSpent(quota, readAt: quotaReadAt) }

    var isEmpty: Bool { messages.isEmpty }

    /// A suggestion under the last answer goes as the athlete's question only while the composer
    /// is empty: it once replaced « Et ça ? » and kept its photo, sending words the athlete never
    /// wrote (2026-12-20). Not over a reply or a proposal waiting, which it would refuse.
    var acceptsSuggestion: Bool {
        draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && pendingPhoto == nil && pendingContext == nil && !isReplying && !hasPendingApproval
    }

    func attach(_ context: CoachDiscussContext) {
        pendingContext = context
    }

    func dropContext() {
        pendingContext = nil
    }

    /// Whether a coach proposal is waiting for the athlete's answer.
    var hasPendingApproval: Bool {
        messages.last?.parts?.contains { $0["state"]?.string == "approval-requested" } ?? false
    }

    func send() async {
        let words = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        // A photo sent alone still asks something.
        let text = words.isEmpty && pendingPhoto != nil ? CoachPhoto.questionWhenAlone : words
        guard !text.isEmpty, !isReplying else { return }

        // A proposal left open is refused by the new question, as on the web.
        for index in messages.indices {
            if let parts = messages[index].parts {
                messages[index].parts = CoachUIParts.dismissingUnresolved(parts)
            }
        }
        let question = CoachMessage(role: .user, text: text, context: pendingContext, photo: pendingPhoto)
        messages.append(question)
        draft = ""
        pendingContext = nil
        pendingPhoto = nil
        failure = nil
        userStoppedReply = false

        // The placeholder is appended before the first chunk so the thread shows the coach has
        // started, rather than staying still until the first word lands.
        let answer = CoachMessage(role: .assistant, text: "", parts: [])
        let history = messages
        messages.append(answer)
        await runStream(into: answer.id, turn: question, history: history)
    }

    /// Whether the question left without its answer can go again.
    var canAskAgain: Bool { isQuestionLost && !isReplying && !isOutOfQuota && !needsPro }

    /// Sends the last question again as it was. It keeps its id, so the server takes it for the one it may already have
    /// saved, and what had come of its answer goes, there as here.
    func askAgain() async {
        guard canAskAgain, let index = messages.lastIndex(where: { $0.role == .user }) else { return }
        messages.removeSubrange((index + 1)...)
        failure = nil
        userStoppedReply = false
        let answer = CoachMessage(role: .assistant, text: "", parts: [])
        let history = messages
        messages.append(answer)
        await runStream(into: answer.id, turn: messages[index], history: history)
    }

    /// The athlete's answer to a proposal card. Once every proposal of the step has one, the
    /// turn goes back to the server, which carries out the approved ones and goes on writing in
    /// the same message — the web's `addToolApprovalResponse` and `sendAutomaticallyWhen`.
    /// `replacingInput` updates the tool input before approval (edited meal / grams on logFoods).
    func respond(
        to approvalId: String,
        approved: Bool,
        replacingInput: JSONValue? = nil,
        reasonOverride: String? = nil
    ) async {
        let answer: ([JSONValue]) -> [JSONValue] = {
            CoachUIParts.responding($0, approvalId: approvalId, approved: approved, replacingInput: replacingInput, reasonOverride: reasonOverride)
        }
        if isReplying, let index = messages.indices.last, let parts = messages[index].parts {
            earlyAnswers.append(answer)
            messages[index].parts = answer(parts)
        }
        await waitForReply()
        guard !isReplying, let index = messages.indices.last,
              messages[index].role == .assistant, let parts = messages[index].parts
        else { return }

        let answered = answer(CoachUIParts.droppingUnfinished(parts))
        messages[index].parts = answered
        failure = nil

        guard CoachUIParts.isCompleteWithApprovalResponses(answered),
              let fingerprint = CoachUIParts.approvalFingerprint(answered),
              !sentApprovals.contains(fingerprint)
        else { return }
        sentApprovals.insert(fingerprint)
        await runStream(into: messages[index].id, turn: messages[index], history: messages)
    }

    /// Re-sends a failed approval. `sentApprovals` would otherwise ignore the same fingerprint.
    /// Pair with the web's toolCallId idempotency — merge this after that SHARPIT-WEBAPP PR.
    func retry(approvalId: String, replacingInput: JSONValue? = nil) async {
        await waitForReply()
        guard !isReplying, let index = messages.indices.last,
              messages[index].role == .assistant, let parts = messages[index].parts
        else { return }

        messages[index].parts = CoachUIParts.reopening(parts, approvalId: approvalId)
        clearSentApproval(containing: approvalId)
        await respond(to: approvalId, approved: true, replacingInput: replacingInput)
    }

    /// Owns the stream task so the composer stop control can cancel it.
    private func runStream(into id: String, turn: CoachMessage, history: [CoachMessage]) async {
        let task = Task { await stream(into: id, turn: turn, history: history) }
        replyTask = task
        await task.value
        if replyTask == task { replyTask = nil }
        await refreshQuota(force: true)
    }

    /// Waits for the coach to finish writing. Cut instead, the tool it was writing stayed open for ever, and a
    /// second proposal still to come was lost (the athlete's thread, 2026-12-29).
    private func waitForReply() async {
        guard let replyTask else { return }
        await replyTask.value
        if self.replyTask == replyTask { self.replyTask = nil }
    }

    /// Drops fingerprints that include `approvalId`, so a failed send can go out once more.
    private func clearSentApproval(containing approvalId: String) {
        sentApprovals = Set(sentApprovals.filter { fingerprint in
            !fingerprint.split(separator: "|").map(String.init).contains(approvalId)
        })
    }

    /// Streams the server's answer to `turn` into the coach turn `id`, building its parts chunk
    /// by chunk. The coach turn takes the id the server gives it, which is the one it saves.
    private func stream(into id: String, turn: CoachMessage, history: [CoachMessage]) async {
        isReplying = true
        earlyAnswers = []
        defer { isReplying = false }

        guard let tokenProvider else {
            dropEmptyAnswer()
            failure = String(localized: "Connecte-toi pour parler au coach.")
            return
        }

        let appliedBefore = messages.first { $0.id == id }?.parts.map(CoachUIParts.appliedChanges) ?? 0
        do {
            let token = try await tokenProvider()
            let request = await chatRequest(turn: turn, history: history, token: token)
            var assembler = CoachUIMessageAssembler(parts: messages.first { $0.id == id }?.parts ?? [])
            var answerId = id

            /// Words come faster than a screen draws: shown thirty times a second, all the rest at once.
            func show() {
                guard let index = messages.firstIndex(where: { $0.id == answerId }) else { return }
                if let serverId = assembler.messageId, serverId != answerId {
                    messages[index] = messages[index].reidentified(as: serverId)
                    answerId = serverId
                }
                messages[index].parts = earlyAnswers.reduce(assembler.parts) { $1($0) }
                messages[index].text = assembler.text
                CoachReplyLiveActivityController.shared.update(steps: CoachActivity.steps(parts: assembler.parts))
            }
            var shownAt = ContinuousClock.now - .seconds(1), isBehind = false
            do {
                for try await chunk in client.reply(to: request, token: token) {
                    try Task.checkCancellation()
                    assembler.apply(chunk)
                    let isWords = chunk["type"]?.string == "text-delta" || chunk["type"]?.string == "reasoning-delta"
                    isBehind = isWords && ContinuousClock.now - shownAt < .milliseconds(33)
                    if isBehind { continue }
                    show()
                    shownAt = .now
                }
                if isBehind { show() }
            } catch {
                // What had come is kept, whatever cut it.
                if isBehind { show() }
                throw error
            }
            // A stop that lands before the first chunk ends the loop quietly rather than
            // throwing: it is still a stop, not a coach that did not answer.
            try Task.checkCancellation()

            // An answer that never arrived is not an answer; leaving the empty bubble would
            // read as the coach having nothing to say.
            if !CoachUIParts.hasContent(assembler.parts) {
                dropEmptyAnswer()
                failure = String(localized: "Le coach n'a pas répondu. Réessaie.")
                isQuestionLost = holdsQuestion(turn)
                CoachReplyLiveActivityController.shared.markFailed()
            } else {
                CoachReplyLiveActivityController.shared.markReady(
                    preview: CoachReplyPreview.line(from: assembler.text)
                )
            }
            if CoachUIParts.appliedChanges(assembler.parts) > appliedBefore {
                onCalendarChanged?()
            }
        } catch is CancellationError {
            // Keep any words already shown; do not pull a fuller answer the athlete cancelled.
            dropEmptyAnswer()
            if userStoppedReply {
                failure = String(localized: "Réponse arrêtée.")
            }
            userStoppedReply = false
            CoachReplyLiveActivityController.shared.end()
        } catch SharpitAPIError.proRequired {
            needsPro = true
            markContinuationFailed(id: id, message: String(localized: "Le coach est réservé à SharpIt Pro."))
            dropEmptyAnswer()
            CoachReplyLiveActivityController.shared.end()
        } catch let error as SharpitAPIError where error == .unauthorized {
            markContinuationFailed(id: id, message: String(localized: "Session expirée. Reconnecte-toi."))
            dropEmptyAnswer()
            failure = String(localized: "Session expirée. Reconnecte-toi.")
            CoachReplyLiveActivityController.shared.markFailed()
        } catch let error as CoachChatError {
            let message = error.errorDescription ?? String(localized: "La réponse n'a pas abouti. Réessaie.")
            markContinuationFailed(id: id, message: message)
            dropEmptyAnswer()
            returnToComposer(turn)
            failure = error.errorDescription
            // Too long a conversation is refused again, however often it is sent.
            if case .refused(status: 413, _) = error {} else { isQuestionLost = holdsQuestion(turn) }
            CoachReplyLiveActivityController.shared.markFailed()
        } catch {
            // The connection was cut, not the answer: it goes on and is saved server-side.
            if await recoverCutAnswer() { return }
            markContinuationFailed(id: id, message: String(localized: "La réponse n'a pas abouti. Réessaie."))
            dropEmptyAnswer()
            returnToComposer(turn)
            failure = String(localized: "La réponse n'a pas abouti. Réessaie.")
            isQuestionLost = holdsQuestion(turn)
            CoachReplyLiveActivityController.shared.markFailed()
        }
    }

    /// Not one that went back to the composer, nor an answer to a proposal, whose card has its own « Réessayer ».
    private func holdsQuestion(_ turn: CoachMessage) -> Bool {
        turn.role == .user && messages.last { $0.role == .user }?.id == turn.id
    }

    /// A question with a photo, refused or lost before any answer, goes back in the composer:
    /// the photo is kept nowhere else, and the athlete would have to take it again. Left in the
    /// thread when the coach had started to answer, or when something new is already being written.
    private func returnToComposer(_ turn: CoachMessage) {
        guard turn.role == .user, let photo = turn.photo, messages.last?.id == turn.id,
              pendingPhoto == nil, draft.isEmpty
        else { return }
        // One movement: the bubble leaves as the composer grows (Reduce Motion honoured).
        SharpitMotion.run(SharpitMotion.reveal) {
            messages.removeLast()
            pendingPhoto = photo
            draft = turn.text == CoachPhoto.questionWhenAlone ? "" : turn.text
            pendingContext = pendingContext ?? turn.context
        }
    }

    /// Waits for the answer the cut stream was carrying to be written and saved, then reads the
    /// conversation back (ADR-156). True when the thread now holds an answer to show.
    private func recoverCutAnswer() async -> Bool {
        guard let turns, let conversationId, let tokenProvider, !userStoppedReply else { return false }
        isRecovering = true
        defer { isRecovering = false }
        let clock = ContinuousClock()
        let deadline = clock.now.advanced(by: recoveryLimit)
        while clock.now < deadline {
            guard !Task.isCancelled else { return false }
            // A failed read (the network still down) is waited out like a running turn.
            let running = (try? await turns.isRunning(conversationId: conversationId, token: try await tokenProvider())) ?? true
            if !running { break }
            try? await Task.sleep(for: recoveryPoll)
        }
        guard await load(conversationId: conversationId),
              let last = messages.last, last.role == .assistant,
              CoachUIParts.hasContent(last.parts ?? []) || !last.text.isEmpty
        else { return false }
        CoachReplyLiveActivityController.shared.markReady(preview: CoachReplyPreview.line(from: last.text))
        return true
    }

    /// An approval left as `approval-responded` after a cut stream would stick on « Envoi… ».
    /// Mark it failed and clear its fingerprint so « Réessayer » can fire once.
    private func markContinuationFailed(id: String, message: String) {
        guard let index = messages.firstIndex(where: { $0.id == id }),
              let parts = messages[index].parts
        else { return }
        if let fingerprint = CoachUIParts.approvalFingerprint(parts) {
            sentApprovals.remove(fingerprint)
        }
        messages[index].parts = CoachUIParts.markingFailedApprovals(parts, message: message)
    }

    /// Starts again from an empty thread. Refused while an answer is arriving, which would
    /// otherwise land in a conversation the athlete has already left.
    func startNewConversation() {
        guard !isReplying else { return }
        messages = []
        sentApprovals = []
        conversationId = nil
        pendingContext = nil
        draft = ""
        failure = nil
        CoachReplyLiveActivityController.shared.end()
    }

    /// Replaces the thread with a saved conversation. True when it is open.
    @discardableResult
    func open(conversationId id: String) async -> Bool {
        guard !isReplying else { return false }
        return await load(conversationId: id)
    }

    private func load(conversationId id: String) async -> Bool {
        guard let conversations, let tokenProvider else { return false }
        do {
            let conversation = try await conversations.conversation(id: id, token: try await tokenProvider())
            messages = conversation.messages
            sentApprovals = []
            conversationId = conversation.id
            pendingContext = nil
            draft = ""
            failure = nil
            endAnchorRevision += 1
            return true
        } catch {
            failure = String(localized: "Cette conversation n'a pas pu être ouverte.")
            return false
        }
    }

    /// A conversation was deleted from history. If it is the one on screen, the thread goes
    /// with it — keeping it would leave the next answer saved into nothing.
    func forget(conversationId id: String) {
        guard conversationId == id else { return }
        startNewConversation()
    }

    /// A stored conversation sends only the turn: the server reads the thread and saves the
    /// answer. The first question creates the conversation before it is sent. Where nothing is
    /// kept (previews), or when the conversation cannot be created, the whole thread goes and
    /// the answer is still shown, only not saved.
    private func chatRequest(turn: CoachMessage, history: [CoachMessage], token: String) async -> CoachChatRequest {
        guard let conversations else { return .thread(history) }
        if let conversationId {
            return .stored(conversationId: conversationId, message: turn)
        }
        do {
            let created = try await SharpitRetry.run {
                try await conversations.create(messages: [turn], token: token)
            }
            conversationId = created
            return .stored(conversationId: created, message: turn)
        } catch {
            return .thread(history)
        }
    }

    private func dropEmptyAnswer() {
        if let last = messages.last, last.role == .assistant, !CoachUIParts.hasContent(last.parts ?? []),
           last.text.isEmpty {
            messages.removeLast()
        }
    }
}
