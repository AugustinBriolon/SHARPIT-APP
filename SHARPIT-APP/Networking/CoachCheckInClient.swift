import Foundation

/// A check-in the athlete scheduled (SHARPIT ADR-164): the coach writes in the inbox on its days,
/// at the morning or midday sync.
nonisolated struct V1CoachCheckIn: Codable, Equatable, Sendable, Identifiable {
    enum Moment: String, Codable, CaseIterable, Sendable {
        case morning = "MORNING"
        case midday = "MIDDAY"
    }

    let id: String
    var instruction: String
    var moment: Moment
    /// ISO weekdays 1 (Monday) … 7; empty is every day.
    var weekdays: [Int]
    var once: Bool
    var active: Bool
    var lastRunDay: String?
}

nonisolated struct CoachCheckInDraft: Equatable, Sendable {
    var instruction = ""
    var moment: V1CoachCheckIn.Moment = .morning
    var weekdays: Set<Int> = []
    var once = false

    var canSave: Bool { instruction.trimmingCharacters(in: .whitespacesAndNewlines).count >= 3 }
}

nonisolated protocol CoachCheckInServing: Sendable {
    func checkIns(token: String) async throws -> [V1CoachCheckIn]
    func create(_ draft: CoachCheckInDraft, token: String) async throws -> V1CoachCheckIn
    func setActive(id: String, active: Bool, token: String) async throws
    func delete(id: String, token: String) async throws
}

actor CoachCheckInClient: CoachCheckInServing {
    private let session: URLSession
    private let baseURL: URL

    init(session: URLSession = .shared, baseURL: URL = APIConfiguration.baseURL) {
        self.session = session
        self.baseURL = baseURL
    }

    private struct ListResponse: Decodable { let checkIns: [V1CoachCheckIn] }
    private struct OneResponse: Decodable { let checkIn: V1CoachCheckIn }
    private struct Refusal: Decodable { let error: String? }

    func checkIns(token: String) async throws -> [V1CoachCheckIn] {
        let (data, status) = try await send(path: "/api/v1/coach/check-ins", method: "GET", body: nil, token: token)
        try Self.check(status, data)
        return try JSONDecoder().decode(ListResponse.self, from: data).checkIns
    }

    func create(_ draft: CoachCheckInDraft, token: String) async throws -> V1CoachCheckIn {
        let body: [String: Any] = [
            "instruction": draft.instruction.trimmingCharacters(in: .whitespacesAndNewlines),
            "moment": draft.moment.rawValue,
            "weekdays": draft.weekdays.sorted(),
            "once": draft.once,
        ]
        let (data, status) = try await send(path: "/api/v1/coach/check-ins", method: "POST", body: body, token: token)
        try Self.check(status, data)
        return try JSONDecoder().decode(OneResponse.self, from: data).checkIn
    }

    func setActive(id: String, active: Bool, token: String) async throws {
        try await SharpitRetry.run {
            let (data, status) = try await self.send(path: "/api/v1/coach/check-ins/\(id)", method: "PATCH", body: ["active": active], token: token)
            try Self.check(status, data)
        }
    }

    func delete(id: String, token: String) async throws {
        try await SharpitRetry.run {
            let (data, status) = try await self.send(path: "/api/v1/coach/check-ins/\(id)", method: "DELETE", body: nil, token: token)
            if status == 404 { return }
            try Self.check(status, data)
        }
    }

    private func send(path: String, method: String, body: [String: Any]?, token: String) async throws -> (Data, Int) {
        var request = URLRequest(url: baseURL.appending(path: path))
        request.httpMethod = method
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        if let body {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try JSONSerialization.data(withJSONObject: body)
        }
        let (data, response) = try await session.sharpitData(for: request)
        return (data, (response as? HTTPURLResponse)?.statusCode ?? 0)
    }

    private static func check(_ status: Int, _ data: Data) throws {
        switch status {
        case 200...299: return
        case 401: throw SharpitAPIError.unauthorized
        case 403 where SharpitAPIError.isProRequired(data): throw SharpitAPIError.proRequired
        case 400...499:
            let message = (try? JSONDecoder().decode(Refusal.self, from: data))?.error
            throw message.map(SharpitAPIError.message) ?? SharpitAPIError.badRequest
        default: throw SharpitAPIError.server
        }
    }
}
