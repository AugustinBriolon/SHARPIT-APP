import Foundation
import Testing
@testable import Sharpit

/// Keeps what it was sent.
private actor EventInbox: ProductEventServing {
    private(set) var sent: [(ProductEvent, String)] = []

    func send(_ event: ProductEvent, token: String) async {
        sent.append((event, token))
    }
}

struct ProductEventTests {
    @MainActor
    @Test func showingThePaywallReportsItWithTheAthletesToken() async {
        let inbox = EventInbox()
        let store = ProStore(events: inbox, tokenProvider: { "t" })

        await store.notePaywallViewed()

        let sent = await inbox.sent
        #expect(sent.map(\.0) == [.paywallViewed])
        #expect(sent.map(\.1) == ["t"])
    }

    @Test func withoutATokenNothingIsSent() async {
        let inbox = EventInbox()

        await ProductEventClient.send(.appOpened, client: inbox, tokenProvider: { throw SharpitAPIError.unauthorized })

        #expect(await inbox.sent.isEmpty)
    }

    @Test func eventNamesMatchWhatTheServerAccepts() {
        #expect(ProductEvent.appOpened.rawValue == "app_opened")
        #expect(ProductEvent.paywallViewed.rawValue == "paywall_viewed")
        #expect(ProductEvent.noteSuggestionShown.rawValue == "note_suggestion_shown")
        #expect(ProductEvent.noteSuggestionAccepted.rawValue == "note_suggestion_accepted")
    }

    @MainActor
    @Test func theNoteSuggestionIsCountedThroughTheMemoryStore() async {
        let inbox = EventInbox()
        let store = CoachMemoryStore(client: DemoCoachMemory(), tokenProvider: { "t" }, events: inbox)

        store.report(.noteSuggestionShown)
        store.report(.noteSuggestionAccepted)
        try? await Task.sleep(for: .milliseconds(100))

        #expect(Set(await inbox.sent.map(\.0)) == [.noteSuggestionShown, .noteSuggestionAccepted])
    }
}
