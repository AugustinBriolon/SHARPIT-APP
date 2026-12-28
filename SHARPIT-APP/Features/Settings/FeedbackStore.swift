import SwiftUI

/// « Donner un avis »: the note shows as sent on the tap and goes out behind, retried; only a
/// note that fails for good is said, in the app's toast — the page may be closed by then.
@MainActor
@Observable
final class FeedbackStore {
    var message = ""
    private(set) var isSent = false

    private let client: any FeedbackServing
    private let tokenProvider: () async throws -> String
    private let context: String

    init(
        client: any FeedbackServing = FeedbackClient(),
        tokenProvider: @escaping () async throws -> String,
        context: String = "settings"
    ) {
        self.client = client
        self.tokenProvider = tokenProvider
        self.context = context
    }

    var canSend: Bool {
        !message.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !isSent
    }

    /// Returns once the note reached the server or failed for good.
    func send() async {
        guard canSend else { return }
        let note = V1FeedbackNote(
            message: message.trimmingCharacters(in: .whitespacesAndNewlines),
            context: context,
            appVersion: AppVersion.display
        )
        isSent = true
        do {
            try await SharpitRetry.run {
                try await client.sendFeedback(note, token: try await tokenProvider())
            }
            message = ""
        } catch {
            isSent = false
            SharpitWriteFailures.shared.report(Self.failureMessage(for: error))
        }
    }

    /// Writes another note after the first went out.
    func startOver() {
        isSent = false
        message = ""
    }

    static func failureMessage(for error: Error) -> String {
        if case SharpitAPIError.message(let text) = error { return text }
        if case SharpitAPIError.rateLimited = error { return "Beaucoup d’avis d’un coup : réessaie dans un moment." }
        return String(localized: "Ton avis n’est pas parti. Réessaie dans un instant.")
    }
}
