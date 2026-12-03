import Foundation
import Testing
@testable import Sharpit

private actor StubInbox: CoachInboxServing {
    var answer: V1CoachInbox?
    init(_ answer: V1CoachInbox?) { self.answer = answer }
    func set(_ answer: V1CoachInbox?) { self.answer = answer }
    func inbox(token: String) async throws -> V1CoachInbox {
        guard let answer else { throw SharpitAPIError.server }
        return answer
    }
}

@MainActor
@Suite struct CoachInboxTests {
    private func defaults() -> UserDefaults {
        let name = "CoachInboxTests.\(UUID().uuidString)"
        return UserDefaults(suiteName: name)!
    }

    private let twoMessages = V1CoachInbox(
        conversationId: "c1",
        recent: ["2026-11-30T06:00:00.000Z", "2026-11-29T12:00:00.000Z"]
    )

    @Test func everythingIsNewUntilTheInboxIsRead() async {
        let store = CoachInboxStore(client: StubInbox(twoMessages), defaults: defaults())
        await store.refresh(token: { "t" })
        #expect(store.conversationId == "c1")
        #expect(store.unreadCount == 2)

        store.markSeen()
        #expect(store.unreadCount == 0)
    }

    /// Read on this iPhone, remembered: a new message later counts alone.
    @Test func onlyWhatCameAfterTheLastReadIsNew() async {
        let kept = defaults()
        let client = StubInbox(twoMessages)
        let first = CoachInboxStore(client: client, defaults: kept)
        await first.refresh(token: { "t" })
        first.markSeen()

        await client.set(V1CoachInbox(conversationId: "c1", recent: ["2026-12-01T06:00:00.000Z"] + twoMessages.recent))
        let later = CoachInboxStore(client: client, defaults: kept)
        await later.refresh(token: { "t" })
        #expect(later.unreadCount == 1)
    }

    @Test func aFailedReadKeepsTheBadge() async {
        let client = StubInbox(twoMessages)
        let store = CoachInboxStore(client: client, defaults: defaults())
        await store.refresh(token: { "t" })
        await client.set(nil)
        await store.refresh(token: { "t" })
        #expect(store.unreadCount == 2)
    }

    @Test func theInboxDecodesWithoutAConversation() throws {
        let inbox = try JSONDecoder().decode(V1CoachInbox.self, from: Data(#"{"apiVersion":1,"conversationId":null,"recent":[]}"#.utf8))
        #expect(inbox.conversationId == nil)
        #expect(inbox.recent.isEmpty)
    }

    private func inboxMessage(action: JSONValue) -> CoachMessage {
        CoachMessage(
            role: .assistant,
            text: "Dommage pour hier.",
            stored: .object(["metadata": .object(["inbox": .object(["kind": .string("missed"), "key": .string("k"), "at": .string("2026-11-30T06:00:00.000Z"), "action": action])])])
        )
    }

    /// A missed session's message opens the catch-up its push opens.
    @Test func aMissedSessionMessageOpensTheCatchUp() throws {
        let action = try #require(CoachInboxAction(message: inboxMessage(action: .object([
            "label": .string("Rattraper ma semaine"),
            "url": .string("/plan/catch-up"),
            "catchUp": .object(["label": .string("Course seuil"), "day": .string("2026-11-29")]),
        ]))))
        #expect(action.label == "Rattraper ma semaine")
        #expect(action.destination == .catchUp(label: "Course seuil", day: "2026-11-29"))
    }

    @Test func theWeeklyReviewMessageOpensTheReview() throws {
        let action = try #require(CoachInboxAction(message: inboxMessage(action: .object([
            "label": .string("Voir le bilan"),
            "url": .string("/plan/review"),
        ]))))
        #expect(action.destination == .weeklyReview)
    }

    @Test func anOrdinaryAnswerOffersNothing() {
        #expect(CoachInboxAction(message: CoachMessage(role: .assistant, text: "Un footing.")) == nil)
        #expect(CoachInboxAction(message: inboxMessage(action: .null)) == nil)
    }
}

/// 2026-12-03: two unread proposals sat behind an older conversation; the badge led nowhere.
@Test func arrivingOnCoachShowsWhatTheBadgeCounted() {
    func decide(unread: Int = 2, onScreen: Bool = false, empty: Bool = false, busy: Bool = false, arriving: Bool) -> CoachInboxOpening {
        CoachInboxOpening.decide(unread: unread, isInboxOnScreen: onScreen, isThreadEmpty: empty, isBusy: busy, isArriving: arriving)
    }
    // Arriving on the tab opens the inbox over another conversation.
    #expect(decide(arriving: true) == .open)
    // A message landing while the athlete reads another thread does not swap it under their eyes.
    #expect(decide(arriving: false) == .nothing)
    #expect(decide(empty: true, arriving: false) == .open)
    #expect(decide(onScreen: true, arriving: false) == .reload)
    // Never over an exchange under way, and nothing to do with nothing unread.
    #expect(decide(busy: true, arriving: true) == .nothing)
    #expect(decide(unread: 0, arriving: true) == .nothing)
}
