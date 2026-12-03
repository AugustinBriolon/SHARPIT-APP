import Foundation
import Observation

/// The assistants reading the athlete's data through the MCP connector, each revocable — the
/// web's Compte → Confidentialité et données (SHARPIT ADR-167).
///
/// A revocation waits for the server: SharpIt never says access is cut when Clerk refused it.
@MainActor
@Observable
final class ConnectedAssistantsStore {
    enum Phase: Equatable {
        case loading
        case loaded
        case failed
    }

    private(set) var phase: Phase = .loading
    private(set) var assistants: [V1ConnectedAssistant] = []
    private(set) var revokingId: String?
    private(set) var revokeError: String?

    private let client: any ConnectedAssistantServing
    private let tokenProvider: () async throws -> String

    init(client: any ConnectedAssistantServing, tokenProvider: @escaping () async throws -> String) {
        self.client = client
        self.tokenProvider = tokenProvider
    }

    func load() async {
        do {
            assistants = try await client.assistants(token: try await tokenProvider())
            phase = .loaded
        } catch is CancellationError {
            return
        } catch {
            // A list already on screen stays; the page's own error states handle the session.
            if phase != .loaded { phase = .failed }
        }
    }

    func revoke(_ assistant: V1ConnectedAssistant) async {
        guard revokingId == nil else { return }
        revokingId = assistant.id
        revokeError = nil
        defer { revokingId = nil }
        do {
            try await SharpitRetry.run {
                try await client.revoke(id: assistant.id, token: try await tokenProvider())
            }
            remove(assistant)
        } catch ConnectedAssistantRevokeError.notFound {
            // Not the athlete's any more: nothing left to cut.
            remove(assistant)
        } catch ConnectedAssistantRevokeError.revokeFailed {
            revokeError = String(localized: "SharpIt n'a pas pu couper l'accès. Retire aussi le connecteur dans ton assistant.")
        } catch {
            revokeError = String(localized: "Retrait impossible. Réessaie.")
        }
    }

    private func remove(_ assistant: V1ConnectedAssistant) {
        SharpitMotion.run(SharpitMotion.reveal) { assistants.removeAll { $0.id == assistant.id } }
    }
}

/// How an assistant's row reads.
nonisolated enum ConnectedAssistantReadout {
    /// « Utilisé pour la dernière fois le 2 déc. »
    @MainActor static func lastUsed(_ assistant: V1ConnectedAssistant, locale: Locale = SharpitLocale.current) -> String {
        let day = assistant.lastUsedAt.formatted(.dateTime.day().month(.abbreviated).locale(locale))
        return String(localized: "Utilisé pour la dernière fois le \(day)")
    }

    /// The assistant's own mark, told from the host it connects from; nil for one the app does
    /// not know, which keeps the neutral tile.
    @MainActor static func logo(_ assistant: V1ConnectedAssistant) -> ProviderLogo.Provider? {
        let host = (assistant.clientHost ?? "").lowercased()
        func isOn(_ domain: String) -> Bool { host == domain || host.hasSuffix("." + domain) }
        if isOn("claude.ai") || isOn("anthropic.com") { return .claude }
        if isOn("chatgpt.com") || isOn("openai.com") { return .chatGPT }
        return nil
    }

    /// The assistants SharpIt can be added to, in the order shown.
    @MainActor static let known: [ProviderLogo.Provider] = [.claude, .chatGPT]

    @MainActor static func name(of provider: ProviderLogo.Provider) -> String {
        provider == .chatGPT ? "ChatGPT" : "Claude"
    }

    /// The known assistants none of the connected ones is: each is offered, with the address.
    @MainActor static func invitations(connected: [V1ConnectedAssistant]) -> [ProviderLogo.Provider] {
        let present = Set(connected.compactMap(logo))
        return known.filter { !present.contains($0) }
    }

    /// Where an assistant is pointed to read the athlete's data.
    static var connectorAddress: String { APIConfiguration.baseURL.appending(path: "mcp").absoluteString }

    static func confirmationTitle(_ assistant: V1ConnectedAssistant) -> String {
        String(localized: "Retirer l'accès à \(assistant.name) ?")
    }
}
