import Foundation

/// A coach answer being written (SHARPIT ADR-156). It outlives the connection: when the stream
/// is cut — the network, the app sent to the background — the app asks whether the answer is
/// still being written, then reads the conversation where it was saved. The Stop button says so
/// to the server, since closing the connection no longer stops the answer.
nonisolated protocol CoachTurnServing: Sendable {
    func isRunning(conversationId: String, token: String) async throws -> Bool
    func stop(conversationId: String, token: String) async throws
}

actor CoachTurnClient: CoachTurnServing {
    private let session: URLSession
    private let baseURL: URL

    init(session: URLSession = .shared, baseURL: URL = APIConfiguration.baseURL) {
        self.session = session
        self.baseURL = baseURL
    }

    private func request(_ conversationId: String, method: String, token: String) -> URLRequest {
        var request = URLRequest(
            url: baseURL.appending(path: "/api/v1/coach/turn")
                .appending(queryItems: [URLQueryItem(name: "conversationId", value: conversationId)])
        )
        request.httpMethod = method
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        return request
    }

    func isRunning(conversationId: String, token: String) async throws -> Bool {
        struct Status: Decodable { let running: Bool }
        let (data, response) = try await session.sharpitData(for: request(conversationId, method: "GET", token: token), isFresh: true)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        if status == 401 { throw SharpitAPIError.unauthorized }
        guard (200...299).contains(status) else { throw SharpitAPIError.server }
        return try JSONDecoder().decode(Status.self, from: data).running
    }

    func stop(conversationId: String, token: String) async throws {
        let request = request(conversationId, method: "DELETE", token: token)
        try await SharpitRetry.run {
            let (_, response) = try await session.sharpitData(for: request)
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            if status == 401 { throw SharpitAPIError.unauthorized }
            guard (200...299).contains(status) else { throw SharpitAPIError.server }
        }
    }
}
