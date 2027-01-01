import Foundation

/// `GET /api/v1/body/overview` — every Corps metric in one read (`projectV1BodyOverview` in the
/// web's `src/lib/body/body-v1.ts`). A metric without data is absent from `metrics`.
nonisolated struct V1BodyOverview: Decodable, Sendable, Equatable {
    let apiVersion: Int
    let metrics: [V1BodyMetric]
    /// Web-owned (ADR-045): null without the data it needs, or below SharpIt Pro.
    let biologicalAge: V1BiologicalAge?
    /// True below SharpIt Pro: SHARPIT computes the biological age, so it is Pro.
    let biologicalAgeRequiresPro: Bool

    private enum CodingKeys: String, CodingKey {
        case apiVersion, metrics, biologicalAge, biologicalAgeAccess
    }

    init(
        apiVersion: Int = 1,
        metrics: [V1BodyMetric],
        biologicalAge: V1BiologicalAge? = nil,
        biologicalAgeRequiresPro: Bool = false
    ) {
        self.apiVersion = apiVersion
        self.metrics = metrics
        self.biologicalAge = biologicalAge
        self.biologicalAgeRequiresPro = biologicalAgeRequiresPro
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        apiVersion = try container.decode(Int.self, forKey: .apiVersion)
        // A key this build does not know (the web added a metric) is skipped, not fatal.
        metrics = try container.decode([Lossy<V1BodyMetric>].self, forKey: .metrics).compactMap(\.value)
        biologicalAge = try? container.decodeIfPresent(V1BiologicalAge.self, forKey: .biologicalAge)
        let access = try? container.decodeIfPresent(String.self, forKey: .biologicalAgeAccess)
        biologicalAgeRequiresPro = access == "pro_required"
    }
}

nonisolated struct V1BodyMetric: Decodable, Sendable, Equatable {
    let key: CorpsMetricKey
    let value: Double
    let unit: String
    let previous: Double?
    let deltaWindowDays: Int?
    let baseline: V1BodyBand?
    let measuredAt: Date
    /// Lowercase provider: `withings`, `garmin`, `renpho`, `apple_health`, `profile`, `manual`…
    let source: String

    private enum CodingKeys: String, CodingKey {
        case key, value, unit, previous, deltaWindowDays, baseline, measuredAt, source
    }

    init(
        key: CorpsMetricKey,
        value: Double,
        unit: String = "",
        previous: Double? = nil,
        deltaWindowDays: Int? = nil,
        baseline: V1BodyBand? = nil,
        measuredAt: Date,
        source: String
    ) {
        self.key = key
        self.value = value
        self.unit = unit
        self.previous = previous
        self.deltaWindowDays = deltaWindowDays
        self.baseline = baseline
        self.measuredAt = measuredAt
        self.source = source
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let raw = try container.decode(String.self, forKey: .key)
        guard let key = CorpsMetricKey(rawValue: raw) else {
            throw DecodingError.dataCorruptedError(forKey: .key, in: container, debugDescription: "Unknown metric \(raw)")
        }
        self.key = key
        value = try container.decode(Double.self, forKey: .value)
        unit = try container.decodeIfPresent(String.self, forKey: .unit) ?? ""
        previous = try container.decodeIfPresent(Double.self, forKey: .previous)
        deltaWindowDays = try container.decodeIfPresent(Int.self, forKey: .deltaWindowDays)
        baseline = try container.decodeIfPresent(V1BodyBand.self, forKey: .baseline)
        measuredAt = try Date.fromAPI(try container.decode(String.self, forKey: .measuredAt))
        source = try container.decodeIfPresent(String.self, forKey: .source) ?? ""
    }
}

nonisolated struct V1BodyBand: Decodable, Sendable, Equatable {
    let low: Double
    let high: Double
}

nonisolated struct V1BiologicalAge: Decodable, Sendable, Equatable {
    let years: Double
    let chronologicalYears: Double?
    let method: String?
    let confidence: Double?
    let computedAt: String?
    // v2 (SHARPIT ADR-166), absent from older payloads. Strings, not enums: an unknown band or key
    // must not cost the whole age.
    /// "low" | "medium" | "high".
    var confidenceBand: String? = nil
    var contributions: [Contribution]? = nil
    /// Blood catalog keys PhenoAge still lacks; all nine when no usable test.
    var missingBloodMarkers: [String]? = nil

    /// One input of the estimate: `years` signed against the exact civil age (for `restingHr`, the
    /// years it adds), `weight` its share of the blend.
    nonisolated struct Contribution: Decodable, Sendable, Equatable {
        let key: String
        let years: Double
        var weight: Double? = nil
        var asOf: String? = nil
        /// What was read and the mean at that age it is held against (SHARPIT ADR-261).
        var value: Double? = nil
        var reference: Double? = nil
        /// Past it, the reading is too old to estimate anything.
        var usableUntil: String? = nil
    }
}

/// `GET /api/v1/body/series?metric=&range=` — one metric, oldest first, days as `YYYY-MM-DD`.
nonisolated struct V1BodySeries: Decodable, Sendable, Equatable {
    nonisolated struct Point: Decodable, Sendable, Equatable {
        let date: String
        let value: Double
    }

    nonisolated struct BandPoint: Decodable, Sendable, Equatable {
        let date: String
        let low: Double
        let high: Double
    }

    let metric: String
    let range: String
    let points: [Point]
    let baseline: [BandPoint]?
}

/// The ranges the series route accepts, as the drawer names them.
extension CorpsRange {
    nonisolated var apiValue: String {
        switch self {
        case .thirtyDays: "30d"
        case .ninetyDays: "90d"
        case .year: "1y"
        case .all: "all"
        }
    }
}

/// Decodes an element or nothing, so one unknown entry does not fail a whole list.
nonisolated struct Lossy<Value: Decodable & Sendable>: Decodable, Sendable {
    let value: Value?

    init(from decoder: Decoder) throws {
        value = try? Value(from: decoder)
    }
}

nonisolated protocol BodyServing: Sendable {
    func bodyOverview(token: String) async throws -> V1BodyOverview
    func bodySeries(metric: CorpsMetricKey, range: CorpsRange, token: String) async throws -> V1BodySeries
}

/// A measure each day holds, by its name on the server (`sleepMin`, `stress`, `steps`; SHARPIT ADR-221).
nonisolated protocol DaySeriesServing: Sendable {
    func daySeries(_ metric: String, range: CorpsRange, token: String) async throws -> V1BodySeries
}

/// The heart through one day as the watch sent it to the server, a mean a slot from midnight; nil where it
/// read nothing (SHARPIT ADR-223); beside it the battery, the watch's own or SHARPIT's reading of the heart (ADR-244, 246);
/// absent from an older server.
nonisolated struct V1DayHeart: Decodable, Sendable, Equatable {
    let slotMinutes: Int
    let bpm: [Int?]
    var battery: [Int?]? = nil
    /// « garmin » as measured, « sharpit » as computed.
    var batterySource: String? = nil
}

nonisolated protocol DayHeartServing: Sendable {
    func dayHeart(_ trainingDayId: String, token: String) async throws -> V1DayHeart
}

/// `/api/v1/health/overview` — Santé's check-up (SHARPIT ADR-053).
nonisolated protocol HealthOverviewServing: Sendable {
    /// The answer as sent, so the page can keep it whole and paint it offline.
    func healthOverviewData(token: String) async throws -> Data
}

/// `/api/v1/body/*` and `/api/v1/health/overview` — Santé's native projections.
actor BodyClient: BodyServing, HealthOverviewServing, DaySeriesServing, DayHeartServing {
    private let session: URLSession
    private let baseURL: URL

    init(session: URLSession = .shared, baseURL: URL = APIConfiguration.baseURL) {
        self.session = session
        self.baseURL = baseURL
    }

    func bodyOverview(token: String) async throws -> V1BodyOverview {
        try await get(V1BodyOverview.self, path: "/api/v1/body/overview", query: [], token: token)
    }

    func bodySeries(metric: CorpsMetricKey, range: CorpsRange, token: String) async throws -> V1BodySeries {
        try await daySeries(metric.rawValue, range: range, token: token)
    }

    func daySeries(_ metric: String, range: CorpsRange, token: String) async throws -> V1BodySeries {
        try await get(
            V1BodySeries.self,
            path: "/api/v1/body/series",
            query: [
                URLQueryItem(name: "metric", value: metric),
                URLQueryItem(name: "range", value: range.apiValue),
            ],
            token: token
        )
    }

    func dayHeart(_ trainingDayId: String, token: String) async throws -> V1DayHeart {
        try await get(V1DayHeart.self, path: "/api/v1/body/heart", query: [URLQueryItem(name: "trainingDayId", value: trainingDayId)], token: token)
    }

    func healthOverviewData(token: String) async throws -> Data {
        try await data(path: "/api/v1/health/overview", query: [], token: token)
    }

    private func get<Payload: Decodable>(
        _: Payload.Type,
        path: String,
        query: [URLQueryItem],
        token: String
    ) async throws -> Payload {
        let data = try await data(path: path, query: query, token: token)
        do {
            return try JSONDecoder().decode(Payload.self, from: data)
        } catch {
            throw SharpitAPIError.server
        }
    }

    private func data(path: String, query: [URLQueryItem], token: String) async throws -> Data {
        var url = baseURL.appending(path: path)
        if !query.isEmpty { url = url.appending(queryItems: query) }
        var request = URLRequest(url: url)
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")

        let data: Data
        let response: URLResponse
        (data, response) = try await session.sharpitData(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else {
            if status == 401 { throw SharpitAPIError.unauthorized }
            throw SharpitAPIError.server
        }
        return data
    }
}
