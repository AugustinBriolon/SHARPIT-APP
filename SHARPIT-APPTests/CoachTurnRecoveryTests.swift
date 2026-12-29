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

    /// A text question left without its answer goes again with one touch, as the same turn: the server replaces a
    /// message whose id it already has, so the conversation never holds it twice.
    @Test func aLostQuestionIsAskedAgainAsTheSameTurn() async {
        let client = RecoveringCoachClient(failure: CoachChatError.streamFailed("Le coach est occupé."))
        let coach = CoachStore(client: client, conversations: ServerThread(), tokenProvider: { "token" })
        coach.draft = "Que faire demain ?"
        await coach.send()
        #expect(coach.canAskAgain)

        client.failure = nil
        await coach.askAgain()

        #expect(coach.messages.map(\.role) == [.user, .assistant])
        #expect(coach.messages.last?.text == "Un footing.")
        #expect(coach.failure == nil && !coach.canAskAgain)
        #expect(client.requests.count == 2)
        #expect(client.requests[0] == client.requests[1])
    }

    @Test func anotherTryIsNotOfferedWhereItCannotHelp() async {
        for failure in [CoachChatError.refused(status: 413, message: nil), SharpitAPIError.unauthorized, SharpitAPIError.proRequired] as [any Error] {
            let coach = CoachStore(client: RecoveringCoachClient(failure: failure), tokenProvider: { "token" })
            coach.draft = "Alors ?"
            await coach.send()
            #expect(!coach.canAskAgain)
            await coach.askAgain()
            #expect(coach.messages.map(\.role) == [.user])
        }
    }
}

/// Fails until told otherwise, and keeps what it was asked.
@MainActor
private final class RecoveringCoachClient: CoachChatServing {
    var failure: (any Error)?
    private(set) var requests: [CoachChatRequest] = []
    init(failure: any Error) { self.failure = failure }
    func reply(to request: CoachChatRequest, token _: String) -> AsyncThrowingStream<JSONValue, Error> {
        requests.append(request)
        let failure = failure
        return AsyncThrowingStream { continuation in
            if failure == nil { StubCoachClient.textChunks(["Un footing."]).forEach { continuation.yield($0) } }
            continuation.finish(throwing: failure)
        }
    }
}
