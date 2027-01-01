import Foundation

/// The client for the canonical `/api/v1` contract (ADR-040). Each resource has its own
/// protocol so a screen and its tests depend only on what they read.
nonisolated protocol SleepServing: Sendable {
    func sleep(trainingDayId: String, token: String) async throws -> V1SleepResponse
}

/// A month of nights in one answer (SHARPIT ADR-255), ending on `until`, or on the athlete's today without one.
nonisolated protocol SleepNightsServing: Sendable {
    func sleepNights(until: String?, token: String) async throws -> [V1SleepResponse]
}

nonisolated protocol RecoveryServing: Sendable {
    func recovery(trainingDayId: String, token: String) async throws -> V1RecoveryResponse
}

/// Asks the server to pull the athlete's providers, and when it last did.
nonisolated protocol SyncServing: Sendable {
    func syncStatus(token: String) async throws -> V1SyncStatus
    func sync(token: String) async throws -> V1SyncStatus
}

/// Sends day summaries read from Apple Health; the server fills only what no provider wrote.
/// Workouts become activities, while no Garmin or Strava account is connected.
nonisolated protocol HealthUploadServing: Sendable {
    func uploadHealth(_ days: [HealthDailySummary], token: String) async throws -> Int
    func uploadWorkouts(_ workouts: [HealthWorkout], token: String) async throws -> HealthWorkoutUploadResult
}

nonisolated struct HealthWorkoutUploadResult: Decodable, Equatable, Sendable {
    /// False while Garmin or Strava is connected: those stay the source of sessions.
    let acceptsWorkouts: Bool
    let imported: Int
}

/// The page the app opens in an in-app authentication session to connect Strava / Google /
/// Withings (`POST /api/v1/<source>/handoff`, SHARPIT ADR-047). It carries a one-time sign-in
/// ticket, so it is a credential: never log it.
nonisolated protocol ProviderOAuthHandoffServing: Sendable {
    func providerHandoffURL(_ source: DisconnectableSource, token: String) async throws -> URL
}

nonisolated struct V1ProviderOAuthHandoff: Decodable, Sendable {
    let url: URL
}

/// Registers or unregisters APNs device tokens for morning verdict push notifications.
nonisolated protocol PushDeviceTokenServing: Sendable {
    func registerDeviceToken(_ deviceToken: String, debug: Bool, token: String) async throws
    func unregisterDeviceToken(_ deviceToken: String, token: String) async throws
}

/// What a push-to-start token starts: the server keys its sends by it.
nonisolated enum LiveActivityTokenKind: String, Sendable {
    case sessionDay = "session-day"
    case raceDay = "race-day"
}

/// Registers the push-to-start tokens of the plan's Live Activities (`docs/adr/0052`).
nonisolated protocol LiveActivityTokenServing: Sendable {
    func registerLiveActivityToken(_ hex: String, kind: LiveActivityTokenKind, debug: Bool, token: String) async throws
    func forgetLiveActivityTokens(token: String) async throws
    /// The update token of one « Séance du jour » iOS started: the server ends it at `startsAt`.
    func registerSessionDayEndToken(_ hex: String, startsAt: Double, debug: Bool, token: String) async throws
}

actor SharpitClient: TodayServing, MorningProposalServing, SleepServing, SleepNightsServing, BodyDaysServing, RecoveryServing, EffortServing, AdaptationServing, TrainingLoadServing, NutritionServing, DataDaysServing, SyncServing, HealthUploadServing, PushDeviceTokenServing, LiveActivityTokenServing, ProviderOAuthHandoffServing, SourcePrefsServing, AppleHealthLinking, AppleCalendarLinking, AppleCalendarBusyServing {
    private let session: URLSession
    private let baseURL: URL
    private let dayReads: DayReadCache

    init(
        session: URLSession = .shared,
        baseURL: URL = APIConfiguration.baseURL,
        dayReads: DayReadCache = .shared
    ) {
        self.session = session
        self.baseURL = baseURL
        self.dayReads = dayReads
    }

    func today(trainingDayId: String, token: String) async throws -> V1TodayResponse {
        try await day(V1TodayResponse.self, path: "/api/v1/today", trainingDayId: trainingDayId, token: token)
    }

    func answerMorningProposal(_ decisionId: String, _ answer: MorningAnswer, token: String) async throws {
        var fields: [String: Any] = ["decisionId": decisionId]
        switch answer {
        case .accept(let minutes):
            fields["action"] = "accept"
            fields["durationMin"] = minutes
        case .keep: fields["action"] = "reject"
        case .undo: fields["action"] = "undo"
        }
        let body = try JSONSerialization.data(withJSONObject: fields)
        _ = try await send(
            V1MorningProposalAnswer.self,
            path: "/api/v1/morning-recalibration/action",
            method: "POST",
            token: token,
            body: body
        )
    }

    func sleep(trainingDayId: String, token: String) async throws -> V1SleepResponse {
        try await day(V1SleepResponse.self, path: "/api/v1/sleep", trainingDayId: trainingDayId, token: token)
    }

    func sleepNights(until: String?, token: String) async throws -> [V1SleepResponse] {
        try await send(V1SleepNights.self, path: "/api/v1/sleep/nights", method: "GET", query: until.map { [URLQueryItem(name: "until", value: $0)] } ?? [], token: token).nights
    }

    func bodyDays(until: String?, token: String) async throws -> [V1BodyDay] {
        try await send(V1BodyDays.self, path: "/api/v1/body/days", method: "GET", query: until.map { [URLQueryItem(name: "until", value: $0)] } ?? [], token: token).days
    }

    func recovery(trainingDayId: String, token: String) async throws -> V1RecoveryResponse {
        try await day(V1RecoveryResponse.self, path: "/api/v1/recovery", trainingDayId: trainingDayId, token: token)
    }

    func effort(trainingDayId: String, token: String) async throws -> V1EffortResponse {
        try await day(V1EffortResponse.self, path: "/api/v1/effort", trainingDayId: trainingDayId, token: token)
    }

    func adaptation(trainingDayId: String, token: String) async throws -> V1AdaptationResponse {
        try await day(V1AdaptationResponse.self, path: "/api/v1/adaptation", trainingDayId: trainingDayId, token: token)
    }

    func trainingLoad(trainingDayId: String, token: String) async throws -> V1TrainingLoad {
        try await day(V1TrainingLoad.self, path: "/api/v1/training-load", trainingDayId: trainingDayId, token: token)
    }

    func nutrition(trainingDayId: String, token: String) async throws -> V1NutritionResponse {
        try await day(V1NutritionResponse.self, path: "/api/v1/nutrition", trainingDayId: trainingDayId, token: token)
    }

    func dataDays(domain: V1DataDaysDomain, from: String, to: String, token: String) async throws -> [String] {
        try await send(
            V1DataDays.self,
            path: "/api/v1/data-days",
            method: "GET",
            query: [
                URLQueryItem(name: "domain", value: domain.rawValue),
                URLQueryItem(name: "from", value: from),
                URLQueryItem(name: "to", value: to),
            ],
            token: token
        ).days
    }

    func syncStatus(token: String) async throws -> V1SyncStatus {
        try await send(V1SyncStatus.self, path: "/api/v1/sync-status", method: "GET", token: token)
    }

    /// A sync pulls every provider and can take a minute or more; the default 60 s timeout
    /// would give up on a request the server is still honouring.
    func sync(token: String) async throws -> V1SyncStatus {
        try await send(V1SyncStatus.self, path: "/api/v1/sync", method: "POST", token: token, timeout: 240)
    }

    func providerHandoffURL(_ source: DisconnectableSource, token: String) async throws -> URL {
        try await send(
            V1ProviderOAuthHandoff.self,
            path: "/api/v1/\(source.rawValue)/handoff",
            method: "POST",
            token: token
        ).url
    }

    func uploadHealth(_ days: [HealthDailySummary], token: String) async throws -> Int {
        let body = try JSONEncoder().encode(HealthUpload(source: "apple-health", days: days))
        return try await send(
            HealthUploadResult.self,
            path: "/api/v1/health-samples",
            method: "POST",
            token: token,
            body: body
        ).updatedDays
    }

    func sourcePrefs(token: String) async throws -> V1SourcePrefsResponse {
        try await send(V1SourcePrefsResponse.self, path: "/api/v1/integrations/source-prefs", method: "GET", token: token)
    }

    func setSourceOrder(_ order: [String], dataClass: String, token: String) async throws -> V1SourcePrefs {
        let body = try JSONEncoder().encode(SourceOrderPatch(dataClass: dataClass, order: order))
        return try await send(
            SourcePrefsPatchResult.self,
            path: "/api/v1/integrations/source-prefs",
            method: "PATCH",
            token: token,
            body: body
        ).prefs
    }

    func linkAppleHealth(_ linked: Bool, token: String) async throws {
        let body = try JSONEncoder().encode(["linked": linked])
        _ = try await send(AppleHealthLinkResult.self, path: "/api/v1/apple-health/link", method: "POST", token: token, body: body)
    }

    func linkAppleCalendar(_ linked: Bool, token: String) async throws {
        let body = try JSONEncoder().encode(["linked": linked])
        _ = try await send(AppleCalendarLinkResult.self, path: "/api/v1/apple-calendar/link", method: "POST", token: token, body: body)
    }

    func uploadAppleCalendarBusy(_ intervals: [V1CalendarBusyInterval], token: String) async throws {
        let body = try JSONEncoder().encode(V1AppleCalendarBusyUpload(intervals: intervals))
        _ = try await send(
            V1AppleCalendarBusyResult.self,
            path: "/api/v1/calendar/busy",
            method: "POST",
            token: token,
            body: body
        )
    }

    func uploadWorkouts(_ workouts: [HealthWorkout], token: String) async throws -> HealthWorkoutUploadResult {
        let body = try JSONEncoder().encode(HealthWorkoutUpload(source: "apple-health", workouts: workouts))
        return try await send(
            HealthWorkoutUploadResult.self,
            path: "/api/v1/health-workouts",
            method: "POST",
            token: token,
            body: body
        )
    }

    func registerDeviceToken(_ deviceToken: String, debug: Bool = false, token: String) async throws {
        let payload: [String: Any] = [
            "token": deviceToken,
            "platform": "ios",
            "bundleId": "app.sharpit.ios",
            "debug": debug,
        ]
        let body = try JSONSerialization.data(withJSONObject: payload)
        _ = try await send(
            V1DeviceTokenResponse.self,
            path: "/api/v1/push/device-token",
            method: "POST",
            token: token,
            body: body
        )
    }

    func registerLiveActivityToken(_ hex: String, kind: LiveActivityTokenKind, debug: Bool, token: String) async throws {
        let body = try JSONSerialization.data(withJSONObject: ["token": hex, "kind": kind.rawValue, "debug": debug] as [String: Any])
        _ = try await send(V1DeviceTokenResponse.self, path: "/api/v1/push/live-activity-token", method: "POST", token: token, body: body)
    }

    func registerSessionDayEndToken(_ hex: String, startsAt: Double, debug: Bool, token: String) async throws {
        let payload: [String: Any] = ["token": hex, "kind": "session-day-update", "startsAt": Int(startsAt), "debug": debug]
        let body = try JSONSerialization.data(withJSONObject: payload)
        _ = try await send(V1DeviceTokenResponse.self, path: "/api/v1/push/live-activity-token", method: "POST", token: token, body: body)
    }

    func forgetLiveActivityTokens(token: String) async throws {
        _ = try await send(V1DeviceTokenResponse.self, path: "/api/v1/push/live-activity-token", method: "DELETE", token: token, body: Data("{}".utf8))
    }

    func unregisterDeviceToken(_ deviceToken: String, token: String) async throws {
        let payload: [String: Any] = [
            "token": deviceToken,
        ]
        let body = try JSONSerialization.data(withJSONObject: payload)
        _ = try await send(
            V1DeviceTokenResponse.self,
            path: "/api/v1/push/device-token",
            method: "DELETE",
            token: token,
            body: body
        )
    }

    /// Every v1 read so far is one training day of one resource.
    private func day<Payload: Decodable & Sendable>(
        _ type: Payload.Type,
        path: String,
        trainingDayId: String,
        token: String
    ) async throws -> Payload {
        if let settled = dayReads.settled(type, day: trainingDayId) { return settled }
        let generation = dayReads.generation
        let data = try await sendData(
            path: path,
            method: "GET",
            query: [URLQueryItem(name: "trainingDayId", value: trainingDayId)],
            token: token
        )
        let payload = try Self.decode(type, from: data)
        dayReads.keep(payload, day: trainingDayId, data: data, generation: generation)
        return payload
    }

    private func send<Payload: Decodable>(
        _ type: Payload.Type,
        path: String,
        method: String,
        query: [URLQueryItem] = [],
        token: String,
        timeout: TimeInterval = 60,
        body: Data? = nil
    ) async throws -> Payload {
        try Self.decode(
            type,
            from: await sendData(path: path, method: method, query: query, token: token, timeout: timeout, body: body)
        )
    }

    nonisolated private static func decode<Payload: Decodable>(_: Payload.Type, from data: Data) throws -> Payload {
        do {
            return try JSONDecoder().decode(Payload.self, from: data)
        } catch {
            throw SharpitAPIError.server
        }
    }

    /// The body of a 2xx answer, as the server sent it; any other status thrown as its error.
    private func sendData(
        path: String,
        method: String,
        query: [URLQueryItem] = [],
        token: String,
        timeout: TimeInterval = 60,
        body: Data? = nil,
        allowingAuthRetry: Bool = true
    ) async throws -> Data {
        guard var components = URLComponents(
            url: baseURL.appending(path: path),
            resolvingAgainstBaseURL: false
        ) else {
            throw SharpitAPIError.server
        }
        if !query.isEmpty { components.queryItems = query }
        guard let url = components.url else { throw SharpitAPIError.server }

        var request = URLRequest(url: url, timeoutInterval: timeout)
        request.httpMethod = method
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if let body {
            request.httpBody = body
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }

        let data: Data
        let response: URLResponse
        (data, response) = try await session.sharpitData(for: request)
        // A write may have changed a past day: a sync, a Health upload, an answer.
        if method != "GET" { dayReads.expireAll() }

        let statusCode = (response as? HTTPURLResponse)?.statusCode ?? 0
        if !(200...299).contains(statusCode) {
            let bodyString = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            #if DEBUG
            // Status only — never log Bearer or response bodies with athlete data.
            print("[SharpitClient] \(method) \(path) -> HTTP \(statusCode)")
            #endif

            // The server says why in French, but a caller needs to know it was only too soon.
            if statusCode == 429 { throw SharpitAPIError.rateLimited }
            // A 5xx is the server failing, not refusing: `.server` lets a write try again
            // (`SharpitRetry`) where a message would read as a refusal.
            if statusCode >= 500 { throw SharpitAPIError.server }

            // Only a 401 means the session is gone. A 403 is a refusal for this athlete (consents
            // owed, Pro, a coach quota): signing out on it logged new accounts out mid-onboarding.
            if statusCode == 401 {
                if allowingAuthRetry, let refreshed = await AuthSession.shared.refreshTokenOnce() {
                    return try await sendData(
                        path: path,
                        method: method,
                        query: query,
                        token: refreshed,
                        timeout: timeout,
                        body: body,
                        allowingAuthRetry: false
                    )
                }
                await AuthSession.shared.expireIfSessionGone(reason: "\(method) \(path)")
                throw SharpitAPIError.unauthorized
            }

            if let errorObj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                if let errorMessage = errorObj["error"] as? String {
                    throw SharpitAPIError.message(errorMessage)
                }
                if let message = errorObj["message"] as? String {
                    throw SharpitAPIError.message(message)
                }
                if let errors = errorObj["errors"] as? [[String: Any]],
                   let firstMsg = errors.first?["message"] as? String {
                    throw SharpitAPIError.message(firstMsg)
                }
            }

            switch statusCode {
            case 400:
                throw SharpitAPIError.badRequest
            case 403:
                throw SharpitAPIError.message("Cette action n'est pas ouverte à ton compte pour l'instant.")
            case 404:
                throw SharpitAPIError.message("Route introuvable sur le serveur (404)")
            default:
                if !bodyString.isEmpty && !bodyString.hasPrefix("<") && bodyString.count < 150 {
                    throw SharpitAPIError.message(bodyString)
                }
                throw SharpitAPIError.message("Requête refusée (\(statusCode))")
            }
        }

        return data
    }
}

private nonisolated struct HealthUpload: Encodable {
    let source: String
    let days: [HealthDailySummary]
}

private nonisolated struct SourceOrderPatch: Encodable {
    let action = "setOrder"
    let dataClass: String
    let order: [String]
}

private nonisolated struct SourcePrefsPatchResult: Decodable {
    let prefs: V1SourcePrefs
}

private nonisolated struct AppleHealthLinkResult: Decodable {
    let linked: Bool
}

private nonisolated struct AppleCalendarLinkResult: Decodable {
    let linked: Bool
}

private nonisolated struct HealthWorkoutUpload: Encodable {
    let source: String
    let workouts: [HealthWorkout]
}

private nonisolated struct HealthUploadResult: Decodable {
    let updatedDays: Int
}

nonisolated struct V1DeviceTokenResponse: Decodable, Sendable {
    let ok: Bool
    let id: String?
    let enabled: Bool?
}
