import Foundation
import Testing
@testable import Sharpit

private final class OneThread: CoachConversationServing, @unchecked Sendable {
    func conversations(token: String) async throws -> [CoachConversationSummary] { [] }
    func conversation(id: String, token: String) async throws -> CoachConversation {
        CoachConversation(id: id, messages: [
            CoachMessage(id: "u1", role: .user, text: "Je pousse demain ?"),
            CoachMessage(id: "a1", role: .assistant, text: "Garde le seuil."),
        ])
    }
    func create(messages: [CoachMessage], token: String) async throws -> String { "c1" }
    func delete(id: String, token: String) async throws {}
}

private actor RecordingFeedback: CoachAnswerFeedbackServing {
    private(set) var sent: [(String, String, CoachAnswerFeedbackReason)] = []
    let fails: Bool
    init(fails: Bool = false) { self.fails = fails }
    func send(conversationId: String, messageId: String, reason: CoachAnswerFeedbackReason, token: String) async throws {
        if fails { throw SharpitAPIError.server }
        sent.append((conversationId, messageId, reason))
    }
}

@MainActor
@Suite struct CoachAnswerFeedbackTests {
    private func store(_ feedback: RecordingFeedback) async -> CoachStore {
        let store = CoachStore(
            client: StubCoachClient(deltas: []),
            conversations: OneThread(),
            feedback: feedback,
            tokenProvider: { "t" }
        )
        _ = await store.open(conversationId: "c1")
        return store
    }

    /// Only the coach's answers of a saved conversation can be rated.
    @Test func onlyASavedAnswerCanBeRated() async {
        let store = await store(RecordingFeedback())
        #expect(store.canRate(CoachMessage(id: "a1", role: .assistant, text: "Garde le seuil.")))
        #expect(!store.canRate(CoachMessage(id: "u1", role: .user, text: "Je pousse demain ?")))
        let unsaved = CoachStore(client: StubCoachClient(deltas: []), feedback: RecordingFeedback(), tokenProvider: { "t" })
        #expect(!unsaved.canRate(CoachMessage(id: "a1", role: .assistant, text: "…")))
    }

    @Test func notHelpfulIsMarkedThenSent() async {
        let feedback = RecordingFeedback()
        let store = await store(feedback)
        await store.markNotHelpful(messageId: "a1", reason: .staleData)
        #expect(store.answerFeedback["a1"] == .staleData)
        let sent = await feedback.sent
        #expect(sent.map(\.0) == ["c1"])
        #expect(sent.map(\.1) == ["a1"])
        #expect(sent.map(\.2) == [.staleData])
    }

    @Test func aFailedSendUnmarksTheAnswer() async {
        let store = await store(RecordingFeedback(fails: true))
        await store.markNotHelpful(messageId: "a1", reason: .tone)
        #expect(store.answerFeedback["a1"] == nil)
    }

    @Test func theReasonsAreTheServers() {
        #expect(CoachAnswerFeedbackReason.allCases.map(\.rawValue) == [
            "INACCURATE", "STALE_DATA", "UNSAFE", "OFF_TOPIC", "TONE", "OTHER",
        ])
    }
}
