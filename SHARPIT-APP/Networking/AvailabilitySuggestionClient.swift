import Foundation

/// `POST /api/v1/availability-suggestion` (SHARPIT ADR-152): the structured week read out of what
/// the coach knows, merged over what is stored, returned unsaved for the athlete to check.
nonisolated protocol AvailabilitySuggesting: Sendable {
    func suggestedAvailability(token: String) async throws -> V1TrainingAvailability
}

nonisolated struct AvailabilitySuggestionClient: AvailabilitySuggesting {
    private struct Answer: Decodable { let availability: V1TrainingAvailability }

    var session: URLSession = .shared
    var baseURL: URL = APIConfiguration.baseURL

    func suggestedAvailability(token: String) async throws -> V1TrainingAvailability {
        var request = URLRequest(url: baseURL.appending(path: "/api/v1/availability-suggestion"))
        request.httpMethod = "POST"
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.timeoutInterval = 60
        let (data, response) = try await session.sharpitData(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        switch status {
        case 200..<300:
            return try JSONDecoder().decode(Answer.self, from: data).availability
        case 401: throw SharpitAPIError.unauthorized
        case 403 where SharpitAPIError.isProRequired(data): throw SharpitAPIError.proRequired
        case 429: throw SharpitAPIError.rateLimited
        default: throw SharpitAPIError.server
        }
    }
}
