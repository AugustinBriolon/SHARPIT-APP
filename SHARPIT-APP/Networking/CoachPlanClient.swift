import Foundation

protocol CoachPlanServing: Sendable {
    /// Streams the week as the coach writes it: `onDraft` receives the sessions written so far,
    /// each time the list grows or a session fills in. The model's reasoning is not sent
    /// (the server hides it), so the drafts are the only sign of progress.
    func generateWeek(
        days: Int,
        goalId: String?,
        focus: String?,
        startDate: Date?,
        token: String,
        onDraft: @escaping @Sendable ([V1GeneratedSession]) -> Void
    ) async throws -> V1GeneratedPlan


    /// Puts generated sessions in the plan through the web generator's own mapping
    /// (`/api/v1/coach/plan/insert`): the coach's prescriptions travel as the coach wrote them.
    /// All or nothing — a refused week leaves the plan untouched.
    func insertWeek(_ sessions: [V1GeneratedSession], goalId: String?, token: String) async throws
}

/// « Ajuster le planning »: the coach reads what was done and proposes changes to the sessions
/// ahead; the ones kept are applied through the web adapter's own mapping.
protocol PlanAdjustmentServing: Sendable {
    /// `answers` are the athlete's to the questions the last call asked: the coach then proposes.
    func adaptPlan(
        days: Int,
        focus: String?,
        answers: [V1AdaptAnswer],
        token: String,
        onReasoning: @escaping @Sendable (String) -> Void
    ) async throws -> V1AdaptPlanResult

    /// All the changes checked before the first is written (`/api/v1/coach/adapt/apply`).
    func applyAdjustments(_ changes: [V1AdaptChange], token: String) async throws
}

/// Where a generation really is, as the server says it (SHARPIT ADR-198).
nonisolated enum V1PlanStage: Int, CaseIterable, Sendable {
    case reading, thinking, writing, checking

    init?(code: String?) {
        switch code {
        case "reading": self = .reading
        case "thinking": self = .thinking
        case "writing": self = .writing
        case "checking": self = .checking
        default: return nil
        }
    }
}

/// One thing the coach read before writing: a code and its value, worded here.
nonisolated struct V1PlanFact: Decodable, Sendable, Hashable {
    enum Kind: String, Decodable, Sendable {
        case load
        case recovery
        case busyDays = "busy_days"
        case zone
        case travel
        case goal
        case targetLoad = "target_load"
    }

    let kind: Kind
    var value: Double?
    var label: String?

    var symbol: String {
        switch kind {
        case .load: "chart.bar"
        case .recovery: "heart"
        case .busyDays: "calendar"
        case .zone: "bandage"
        case .travel: "airplane"
        case .goal: "flag.checkered"
        case .targetLoad: "scope"
        }
    }
}

/// A week generated on the server in the background (`/api/v1/coach/plan/jobs`): the drafts
/// while the coach writes, then the week — or why it failed.
nonisolated struct V1PlanJob: Decodable, Sendable {
    let id: String
    /// `running`, `ready` or `failed`.
    let status: String
    var stage: V1PlanStage?
    var facts: [V1PlanFact] = []
    /// The days asked for, known once the athlete has been read.
    var startDate: String?
    var days: Int?
    var updatedAt: Date?
    var drafts: [V1GeneratedSession] = []
    var plan: V1GeneratedPlan?
    var error: String?

    enum CodingKeys: String, CodingKey { case id, status, stage, facts, startDate, days, updatedAt, drafts, plan, error }

    init(
        id: String, status: String, stage: V1PlanStage? = nil, facts: [V1PlanFact] = [], updatedAt: Date? = nil,
        drafts: [V1GeneratedSession] = [], plan: V1GeneratedPlan? = nil, error: String? = nil
    ) {
        self.id = id
        self.status = status
        self.stage = stage
        self.facts = facts
        self.updatedAt = updatedAt
        self.drafts = drafts
        self.plan = plan
        self.error = error
    }

    /// A fact of a kind this build does not know is left out, never the others with it.
    private struct Lenient: Decodable {
        let fact: V1PlanFact?
        init(from decoder: Decoder) { fact = try? V1PlanFact(from: decoder) }
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        status = try container.decode(String.self, forKey: .status)
        stage = V1PlanStage(code: try? container.decodeIfPresent(String.self, forKey: .stage))
        facts = ((try? container.decodeIfPresent([Lenient].self, forKey: .facts)) ?? []).compactMap(\.fact)
        startDate = try? container.decodeIfPresent(String.self, forKey: .startDate)
        days = try? container.decodeIfPresent(Int.self, forKey: .days)
        updatedAt = (try? container.decodeIfPresent(String.self, forKey: .updatedAt)).flatMap {
            try? Date($0, strategy: Date.ISO8601FormatStyle(includingFractionalSeconds: true))
        }
        drafts = ((try? container.decode([V1GeneratedSession].self, forKey: .drafts)) ?? []).filter(\.isDrafted)
        plan = try? container.decodeIfPresent(V1GeneratedPlan.self, forKey: .plan)
        error = try? container.decodeIfPresent(String.self, forKey: .error)
    }
}

/// Plan's generator: the week runs on the server, so leaving the app loses nothing and a push
/// says when it is ready.
nonisolated protocol PlanJobServing: Sendable {
    func startWeekJob(days: Int, goalId: String?, focus: String?, startDate: Date?, token: String) async throws -> V1PlanJob
    func planJob(id: String, token: String) async throws -> V1PlanJob?
    /// The latest generation, to pick up after the app was closed.
    func latestPlanJob(token: String) async throws -> V1PlanJob?
}

actor CoachPlanClient: CoachPlanServing, PlanJobServing, PlanAdjustmentServing {
    private let session: URLSession
    private let baseURL: URL

    init(session: URLSession = .shared, baseURL: URL = APIConfiguration.baseURL) {
        self.session = session
        self.baseURL = baseURL
    }

    func generateWeek(
        days: Int,
        goalId: String?,
        focus: String?,
        startDate: Date? = nil,
        token: String,
        onDraft: @escaping @Sendable ([V1GeneratedSession]) -> Void
    ) async throws -> V1GeneratedPlan {
        var payload: [String: Any] = [
            "days": days
        ]
        if let goalId, !goalId.isEmpty, goalId != "none" {
            payload["goalId"] = goalId
        }
        if let focus, !focus.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            payload["focus"] = focus.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        if let startDate {
            payload["startDate"] = APIDate.dayString(startDate)
        }

        return try await streamCoach(
            path: "/api/v1/coach/plan",
            payload: payload,
            token: token,
            onReasoning: { _ in },
            onPartial: { data in
                guard let draft = try? JSONDecoder().decode(V1GeneratedPlan.self, from: data) else { return }
                onDraft(draft.sessions.filter(\.isDrafted))
            }
        )
    }

    private nonisolated struct JobEnvelope: Decodable { let job: V1PlanJob? }

    func startWeekJob(days: Int, goalId: String?, focus: String?, startDate: Date?, token: String) async throws -> V1PlanJob {
        var payload: [String: Any] = ["days": days]
        if let goalId, !goalId.isEmpty { payload["goalId"] = goalId }
        if let focus, !focus.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            payload["focus"] = focus.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        if let startDate { payload["startDate"] = TrainingDayId.today(now: startDate) }
        var request = URLRequest(url: baseURL.appending(path: "/api/v1/coach/plan/jobs"))
        request.httpMethod = "POST"
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: payload)
        guard let job = try await sendJob(request) else { throw SharpitAPIError.server }
        return job
    }

    func planJob(id: String, token: String) async throws -> V1PlanJob? {
        var request = URLRequest(url: baseURL.appending(path: "/api/v1/coach/plan/jobs/\(id)"))
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        return try await sendJob(request)
    }

    func latestPlanJob(token: String) async throws -> V1PlanJob? {
        var request = URLRequest(url: baseURL.appending(path: "/api/v1/coach/plan/jobs"))
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        return try await sendJob(request)
    }

    private func sendJob(_ request: URLRequest) async throws -> V1PlanJob? {
        let data: Data
        let response: URLResponse
        (data, response) = try await session.sharpitData(for: request, isFresh: true)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        switch status {
        case 200..<300: return try JSONDecoder().decode(JobEnvelope.self, from: data).job
        case 401: throw SharpitAPIError.unauthorized
        case 403 where SharpitAPIError.isProRequired(data): throw SharpitAPIError.proRequired
        case 404: return nil
        case 402: throw CoachPlanError.custom("Tu as atteint ton quota de coach pour le moment. Réessaie plus tard, ou passe à SharpIt Pro.")
        case 429: throw SharpitAPIError.rateLimited
        default:
            let message = (try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["error"] as? String
            throw message.map(CoachPlanError.custom) ?? SharpitAPIError.server
        }
    }

    func insertWeek(_ sessions: [V1GeneratedSession], goalId: String?, token: String) async throws {
        var request = URLRequest(url: baseURL.appending(path: "/api/v1/coach/plan/insert"))
        request.httpMethod = "POST"
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let goal: JSONValue = goalId.map(JSONValue.string) ?? .null
        request.httpBody = try JSONEncoder().encode(JSONValue.object([
            "goalId": goal,
            "sessions": .array(sessions.map(\.insertBody)),
        ]))

        let (data, response) = try await session.sharpitData(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        if status == 401 { throw SharpitAPIError.unauthorized }
        if status == 403, SharpitAPIError.isProRequired(data) { throw SharpitAPIError.proRequired }
        if status == 422 {
            throw CoachPlanError.custom("Une séance a été écartée par le contrôle de sécurité. Décoche-la puis réessaie.")
        }
        guard (200...299).contains(status) else { throw SharpitAPIError.server }
    }

    func applyAdjustments(_ changes: [V1AdaptChange], token: String) async throws {
        var request = URLRequest(url: baseURL.appending(path: "/api/v1/coach/adapt/apply"))
        request.httpMethod = "POST"
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.httpBody = try JSONEncoder().encode(JSONValue.object(["changes": .array(changes.map(\.applyBody))]))

        let (_, response) = try await session.sharpitData(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        if status == 401 { throw SharpitAPIError.unauthorized }
        if status == 409 {
            throw CoachPlanError.custom("Une séance à ajuster a changé entre-temps. Relance l'ajustement.")
        }
        guard (200...299).contains(status) else { throw SharpitAPIError.server }
    }

    func adaptPlan(
        days: Int,
        focus: String?,
        answers: [V1AdaptAnswer],
        token: String,
        onReasoning: @escaping @Sendable (String) -> Void
    ) async throws -> V1AdaptPlanResult {
        var payload: [String: Any] = [
            "days": days
        ]
        if let focus, !focus.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            payload["focus"] = focus.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        if !answers.isEmpty {
            payload["answers"] = answers.map { ["question": $0.question, "answer": $0.answer] }
        }

        return try await streamCoach(
            path: "/api/v1/coach/adapt",
            payload: payload,
            token: token,
            onReasoning: onReasoning
        )
    }

    private func streamCoach<T: Decodable>(
        path: String,
        payload: [String: Any],
        token: String,
        onReasoning: @escaping @Sendable (String) -> Void,
        onPartial: (@Sendable (Data) -> Void)? = nil
    ) async throws -> T {
        var request = URLRequest(url: baseURL.appending(path: path))
        request.httpMethod = "POST"
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("text/event-stream, application/json", forHTTPHeaderField: "Accept")
        request.timeoutInterval = 300 // Generation can take 30-60s
        request.httpBody = try JSONSerialization.data(withJSONObject: payload)

        // A coach turn can write plans and memory while it streams: the reads after it go to the server.
        defer { Task { await SharpitReadShare.shared.forget() } }
        let (bytes, response) = try await session.bytes(for: request)
        if let http = response as? HTTPURLResponse {
            if http.statusCode == 401 { throw SharpitAPIError.unauthorized }
            guard (200..<300).contains(http.statusCode) else {
                if http.statusCode == 403 {
                    var body = Data()
                    for try await byte in bytes.prefix(4096) { body.append(byte) }
                    if SharpitAPIError.isProRequired(body) { throw SharpitAPIError.proRequired }
                }
                throw SharpitAPIError.server
            }
        }

        var reasoning = ""
        var finalResult: T?

        for try await line in bytes.lines {
            guard line.hasPrefix("data:") else { continue }
            let jsonString = line.dropFirst(5).trimmingCharacters(in: .whitespaces)
            guard !jsonString.isEmpty, jsonString != "[DONE]",
                  let jsonData = jsonString.data(using: .utf8),
                  let event = try? JSONSerialization.jsonObject(with: jsonData) as? [String: Any]
            else { continue }

            if let type = event["type"] as? String {
                switch type {
                case "reasoning":
                    if let delta = event["delta"] as? String {
                        reasoning += delta
                        onReasoning(reasoning)
                    }
                case "partial":
                    if let onPartial, let value = event["value"],
                       let data = try? JSONSerialization.data(withJSONObject: value) {
                        onPartial(data)
                    }
                case "result":
                    if let value = event["value"] {
                        let valueData = try JSONSerialization.data(withJSONObject: value)
                        finalResult = try JSONDecoder().decode(T.self, from: valueData)
                    }
                case "error":
                    let message = event["message"] as? String ?? String(localized: "La génération a échoué.")
                    throw CoachPlanError.custom(message)
                default:
                    break
                }
            }
        }

        if let finalResult {
            return finalResult
        }
        throw CoachPlanError.custom("Aucun résultat renvoyé par le coach.")
    }
}

enum CoachPlanError: Error, LocalizedError {
    case custom(String)

    var errorDescription: String? {
        switch self {
        case .custom(let message): message
        }
    }
}
