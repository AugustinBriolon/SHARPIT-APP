import Foundation

/// `/api/v1/muscle-freshness` — how recovered each muscle is on a day (SHARPIT ADR-151). The web
/// computes every figure; the app only draws and words them.
nonisolated struct V1MuscleFreshness: Decodable, Equatable, Sendable {
    let trainingDayId: String
    let muscles: [V1MuscleFreshnessEntry]
}

nonisolated struct V1MuscleFreshnessEntry: Decodable, Equatable, Sendable, Identifiable {
    enum State: String, Decodable, Sendable {
        case recovered, fatigued, exhausted, calibrating
    }

    /// The catalog's muscle word (« quads », « upper back »), the body map's `Muscle` raw value.
    let muscle: String
    let freshnessPct: Int
    let state: State
    let lastLoadedAt: String?

    var id: String { muscle }
}

nonisolated protocol MuscleFreshnessServing: Sendable {
    /// The day's reading as sent, so the page can keep it and paint it offline.
    func muscleFreshnessData(trainingDayId: String, token: String) async throws -> Data
}

actor MuscleFreshnessClient: MuscleFreshnessServing {
    private let session: URLSession
    private let baseURL: URL

    init(session: URLSession = .shared, baseURL: URL = APIConfiguration.baseURL) {
        self.session = session
        self.baseURL = baseURL
    }

    func muscleFreshnessData(trainingDayId: String, token: String) async throws -> Data {
        var request = URLRequest(
            url: baseURL.appending(path: "/api/v1/muscle-freshness")
                .appending(queryItems: [URLQueryItem(name: "trainingDayId", value: trainingDayId)])
        )
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        let (data, response) = try await session.sharpitData(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        if status == 401 { throw SharpitAPIError.unauthorized }
        guard (200...299).contains(status) else { throw SharpitAPIError.server }
        return data
    }
}
