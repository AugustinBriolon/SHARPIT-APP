import Foundation
import Testing
@testable import Sharpit

private let listJSON = Data(#"""
{"apiVersion":1,"assistants":[
  {"id":"ca1","name":"Claude","clientHost":"claude.ai","firstUsedAt":"2026-11-30T08:00:00.000Z","lastUsedAt":"2026-12-02T09:15:00.000Z"},
  {"id":"ca2","name":"mcp.example","clientHost":null,"firstUsedAt":"2026-12-01T10:00:00Z","lastUsedAt":"2026-12-01T10:00:00Z"}
]}
"""#.utf8)

@Test func connectedAssistantsDecodeWithAndWithoutMilliseconds() throws {
    let assistants = try ConnectedAssistantClient.decode(listJSON)
    #expect(assistants.map(\.id) == ["ca1", "ca2"])
    #expect(assistants[0].clientHost == "claude.ai")
    #expect(assistants[1].clientHost == nil)
    #expect(assistants[0].lastUsedAt == APIDate.instant("2026-12-02T09:15:00Z"))
}

@MainActor
@Test func anAssistantReadsWhenItWasLastUsed() throws {
    let assistant = try #require(try ConnectedAssistantClient.decode(listJSON).first)
    #expect(ConnectedAssistantReadout.lastUsed(assistant, locale: Locale(identifier: "fr_FR")) == "Utilisé pour la dernière fois le 2 déc.")
    #expect(ConnectedAssistantReadout.confirmationTitle(assistant) == "Retirer l'accès à Claude ?")
}

@Test func aRevocationMapsTheServersAnswers() throws {
    try ConnectedAssistantClient.checkRevoke(204, Data())
    #expect(throws: ConnectedAssistantRevokeError.notFound) {
        try ConnectedAssistantClient.checkRevoke(404, Data(#"{"error":"not_found"}"#.utf8))
    }
    #expect(throws: ConnectedAssistantRevokeError.revokeFailed) {
        try ConnectedAssistantClient.checkRevoke(502, Data(#"{"error":"revoke_failed"}"#.utf8))
    }
    #expect(throws: SharpitAPIError.server) {
        try ConnectedAssistantClient.checkRevoke(502, Data("<html>".utf8))
    }
}

private actor StubAssistants: ConnectedAssistantServing {
    let list: [V1ConnectedAssistant]
    let revokeError: (any Error)?
    private(set) var revoked: [String] = []

    init(list: [V1ConnectedAssistant], revokeError: (any Error)? = nil) {
        self.list = list
        self.revokeError = revokeError
    }

    func assistants(token: String) async throws -> [V1ConnectedAssistant] { list }

    func revoke(id: String, token: String) async throws {
        revoked.append(id)
        if let revokeError { throw revokeError }
    }
}

@MainActor
private func loadedStore(revokeError: (any Error)? = nil) async throws -> (ConnectedAssistantsStore, StubAssistants) {
    let client = StubAssistants(list: try ConnectedAssistantClient.decode(listJSON), revokeError: revokeError)
    let store = ConnectedAssistantsStore(client: client, tokenProvider: { "tok" })
    await store.load()
    #expect(store.phase == .loaded)
    return (store, client)
}

@MainActor
@Test func aRevokedAssistantLeavesTheList() async throws {
    let (store, client) = try await loadedStore()
    await store.revoke(store.assistants[0])
    #expect(store.assistants.map(\.id) == ["ca2"])
    #expect(store.revokeError == nil)
    #expect(await client.revoked == ["ca1"])
}

@MainActor
@Test func aRevocationClerkRefusedKeepsTheRowAndSaysToRemoveTheConnector() async throws {
    let (store, client) = try await loadedStore(revokeError: ConnectedAssistantRevokeError.revokeFailed)
    await store.revoke(store.assistants[0])
    #expect(store.assistants.map(\.id) == ["ca1", "ca2"])
    #expect(store.revokeError == "SharpIt n'a pas pu couper l'accès. Retire aussi le connecteur dans ton assistant.")
    #expect(await client.revoked == ["ca1"])
    #expect(store.revokingId == nil)
}

@MainActor
@Test func anAssistantNoLongerTheAthletesLeavesTheList() async throws {
    let (store, _) = try await loadedStore(revokeError: ConnectedAssistantRevokeError.notFound)
    await store.revoke(store.assistants[0])
    #expect(store.assistants.map(\.id) == ["ca2"])
    #expect(store.revokeError == nil)
}

/// 2026-12-03: an assistant wears its own mark, told from its host only.
@MainActor @Test func anAssistantIsKnownByItsHost() {
    func assistant(_ host: String?) -> V1ConnectedAssistant {
        V1ConnectedAssistant(id: "a", name: "X", clientHost: host, firstUsedAt: .now, lastUsedAt: .now)
    }
    #expect(ConnectedAssistantReadout.logo(assistant("claude.ai")) == .claude)
    #expect(ConnectedAssistantReadout.logo(assistant("chatgpt.com")) == .chatGPT)
    #expect(ConnectedAssistantReadout.logo(assistant("auth.openai.com")) == .chatGPT)
    // A look-alike host or an unknown client keeps the neutral tile.
    #expect(ConnectedAssistantReadout.logo(assistant("notclaude.ai")) == nil)
    #expect(ConnectedAssistantReadout.logo(assistant(nil)) == nil)
}

/// 2026-12-03: Connexions offers the assistants none of the connected ones is, with the address.
@MainActor @Test func theAssistantsNotConnectedYetAreOffered() {
    func assistant(_ host: String) -> V1ConnectedAssistant {
        V1ConnectedAssistant(id: host, name: host, clientHost: host, firstUsedAt: .now, lastUsedAt: .now)
    }
    #expect(ConnectedAssistantReadout.invitations(connected: []) == [.claude, .chatGPT])
    #expect(ConnectedAssistantReadout.invitations(connected: [assistant("claude.ai")]) == [.chatGPT])
    #expect(ConnectedAssistantReadout.invitations(connected: [assistant("claude.ai"), assistant("chatgpt.com")]).isEmpty)
    // An unknown assistant does not take the place of a known one.
    #expect(ConnectedAssistantReadout.invitations(connected: [assistant("example.org")]) == [.claude, .chatGPT])
    #expect(ConnectedAssistantReadout.connectorAddress.hasSuffix("/mcp"))
}

