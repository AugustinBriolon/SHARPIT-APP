import Foundation

nonisolated protocol BodyWeightWriting: Sendable {
    /// Records a weight the athlete typed, as that calendar day's.
    func saveWeight(kilograms: Double, on day: Date, token: String) async throws
}

/// `/api/v1/body-weight` — health data, written once the health consent is given. A scale's
/// reading still wins where one exists: the server's readers prefer it.
actor BodyWeightClient: BodyWeightWriting {
    private let session: URLSession
    private let baseURL: URL

    init(session: URLSession = .shared, baseURL: URL = APIConfiguration.baseURL) {
        self.session = session
        self.baseURL = baseURL
    }

    private struct Body: Encodable {
        let date: String
        let weightKg: Double
    }

    func saveWeight(kilograms: Double, on day: Date, token: String) async throws {
        var request = URLRequest(url: baseURL.appending(path: "/api/v1/body-weight"))
        request.httpMethod = "POST"
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        // The athlete's own calendar day, as Apple Health's days are sent.
        let date = day.formatted(Date.ISO8601FormatStyle(timeZone: .current).year().month().day().dateSeparator(.dash))
        request.httpBody = try JSONEncoder().encode(Body(date: date, weightKg: kilograms))
        let (_, response) = try await session.sharpitData(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        if status == 401 { throw SharpitAPIError.unauthorized }
        guard (200...299).contains(status) else { throw SharpitAPIError.server }
    }
}
