import Foundation

/// `/api/v1/muscle-freshness` — how recovered each muscle is on a day (SHARPIT ADR-151). The web
/// computes every figure; the app only draws and words them.
nonisolated struct V1MuscleFreshness: Decodable, Equatable, Sendable {
    let trainingDayId: String
    let muscles: [V1MuscleFreshnessEntry]
    /// The days around it (SHARPIT ADR-265); nil from a server that does not say them.
    var timeline: V1MuscleTimeline?
}

/// Each muscle's freshness from two days before to two days after, the planned sessions counted. Every moment is the
/// athlete's wall clock written as UTC, as the sessions are.
nonisolated struct V1MuscleTimeline: Decodable, Equatable, Sendable {
    struct Session: Decodable, Equatable, Sendable, Identifiable {
        let id: String
        let type: V1ActivityType
        var title: String?
        let at: String
        let isPlanned: Bool
        /// Hard sets on each muscle it loads.
        let doses: [String: Double]
    }

    let now: String
    let times: [String]
    let freshness: [String: [Int]]
    let sessions: [Session]
    let halfLifeHours: [String: Double]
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
    /// When the athlete set this muscle themselves (SHARPIT ADR-158); held 48 h, then computed again.
    var overriddenAt: String? = nil

    var id: String { muscle }
}

nonisolated protocol MuscleFreshnessServing: Sendable {
    /// The day's reading as sent, so the page can keep it and paint it offline.
    func muscleFreshnessData(trainingDayId: String, token: String) async throws -> Data
    /// Sets how fresh a muscle is for the next 48 h; nil gives it back to the computation.
    func setFreshness(muscle: String, freshnessPct: Int?, token: String) async throws
}

extension MuscleFreshnessServing {
    /// Readers that cannot write (previews, the demo) refuse rather than pretend.
    func setFreshness(muscle: String, freshnessPct: Int?, token: String) async throws {
        throw SharpitAPIError.server
    }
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

    func setFreshness(muscle: String, freshnessPct: Int?, token: String) async throws {
        var request = URLRequest(url: baseURL.appending(path: "/api/v1/muscle-freshness"))
        request.httpMethod = "PUT"
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: [
            "muscle": muscle,
            "freshnessPct": freshnessPct.map { $0 as Any } ?? NSNull(),
        ])
        try await SharpitRetry.run {
            let (_, response) = try await session.sharpitData(for: request)
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            if status == 401 { throw SharpitAPIError.unauthorized }
            guard (200...299).contains(status) else { throw SharpitAPIError.server }
        }
    }
}
