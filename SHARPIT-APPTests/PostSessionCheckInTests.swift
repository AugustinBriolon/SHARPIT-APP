import Foundation
import Testing
import UserNotifications
@testable import Sharpit

private actor StubPostSession: PostSessionCheckInServing {
    var result: Result<V1PostSessionStatus, Error>
    private(set) var answers: [(V1PostSessionCheckIn, String)] = []

    init(_ result: Result<V1PostSessionStatus, Error>) { self.result = result }

    func postSessionStatus(activityId: String, token: String) async throws -> V1PostSessionStatus {
        try result.get()
    }

    func answerPostSession(
        _ checkIn: V1PostSessionCheckIn,
        answer: String,
        token: String
    ) async throws -> V1PostSessionStatus {
        answers.append((checkIn, answer))
        return try result.get()
    }
}

@Suite struct PostSessionCheckInTests {
    private let pain = V1PostSessionCheckIn(
        kind: .pain,
        activityId: "act-1",
        noteId: "n1",
        question: "Et « Genou droit » après ta course seuil ?"
    )

    /// Each category's buttons are the server's answer ids, sent without opening the app.
    @Test func theCategoriesCarryTheServersAnswers() throws {
        let categories = PostSessionCheckInNotification.categories()
        let byId = Dictionary(uniqueKeysWithValues: categories.map { ($0.identifier, $0) })
        let painActions = try #require(byId["SESSION_CHECK_IN_PAIN"]).actions
        let feelingActions = try #require(byId["SESSION_CHECK_IN_FEELING"]).actions
        #expect(painActions.map(\.identifier) == ["none", "light", "clear", "pain"].map { "post-session.\($0)" })
        #expect(feelingActions.map(\.identifier) == ["good", "okay", "hard", "very_hard"].map { "post-session.\($0)" })
        #expect((painActions + feelingActions).allSatisfy { !$0.options.contains(.foreground) })
    }

    @Test func aButtonNamesItsAnswerAndATapNone() {
        #expect(PostSessionCheckInNotification.answer(forAction: "post-session.clear") == "clear")
        #expect(PostSessionCheckInNotification.answer(forAction: UNNotificationDefaultActionIdentifier) == nil)
        #expect(PostSessionCheckInNotification.answer(forAction: "post-session.") == nil)
    }

    @Test func thePushCarriesItsQuestion() {
        let push: [AnyHashable: Any] = [
            "url": "/activity/act-1",
            "checkIn": ["kind": "pain", "activityId": "act-1", "noteId": "n1", "question": pain.question],
        ]
        #expect(PostSessionCheckInNotification.checkIn(from: push) == pain)
        #expect(PostSessionCheckInNotification.checkIn(from: ["url": "/activity/act-1"]) == nil)
    }

    /// An answer that calls for it offers the adapter with the reason, which the tap opens.
    @Test func anAnswerCallingForItOffersTheAdapter() async throws {
        let client = StubPostSession(.success(V1PostSessionStatus(checkIn: nil, adaptFocus: "Allège la suite.")))
        let content = try #require(
            await PostSessionCheckInNotification.followUp(answer: "clear", to: pain, client: client, token: { "t" })
        )
        #expect(content.title == "On allège la suite ?")
        #expect(PushNotificationManager.destination(for: content.userInfo) == .adapt(focus: "Allège la suite."))
        let sent = await client.answers
        #expect(sent.map(\.1) == ["clear"])
    }

    @Test func aQuietAnswerPostsNothing() async {
        let client = StubPostSession(.success(V1PostSessionStatus(checkIn: nil, adaptFocus: nil)))
        #expect(await PostSessionCheckInNotification.followUp(answer: "none", to: pain, client: client, token: { "t" }) == nil)
    }

    /// A press that could not be sent is never lost silently: the follow-up opens the session.
    @Test func aFailedAnswerOffersToGiveItInTheApp() async throws {
        let client = StubPostSession(.failure(SharpitAPIError.server))
        let content = try #require(
            await PostSessionCheckInNotification.followUp(answer: "pain", to: pain, client: client, token: { "t" })
        )
        #expect(PushNotificationManager.destination(for: content.userInfo) == .activity(id: "act-1"))
        let signedOut = try #require(
            await PostSessionCheckInNotification.followUp(answer: "pain", to: pain, client: client, token: { nil })
        )
        #expect(signedOut.title == "Ta réponse n’est pas passée")
    }

    @Test func anAdaptPushWithoutItsFocusOpensPlan() {
        #expect(PushNotificationManager.destination(for: ["url": "/plan/adapt"]) == .tab(.plan))
    }

    @MainActor
    @Test func theRouterHandsTheFocusToPlan() {
        let router = ShellRouter()
        router.open(.adapt(focus: "Allège la suite."))
        #expect(router.selectedTab == .plan)
        #expect(router.pendingAdaptFocus == "Allège la suite.")
    }

    @Test func theStatusDecodesTheServersAnswer() throws {
        let json = #"{"apiVersion":1,"checkIn":{"kind":"feeling","activityId":"a","question":"Comment tu as senti ta course ?"},"adaptFocus":null}"#
        let status = try JSONDecoder().decode(V1PostSessionStatus.self, from: Data(json.utf8))
        #expect(status.checkIn?.kind == .feeling)
        #expect(status.checkIn?.noteId == nil)
        #expect(status.adaptFocus == nil)
    }
}
