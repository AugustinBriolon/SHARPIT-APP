import Foundation
import Testing
@testable import Sharpit

/// The server's thread: the conversation the store creates, then reads back once the turn ends.
@MainActor
private final class ServerThread: CoachConversationServing {
    var saved: [CoachMessage] = []
    func set(_ messages: [CoachMessage]) { saved = messages }
    func conversations(token: String) async throws -> [CoachConversationSummary] { [] }
    func conversation(id: String, token: String) async throws -> CoachConversation {
        CoachConversation(id: id, messages: saved)
    }
    func create(messages: [CoachMessage], token: String) async throws -> String { "c1" }
    func delete(id: String, token: String) async throws {}
}

/// Running for `runningReads` reads, then done; records the stops it was asked for.
private actor TurnServer: CoachTurnServing {
    var runningReads: Int
    private(set) var reads = 0
    private(set) var stops: [String] = []
    init(runningReads: Int) { self.runningReads = runningReads }
    func isRunning(conversationId: String, token: String) async throws -> Bool {
        reads += 1
        return reads <= runningReads
    }
    func stop(conversationId: String, token: String) async throws { stops.append(conversationId) }
}

/// Yields a few words, then the connection drops.
private struct DroppingCoachClient: CoachChatServing {
    func reply(to request: CoachChatRequest, token: String) -> AsyncThrowingStream<JSONValue, Error> {
        AsyncThrowingStream { continuation in
            StubCoachClient.textChunks(["Pour demain, "]).forEach { continuation.yield($0) }
            continuation.finish(throwing: URLError(.networkConnectionLost))
        }
    }
}

/// Never answers until cancelled: a stream the athlete stops.
private struct SilentCoachClient: CoachChatServing {
    func reply(to request: CoachChatRequest, token: String) -> AsyncThrowingStream<JSONValue, Error> {
        AsyncThrowingStream { continuation in
            Task {
                try? await Task.sleep(for: .seconds(30))
                continuation.finish()
            }
        }
    }
}

@MainActor
@Suite struct CoachTurnRecoveryTests {
    private func store(client: any CoachChatServing, thread: ServerThread, turns: TurnServer) -> CoachStore {
        CoachStore(
            client: client,
            conversations: thread,
            turns: turns,
            recoveryPoll: .milliseconds(1),
            recoveryLimit: .seconds(5),
            tokenProvider: { "token" }
        )
    }

    /// The network drops mid-answer: the coach finishes server-side and the whole answer is read back.
    @Test func aCutAnswerIsReadBackOnceSaved() async {
        let thread = ServerThread()
        thread.set([
            CoachMessage(id: "u1", role: .user, text: "Que faire demain ?"),
            CoachMessage(id: "a1", role: .assistant, text: "Pour demain, un footing de 45 min.", parts: [
                .object(["type": .string("text"), "text": .string("Pour demain, un footing de 45 min.")]),
            ]),
        ])
        let turns = TurnServer(runningReads: 2)
        let coach = store(client: DroppingCoachClient(), thread: thread, turns: turns)
        coach.draft = "Que faire demain ?"

        await coach.send()

        #expect(coach.failure == nil)
        #expect(coach.messages.last?.text == "Pour demain, un footing de 45 min.")
        #expect(await turns.reads == 3, "waited while the turn ran, then read the thread")
        #expect(coach.isRecovering == false)
        #expect(coach.isReplying == false)
    }

    /// Nothing saved after the wait: the failure is said, as before.
    @Test func nothingSavedStillSaysTheFailure() async {
        let thread = ServerThread()
        thread.set([CoachMessage(id: "u1", role: .user, text: "Que faire demain ?")])
        let coach = store(client: DroppingCoachClient(), thread: thread, turns: TurnServer(runningReads: 0))
        coach.draft = "Que faire demain ?"

        await coach.send()

        #expect(coach.failure == "La réponse n'a pas abouti. Réessaie.")
    }

    /// The Stop button now tells the server, since the connection no longer ends the answer.
    @Test func stoppingTellsTheServer() async {
        let turns = TurnServer(runningReads: 0)
        let coach = store(client: SilentCoachClient(), thread: ServerThread(), turns: turns)
        coach.draft = "Que faire demain ?"
        let sending = Task { await coach.send() }
        while coach.conversationId == nil { await Task.yield() }

        coach.stopReply()
        await sending.value
        try? await Task.sleep(for: .milliseconds(50))

        #expect(await turns.stops == ["c1"])
        #expect(coach.failure == "Réponse arrêtée.")
    }
}
