import Foundation

/// A journey step only the phone sees, as `/api/v1/product-events` takes it (web ADR-186).
nonisolated enum ProductEvent: String, Sendable {
    /// Sent on every return to the foreground; the server keeps one a day.
    case appOpened = "app_opened"
    case paywallViewed = "paywall_viewed"
    /// The on-device note suggestion was shown, then taken (`docs/adr/0054`). The event is the
    /// count alone: the note and the kind read in it stay on the iPhone.
    case noteSuggestionShown = "note_suggestion_shown"
    case noteSuggestionAccepted = "note_suggestion_accepted"
}

nonisolated protocol ProductEventServing: Sendable {
    func send(_ event: ProductEvent, token: String) async
}

/// Fire and forget: a measurement never shows an error nor holds up the screen it measures.
actor ProductEventClient: ProductEventServing {
    private let session: URLSession
    private let baseURL: URL

    init(session: URLSession = .shared, baseURL: URL = APIConfiguration.baseURL) {
        self.session = session
        self.baseURL = baseURL
    }

    func send(_ event: ProductEvent, token: String) async {
        var request = URLRequest(url: baseURL.appending(path: "/api/v1/product-events"))
        request.httpMethod = "POST"
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try? JSONEncoder().encode(["name": event.rawValue])
        _ = try? await session.sharpitData(for: request)
    }

    /// The token is fetched here so callers stay one line; no token, no event.
    static func send(
        _ event: ProductEvent,
        client: any ProductEventServing = ProductEventClient(),
        tokenProvider: () async throws -> String
    ) async {
        guard let token = try? await tokenProvider() else { return }
        await client.send(event, token: token)
    }
}
