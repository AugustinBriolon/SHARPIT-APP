import Foundation

/// Why a coach answer did not help — the reasons `/api/v1/coach/answer-feedback` accepts
/// (SHARPIT ADR-161).
nonisolated enum CoachAnswerFeedbackReason: String, CaseIterable, Sendable {
    case inaccurate = "INACCURATE"
    case staleData = "STALE_DATA"
    case unsafe = "UNSAFE"
    case offTopic = "OFF_TOPIC"
    case tone = "TONE"
    case other = "OTHER"

    var label: String {
        switch self {
        case .inaccurate: String(localized: "C'est inexact")
        case .staleData: String(localized: "Données périmées")
        case .unsafe: String(localized: "Pas sûr pour moi")
        case .offTopic: String(localized: "À côté de la question")
        case .tone: String(localized: "Le ton")
        case .other: String(localized: "Autre chose")
        }
    }
}

nonisolated protocol CoachAnswerFeedbackServing: Sendable {
    func send(conversationId: String, messageId: String, reason: CoachAnswerFeedbackReason, token: String) async throws
}

actor CoachAnswerFeedbackClient: CoachAnswerFeedbackServing {
    private let session: URLSession
    private let baseURL: URL

    init(session: URLSession = .shared, baseURL: URL = APIConfiguration.baseURL) {
        self.session = session
        self.baseURL = baseURL
    }

    func send(conversationId: String, messageId: String, reason: CoachAnswerFeedbackReason, token: String) async throws {
        var request = URLRequest(url: baseURL.appending(path: "/api/v1/coach/answer-feedback"))
        request.httpMethod = "POST"
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: [
            "conversationId": conversationId,
            "messageId": messageId,
            "reason": reason.rawValue,
        ])
        try await SharpitRetry.run {
            let (_, response) = try await session.sharpitData(for: request)
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            if status == 401 { throw SharpitAPIError.unauthorized }
            if (400...499).contains(status) { throw SharpitAPIError.badRequest }
            guard (200...299).contains(status) else { throw SharpitAPIError.server }
        }
    }
}
