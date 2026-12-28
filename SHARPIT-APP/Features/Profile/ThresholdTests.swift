import Foundation
import Observation
import SwiftData
import SwiftUI

// MARK: - Wire

/// `/api/v1/threshold-tests` (SHARPIT ADR-157): the sports owed a guided test, the tests in the
/// plan, and the results of the tests done, waiting to be applied. The server holds the protocols
/// and reads the results; the app offers them.
nonisolated struct V1ThresholdTestStatus: Codable, Equatable, Sendable {
    struct Due: Codable, Equatable, Sendable, Identifiable {
        let sport: String
        let testId: String
        let title: String
        let summary: String
        var id: String { testId }
    }

    struct Scheduled: Codable, Equatable, Sendable, Identifiable {
        let sessionId: String
        let testId: String
        let date: String
        var id: String { sessionId }
    }

    struct Values: Codable, Equatable, Sendable {
        var ftpW: Double?
        var runThresholdPaceSecPerKm: Double?
        var lthr: Double?
        var swimCssSecPer100m: Double?
    }

    struct Result: Codable, Equatable, Sendable, Identifiable {
        let sessionId: String
        let testId: String
        let date: String
        let measured: Values?
        let current: Values
        let needsSwimTimes: Bool
        var id: String { sessionId }
    }

    /// The one test worth doing now, on its day, in the place of a session (SHARPIT ADR-237).
    struct Proposal: Codable, Equatable, Sendable {
        struct Replaced: Codable, Equatable, Sendable {
            let sessionId: String
            let title: String?
        }

        let sport: String
        let testId: String
        /// `missing`, `estimated` or `stale`.
        let reason: String
        let date: String
        let replaces: Replaced
    }

    let due: [Due]
    let scheduled: [Scheduled]
    let results: [Result]
    /// Nil too from a server or a kept answer that does not know it.
    var proposal: Proposal?
}

nonisolated protocol ThresholdTestServing: Sendable {
    func status(token: String) async throws -> V1ThresholdTestStatus
    func schedule(testId: String, date: String, replacing sessionId: String?, token: String) async throws
    func apply(sessionId: String, seconds400: Int?, seconds200: Int?, token: String) async throws
}

actor ThresholdTestClient: ThresholdTestServing {
    private let session: URLSession
    private let baseURL: URL

    init(session: URLSession = .shared, baseURL: URL = APIConfiguration.baseURL) {
        self.session = session
        self.baseURL = baseURL
    }

    private func send(_ path: String, method: String = "GET", body: [String: Any]? = nil, token: String) async throws -> Data {
        var request = URLRequest(url: baseURL.appending(path: path))
        request.httpMethod = method
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        if let body {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try JSONSerialization.data(withJSONObject: body)
        }
        let (data, response) = try await session.sharpitData(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        if status == 401 { throw SharpitAPIError.unauthorized }
        if status == 422 { throw ThresholdTestFailure.unreadable }
        guard (200...299).contains(status) else { throw SharpitAPIError.server }
        return data
    }

    func status(token: String) async throws -> V1ThresholdTestStatus {
        try JSONDecoder().decode(V1ThresholdTestStatus.self, from: try await send("/api/v1/threshold-tests", token: token))
    }

    func schedule(testId: String, date: String, replacing sessionId: String?, token: String) async throws {
        var body: [String: Any] = ["testId": testId, "date": date]
        if let sessionId { body["replacesSessionId"] = sessionId }
        try await SharpitRetry.run { _ = try await send("/api/v1/threshold-tests", method: "POST", body: body, token: token) }
    }

    func apply(sessionId: String, seconds400: Int?, seconds200: Int?, token: String) async throws {
        var body: [String: Any] = [:]
        if let seconds400, let seconds200 {
            body = ["seconds400": seconds400, "seconds200": seconds200]
        }
        let path = "/api/v1/threshold-tests/\(sessionId)/apply"
        try await SharpitRetry.run { _ = try await send(path, method: "POST", body: body, token: token) }
    }
}

nonisolated enum ThresholdTestFailure: Error, Equatable {
    /// The recording cannot tell (no power meter, too short), or the swim times make no sense.
    case unreadable
}

// MARK: - Store

@Observable
@MainActor
final class ThresholdTestStore {
    private(set) var status: V1ThresholdTestStatus?
    private(set) var error: String?
    private(set) var busy: Set<String> = []

    private let client: any ThresholdTestServing
    private let tokenProvider: () async throws -> String
    private let modelContext: ModelContext?

    /// Opens on the answer kept on the iPhone, so the section paints with the page.
    init(
        client: any ThresholdTestServing = ThresholdTestClient(),
        tokenProvider: @escaping () async throws -> String,
        modelContext: ModelContext? = nil
    ) {
        self.client = client
        self.tokenProvider = tokenProvider
        self.modelContext = modelContext
        status = ResponseCache.read(V1ThresholdTestStatus.self, key: ResponseCacheKey.thresholdTests, context: modelContext)
    }

    var hasContent: Bool {
        guard let status else { return false }
        return !status.due.isEmpty || !status.scheduled.isEmpty || !status.results.isEmpty
    }

    func load() async {
        guard let fresh = try? await client.status(token: try await tokenProvider()) else { return }
        status = fresh
        ResponseCache.write(fresh, key: ResponseCacheKey.thresholdTests, context: modelContext)
    }

    /// True once the test is in the plan.
    func schedule(_ due: V1ThresholdTestStatus.Due, on day: String) async -> Bool {
        await schedule(due.testId, on: day, replacing: nil)
    }

    /// The session planned becomes the test. Read again either way: the plan may have moved since.
    func accept(_ proposal: V1ThresholdTestStatus.Proposal) async -> Bool {
        let isIn = await schedule(proposal.testId, on: proposal.date, replacing: proposal.replaces.sessionId)
        if !isIn { await load() }
        return isIn
    }

    private func schedule(_ testId: String, on day: String, replacing sessionId: String?) async -> Bool {
        busy.insert(testId)
        defer { busy.remove(testId) }
        do {
            try await client.schedule(testId: testId, date: day, replacing: sessionId, token: try await tokenProvider())
            error = nil
            await load()
            return true
        } catch {
            self.error = String(localized: "Le test n'a pas pu être ajouté à ton plan. Réessaie.")
            return false
        }
    }

    /// True once the result is written to the profile.
    func apply(_ result: V1ThresholdTestStatus.Result, seconds400: Int? = nil, seconds200: Int? = nil) async -> Bool {
        busy.insert(result.sessionId)
        defer { busy.remove(result.sessionId) }
        do {
            try await client.apply(
                sessionId: result.sessionId,
                seconds400: seconds400,
                seconds200: seconds200,
                token: try await tokenProvider()
            )
            error = nil
            await load()
            return true
        } catch ThresholdTestFailure.unreadable {
            error = result.needsSwimTimes
                ? String(localized: "Ces temps ne donnent pas de CSS : le 400 m doit être plus long que le 200 m.")
                : String(localized: "Ce test n'a pas pu être lu. Il faut l'enregistrement de la montre, avec la puissance pour le vélo.")
            return false
        } catch {
            self.error = String(localized: "Le résultat n'a pas pu être appliqué. Réessaie.")
            return false
        }
    }
}

// MARK: - Readout

enum ThresholdTestReadout {
    /// « 247 W », « 4:10 /km · 172 bpm », « 1:36 /100 m ».
    static func values(_ values: V1ThresholdTestStatus.Values) -> String? {
        var parts: [String] = []
        if let ftp = values.ftpW { parts.append("\(Int(ftp.rounded())) W") }
        if let pace = values.runThresholdPaceSecPerKm { parts.append("\(clock(pace)) /km") }
        if let lthr = values.lthr { parts.append("\(Int(lthr.rounded())) bpm") }
        if let css = values.swimCssSecPer100m { parts.append("\(clock(css)) /100 m") }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    static func clock(_ seconds: Double) -> String {
        let total = Int(seconds.rounded())
        return String(format: "%d:%02d", total / 60, total % 60)
    }

    /// « m:ss » typed by the athlete, in seconds; nil when it is not a time.
    static func seconds(from text: String) -> Int? {
        let parts = text.trimmingCharacters(in: .whitespaces).split(separator: ":")
        guard parts.count == 2, let minutes = Int(parts[0]), let seconds = Int(parts[1]), (0..<60).contains(seconds) else {
            return nil
        }
        return minutes * 60 + seconds
    }

    /// The next seven days, as the plan names them, from today.
    static func days(from now: Date = .now, calendar: Calendar = .current) -> [(id: String, label: String)] {
        (0..<7).compactMap { offset in
            guard let day = calendar.date(byAdding: .day, value: offset, to: now) else { return nil }
            let id = TrainingDayId.today(in: calendar, now: day)
            let label = offset == 0
                ? String(localized: "Aujourd'hui")
                : offset == 1 ? String(localized: "Demain")
                : day.sharpitFormatted(.dateTime.weekday(.wide).day().month(.wide)).capitalizedFirst
            return (id, label)
        }
    }

    static func dayLabel(_ trainingDayId: String) -> String {
        guard let date = TrainingDayId.date(trainingDayId) else { return trainingDayId }
        return date.sharpitFormatted(.dateTime.weekday(.wide).day().month(.wide))
    }
}
