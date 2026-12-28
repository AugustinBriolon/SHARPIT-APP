import ClerkKit
import Observation
import SwiftData
import StoreKit
import SwiftUI

/// The athlete's consents, read and changed one at a time — the web's privacy settings panel.
@MainActor
@Observable
final class PrivacySettingsStore {
    enum Phase: Equatable {
        case loading
        case loaded
        case failed(String)
        case unauthorized
    }

    private(set) var phase: Phase = .loading
    private(set) var consents: V1PrivacyConsents?
    private(set) var isSaving = false
    private(set) var saveError: String?

    private let client: any PrivacyConsentServing
    private let tokenProvider: () async throws -> String

    init(client: any PrivacyConsentServing, tokenProvider: @escaping () async throws -> String) {
        self.client = client
        self.tokenProvider = tokenProvider
    }

    func load() async {
        do {
            let token = try await tokenProvider()
            consents = try await client.consents(token: token)
            phase = .loaded
        } catch SharpitAPIError.unauthorized {
            phase = .unauthorized
        } catch {
            if consents == nil { phase = .failed(String(localized: "Lecture de tes consentements impossible.")) }
        }
    }

    /// Writes one change and adopts what the server saved. Returns the saved consents, so the
    /// caller can hand a withdrawn health consent to the gate.
    @discardableResult
    func update(_ update: PrivacyConsentUpdate) async -> V1PrivacyConsents? {
        guard !isSaving else { return nil }
        isSaving = true
        saveError = nil
        defer { isSaving = false }
        do {
            // Consents stay confirmed by the server before they show: the gate reads them.
            let saved = try await SharpitRetry.run {
                try await client.updateConsents(update, token: try await tokenProvider())
            }
            SharpitMotion.run(SharpitMotion.selection) { consents = saved }
            return saved
        } catch SharpitAPIError.unauthorized {
            saveError = String(localized: "Session expirée. Reconnecte-toi.")
        } catch {
            saveError = String(localized: "Enregistrement impossible. Réessaie.")
        }
        return nil
    }
}
