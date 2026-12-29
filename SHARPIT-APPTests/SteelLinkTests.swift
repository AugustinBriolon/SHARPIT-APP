import AuthenticationServices
import Foundation
import Testing
@testable import Sharpit

private struct StubServer: SyncServing, ProviderOAuthHandoffServing, SourceDisconnecting {
    var handoffError: SharpitAPIError?

    func providerHandoffURL(_ source: DisconnectableSource, token _: String) async throws -> URL {
        if let handoffError { throw handoffError }
        return URL(string: "https://sharpit.app/connect/\(source.rawValue)/start")!
    }

    func syncStatus(token _: String) async throws -> V1SyncStatus {
        V1SyncStatus(lastSyncAt: nil, providers: [V1SyncProvider(key: "strava", label: "Strava", lastSyncAt: nil)])
    }

    func sync(token: String) async throws -> V1SyncStatus { try await syncStatus(token: token) }
    func disconnect(_: DisconnectableSource, token _: String) async throws {}
}

private struct StubHealth: HealthReading, HealthUploadServing, AppleHealthLinking {
    var isRefused = false
    var isAvailable: Bool { true }
    func requestAuthorization() async throws { if isRefused { throw SharpitAPIError.server } }
    func dailySummaries(since _: Date) async -> [HealthDailySummary] { [] }
    func workouts(endingIn _: DateInterval) async throws -> [HealthWorkout] { [] }
    func uploadHealth(_ days: [HealthDailySummary], token _: String) async throws -> Int { days.count }
    func uploadWorkouts(_: [HealthWorkout], token _: String) async throws -> HealthWorkoutUploadResult { .init(acceptsWorkouts: true, imported: 0) }
    func linkAppleHealth(_: Bool, token _: String) async throws {}
}

@MainActor
@Suite("Linking a source")
struct SteelLinkTests {
    private func links(_ server: StubServer = StubServer(), health: StubHealth = StubHealth()) -> SteelLinks {
        let defaults = UserDefaults(suiteName: "SteelLinkTests-\(UUID().uuidString)")!
        return SteelLinks(
            appleHealth: AppleHealthSource(reader: health, client: health, defaults: defaults), appleCalendar: AppleCalendarSource(defaults: defaults),
            isGuest: true, sync: server, handoff: server, disconnection: server, tokenProvider: { "jwt" }
        )
    }

    private func callback(_ status: String) -> URL { URL(string: "https://sharpit.app/connect/strava/callback?strava=\(status)")! }

    @Test("The steps follow what is really waited on")
    func stepsAreReal() async {
        let links = links()
        var atProvider: SteelLinkStage?, pulls = 0
        links.linked = { pulls += 1; #expect(links.stage == .checking) }
        await links.link(.strava) { _, _ in
            atProvider = links.stage
            return callback("connected")
        }
        #expect(atProvider == .authorizing)
        #expect(links.stage == .linked)
        #expect(links.isLinked(.strava))
        #expect(pulls == 1)
        #expect(links.busy == nil)
    }

    @Test("Closing the provider's page is a choice, not a failure")
    func cancelling() async {
        let links = links()
        await links.link(.strava) { _, _ in throw ASWebAuthenticationSessionError(.canceledLogin) }
        #expect(links.stage == .ready)
        #expect(links.error == nil)
    }

    @Test("A refusal is said in the sheet, once, and can be tried again")
    func refusal() async {
        let links = links()
        await links.link(.strava) { _, _ in callback("linked_elsewhere") }
        #expect(links.stage == .failed("Strava est déjà relié à un autre compte SharpIt"))
        #expect(links.error == nil)
        await links.link(.strava) { _, _ in callback("connected") }
        #expect(links.stage == .linked)
    }

    @Test("Without a network the provider is not blamed, nor opened")
    func offline() async {
        let links = links(StubServer(handoffError: .transport))
        await links.link(.strava) { _, _ in
            Issue.record("The provider was opened")
            return callback("connected")
        }
        #expect(links.stage == .failed(SharpitErrorGuidance.offline))
    }

    @Test("A sheet closed at the provider's still links, without coming back on its own")
    func leaving() async {
        let links = links()
        await links.link(.strava) { _, _ in
            links.leave()
            return callback("connected")
        }
        #expect(links.stage == .ready)
        #expect(links.isLinked(.strava))
    }

    @Test("A sheet closed before the provider's page never opens it")
    func leavingEarly() async {
        let server = StubServer()
        let defaults = UserDefaults(suiteName: "SteelLinkTests-\(UUID().uuidString)")!
        var links: SteelLinks?
        let made = SteelLinks(
            appleHealth: AppleHealthSource(reader: StubHealth(), client: StubHealth(), defaults: defaults), appleCalendar: AppleCalendarSource(defaults: defaults),
            isGuest: true, sync: server, handoff: server, disconnection: server,
            tokenProvider: { await links?.leave(); return "jwt" }
        )
        links = made
        await made.link(.strava) { _, _ in
            Issue.record("The provider was opened")
            return callback("connected")
        }
        #expect(made.stage == .ready)
        #expect(made.busy == nil)
    }

    @Test("Apple Santé is linked, or says why it is not")
    func appleHealth() async {
        let given = links()
        given.appleHealth.bind(userId: "a")
        await given.link(.appleHealth) { _, _ in throw CancellationError() }
        #expect(given.stage == .linked)

        let refused = links(health: StubHealth(isRefused: true))
        await refused.link(.appleHealth) { _, _ in throw CancellationError() }
        #expect(refused.stage == .failed("Accès à Apple Santé refusé."))
    }

    @Test("A tile says only what the athlete has to know")
    func tiles() async {
        let links = links()
        await links.load()
        #expect(links.tile(of: .strava) == .linked)
        #expect(links.tile(of: .garmin) == .off)
        #expect(SteelLinkState.off.word == nil)

        let store = SteelMeStore(services: SteelMeDemo.services(), tokenProvider: { "demo" }, modelContext: nil)
        await store.links.load()
        #expect(store.links.tile(of: .withings) == .stopped)
    }

    // MARK: - Words

    @Test("« Lecture seule » is only promised where nothing is written")
    func readOnly() {
        let readOnly = ManagedSource.allCases.filter { source in SteelLinkWords.promises(source).contains { $0.text.contains("Lecture seule") } }
        #expect(Set(readOnly) == [.strava, .withings])
    }

    @Test("Garmin's missing past is said, unless another source brings it")
    func garminPast() {
        #expect(SteelLinkWords.note(.garmin, .linked, hasHistory: false)?.contains("Strava ou Apple Santé") == true)
        #expect(SteelLinkWords.note(.garmin, .linked, hasHistory: true)?.contains("Strava") == false)
    }

    @Test("Before iOS's own window, the button only says to go on")
    func neutralButton() {
        #expect(SteelLinkWords.action(.appleHealth) == "Continuer")
        #expect(SteelLinkWords.action(.appleCalendar) == "Continuer")
        #expect(SteelLinkWords.action(.google) == "Continuer avec Google")
    }

    @Test("The marks keep opposite sides of the turn, the front one larger")
    func orbit() {
        for angle in stride(from: 0, to: 2 * Double.pi, by: 0.3) {
            let one = SteelLinkOrbit.place(at: angle), other = SteelLinkOrbit.place(at: angle + .pi)
            #expect(abs(one.x + other.x) < 0.001)
            #expect((one.y > other.y) == (one.scale > other.scale))
        }
    }
}
