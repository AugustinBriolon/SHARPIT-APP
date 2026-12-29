import Foundation
import Testing
@testable import Sharpit

nonisolated private let answerJSON = """
{
  "prefs": { "version": 1, "classes": {
    "activities": { "primary": "garmin", "enabled": ["garmin", "apple-health"] },
    "wearable_health": { "primary": "garmin", "enabled": ["garmin", "apple-health"] },
    "body": { "primary": "apple-health", "enabled": ["apple-health"] },
    "nutrition": { "primary": null, "enabled": [] },
    "calendar": { "primary": null, "enabled": [] }
  } },
  "connected": ["garmin", "apple-health"],
  "classes": [
    { "id": "activities", "label": "Activités", "description": "Séances.", "providers": [
      { "id": "garmin", "name": "Garmin" }, { "id": "strava", "name": "Strava" }, { "id": "apple-health", "name": "Apple Santé" } ] },
    { "id": "wearable_health", "label": "Santé wearable", "description": "Sommeil.", "providers": [
      { "id": "garmin", "name": "Garmin" }, { "id": "apple-health", "name": "Apple Santé" } ] },
    { "id": "body", "label": "Corps", "description": "Poids.", "providers": [
      { "id": "withings", "name": "Withings" }, { "id": "apple-health", "name": "Apple Santé" } ] },
    { "id": "nutrition", "label": "Nutrition", "description": "Calories.", "providers": [
      { "id": "sharpit", "name": "Journal SharpIt" } ] }
  ]
}
"""

private actor StubSourcePrefs: SourcePrefsServing {
    private(set) var patches: [String] = []
    var refuses = false

    func refuse() { refuses = true }

    func sourcePrefs(token: String) async throws -> V1SourcePrefsResponse {
        try JSONDecoder().decode(V1SourcePrefsResponse.self, from: Data(answerJSON.utf8))
    }

    func setSourceOrder(_ order: [String], dataClass: String, token: String) async throws -> V1SourcePrefs {
        patches.append("\(dataClass) \(order.joined(separator: " > "))")
        if refuses { throw SharpitAPIError.badRequest }
        var prefs = try await sourcePrefs(token: token).prefs
        prefs.classes[dataClass] = V1ClassSources(primary: order.first, enabled: order)
        return prefs
    }
}

@MainActor
private func loaded(_ client: StubSourcePrefs = StubSourcePrefs(), failures: SharpitWriteFailures = SharpitWriteFailures()) async -> SourcePrefsStore {
    let store = SourcePrefsStore(client: client, tokenProvider: { "t" }, failures: failures)
    await store.load()
    return store
}

@MainActor
private func ranking(_ classId: String, in store: SourcePrefsStore) throws -> SourceRanking {
    store.ranking(in: try #require(store.classes.first { $0.id == classId }))
}

@MainActor
@Test func onlyClassesTwoLinkedSourcesFeedArePutInOrder() async {
    let store = await loaded()
    #expect(store.classes.map(\.id) == ["activities", "wearable_health", "body"])
    // Weight comes from Apple Santé alone: Withings is not linked.
    #expect(store.orderable.map(\.id) == ["activities", "wearable_health"])
}

@MainActor
@Test func anOrderShowsAtOnceAndIsSentWhole() async throws {
    let client = StubSourcePrefs()
    let store = await loaded(client)
    #expect(try ranking("activities", in: store) == SourceRanking(read: ["garmin", "apple-health"], unread: []))

    await store.setOrder(["apple-health", "garmin"], in: "activities")
    #expect(try ranking("activities", in: store).read == ["apple-health", "garmin"])

    // Dropped where it was: nothing to send.
    await store.setOrder(["apple-health", "garmin"], in: "activities")
    #expect(await client.patches == ["activities apple-health > garmin"])
}

@MainActor
@Test func aSourceLeftOutStaysInSightUnderTheCut() async throws {
    let store = await loaded()
    await store.setOrder(["garmin"], in: "activities")
    let left = try ranking("activities", in: store)
    #expect(left == SourceRanking(read: ["garmin"], unread: ["apple-health"]))
    #expect(left.rows == ["garmin", SourceRanking.cut, "apple-health"])
    #expect(SourceRanking(rows: left.rows) == left)
}

@MainActor
@Test func aRefusedOrderIsPutBackAndSaidOnce() async throws {
    let client = StubSourcePrefs()
    await client.refuse()
    let failures = SharpitWriteFailures()
    let store = await loaded(client, failures: failures)

    await store.setOrder(["apple-health", "garmin"], in: "activities")

    #expect(failures.latest?.message == "Source non enregistrée. Réessaie plus tard.")
    #expect(try ranking("activities", in: store).read == ["garmin", "apple-health"])
}

@Test func aPlaceIsSaidAsWhatItDoes() {
    #expect(SourceRankReadout.effect(of: "garmin", at: 0, in: "activities") == "Fait foi")
    #expect(SourceRankReadout.effect(of: "apple-health", at: 2, in: "wearable_health") == "Comble les trous")
    #expect(SourceRankReadout.effect(of: "google", at: 0, in: "calendar") == "Reçoit tes séances")
    #expect(SourceRankReadout.effect(of: "apple-calendar", at: 1, in: "calendar") == "Créneaux lus")
    #expect(SourceRankReadout.effect(of: "garmin", at: nil, in: "activities") == "Non lue")
}

/// The server keeps a watch's measures whatever Strava's place: the page must not promise more.
@Test func stravaFirstOnlyLeadsWhenItArrivesFirst() {
    #expect(SourceRankReadout.effect(of: "strava", at: 0, in: "activities") == "Fait foi si elle arrive d’abord")
}

@Test func theWayToTheOrderNamesWhoComesFirstOnce() {
    #expect(SourceRankReadout.summary(["Garmin", "Garmin", "Withings"]) == "Garmin, Withings d’abord")
    #expect(SourceRankReadout.summary([]) == nil)
}

@Test func unknownProvidersShowWithoutALogo() {
    #expect(ProviderLogo.Provider(integrationId: "apple-health") == .appleHealth)
    #expect(ProviderLogo.Provider(integrationId: "apple-calendar") == .appleCalendar)
    #expect(ProviderLogo.Provider(integrationId: "withings") == .withings)
    #expect(ProviderLogo.Provider(integrationId: "sharpit") == .sharpit)
    #expect(ProviderLogo.Provider(integrationId: "polar") == nil)
}
