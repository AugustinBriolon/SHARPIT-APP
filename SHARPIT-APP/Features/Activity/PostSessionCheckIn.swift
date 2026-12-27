import ClerkKit
import Foundation
import SwiftUI
import UserNotifications

/// The one question asked after a session (web ADR-153). The « Séance dans la boîte » push carries
/// it under its title, with four buttons that answer without opening the app. The server picks the
/// question, stores the answer where the app stores it, and says whether « Ajuster le planning »
/// should open now; the app only offers the buttons and opens what it is told.
nonisolated struct V1PostSessionCheckIn: Codable, Equatable, Sendable {
    enum Kind: String, Codable, Sendable { case pain, feeling }

    let kind: Kind
    let activityId: String
    /// The zone asked about, for a pain question.
    let noteId: String?
    let question: String
}

/// The declared condition asked about after a session (web ADR-243), in the server's words: three answers,
/// the last one a sign to act on, with what to do about it.
nonisolated struct V1HealthCheckIn: Decodable, Equatable, Sendable {
    struct Answer: Decodable, Equatable, Identifiable, Sendable {
        let id: String
        let label: String
        var detail: String?
    }

    let key: String
    let question: String
    let answers: [Answer]
    /// The answer given for this session.
    var answered: String?
    var advice: String?

    var said: Answer? { answers.first { $0.id == answered } }
}

nonisolated struct V1PostSessionStatus: Decodable, Equatable, Sendable {
    /// The question still owed for the session, nil once answered.
    let checkIn: V1PostSessionCheckIn?
    /// What « Ajuster le planning » opens with when the answers call for it, else nil.
    let adaptFocus: String?
    /// After a pain answer: « settled » or « rose » since last evening (web ADR-181), else nil.
    var overnight: String? = nil
    var health: V1HealthCheckIn? = nil

    private enum CodingKeys: String, CodingKey { case checkIn, adaptFocus, overnight, health }
}

nonisolated protocol PostSessionCheckInServing: Sendable {
    func postSessionStatus(activityId: String, token: String) async throws -> V1PostSessionStatus
    func answerPostSession(
        _ checkIn: V1PostSessionCheckIn,
        answer: String,
        token: String
    ) async throws -> V1PostSessionStatus
    /// The morning sheet's reading, 0–10, filed under yesterday's session (web ADR-181).
    func answerMorning(_ check: MorningZoneCheck, severity: Int, token: String) async throws -> V1PostSessionStatus
    func answerHealth(_ key: String, answer: String, activityId: String, token: String) async throws -> V1PostSessionStatus
}

extension PostSessionCheckInServing {
    func answerMorning(_ check: MorningZoneCheck, severity: Int, token: String) async throws -> V1PostSessionStatus {
        throw SharpitAPIError.server
    }

    func answerHealth(_ key: String, answer: String, activityId: String, token: String) async throws -> V1PostSessionStatus {
        throw SharpitAPIError.server
    }
}

actor PostSessionCheckInClient: PostSessionCheckInServing {
    private let session: URLSession
    private let baseURL: URL

    init(session: URLSession = .shared, baseURL: URL = APIConfiguration.baseURL) {
        self.session = session
        self.baseURL = baseURL
    }

    private var endpoint: URL { baseURL.appending(path: "/api/v1/post-session-check-in") }

    func postSessionStatus(activityId: String, token: String) async throws -> V1PostSessionStatus {
        var request = URLRequest(
            url: endpoint.appending(queryItems: [URLQueryItem(name: "activityId", value: activityId)])
        )
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        return try await decode(request)
    }

    func answerPostSession(
        _ checkIn: V1PostSessionCheckIn,
        answer: String,
        token: String
    ) async throws -> V1PostSessionStatus {
        struct Body: Encodable {
            let activityId: String
            let kind: V1PostSessionCheckIn.Kind
            let noteId: String?
            let answer: String
        }
        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(
            Body(activityId: checkIn.activityId, kind: checkIn.kind, noteId: checkIn.noteId, answer: answer)
        )
        return try await decode(request)
    }

    func answerMorning(_ check: MorningZoneCheck, severity: Int, token: String) async throws -> V1PostSessionStatus {
        struct Body: Encodable {
            let activityId: String
            let kind = "pain"
            let noteId: String
            let severity: Int
        }
        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(
            Body(activityId: check.activityId, noteId: check.noteId, severity: severity)
        )
        return try await decode(request)
    }

    func answerHealth(_ key: String, answer: String, activityId: String, token: String) async throws -> V1PostSessionStatus {
        struct Body: Encodable {
            let activityId: String
            let kind = "health"
            let groundKey: String
            let answer: String
        }
        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(Body(activityId: activityId, groundKey: key, answer: answer))
        return try await decode(request)
    }

    private func decode(_ request: URLRequest) async throws -> V1PostSessionStatus {
        let (data, response) = try await session.sharpitData(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        if status == 401 { throw SharpitAPIError.unauthorized }
        guard (200...299).contains(status) else { throw SharpitAPIError.server }
        return try JSONDecoder().decode(V1PostSessionStatus.self, from: data)
    }
}

/// The notification side: the two categories, their buttons, and what a button press does.
nonisolated enum PostSessionCheckInNotification {
    static let painCategory = "SESSION_CHECK_IN_PAIN"
    static let feelingCategory = "SESSION_CHECK_IN_FEELING"
    /// Action identifiers carry the server's answer id after this prefix.
    static let actionPrefix = "post-session."

    /// Pain buttons stand for 0, 2, 5 and 8 on the zone's 0–10 scale; feeling buttons for the
    /// stored feeling words. The ids are the server's (`PAIN_ANSWERS`, `FEELING_ANSWERS`).
    static let painAnswers: [(id: String, title: String)] = [
        ("none", String(localized: "Rien senti")),
        ("light", String(localized: "Légère gêne")),
        ("clear", String(localized: "Gêne nette")),
        ("pain", String(localized: "Douleur")),
    ]
    static let feelingAnswers: [(id: String, title: String)] = [
        ("good", String(localized: "Bien")),
        ("okay", String(localized: "Correct")),
        ("hard", String(localized: "Difficile")),
        ("very_hard", String(localized: "Très dur")),
    ]

    /// Registered at launch: without its category, iOS shows the push with no buttons.
    static func categories() -> Set<UNNotificationCategory> {
        func category(_ id: String, _ answers: [(id: String, title: String)]) -> UNNotificationCategory {
            UNNotificationCategory(
                identifier: id,
                // No `.foreground`: the answer is sent without opening the app.
                actions: answers.map { UNNotificationAction(identifier: actionPrefix + $0.id, title: $0.title) },
                intentIdentifiers: []
            )
        }
        return [category(painCategory, painAnswers), category(feelingCategory, feelingAnswers)]
    }

    /// The question a push carries, if any.
    static func checkIn(from userInfo: [AnyHashable: Any]) -> V1PostSessionCheckIn? {
        guard let raw = userInfo["checkIn"],
              JSONSerialization.isValidJSONObject(raw),
              let data = try? JSONSerialization.data(withJSONObject: raw)
        else { return nil }
        return try? JSONDecoder().decode(V1PostSessionCheckIn.self, from: data)
    }

    /// The answer id a button press stands for, nil for a plain tap or a dismissal.
    static func answer(forAction identifier: String) -> String? {
        guard identifier.hasPrefix(actionPrefix) else { return nil }
        let answer = String(identifier.dropFirst(actionPrefix.count))
        return answer.isEmpty ? nil : answer
    }

    /// Sends a button's answer and posts what follows from it. Never throws: a press must not be
    /// lost silently.
    @MainActor static func handle(answer: String, to checkIn: V1PostSessionCheckIn) async {
        guard let content = await followUp(answer: answer, to: checkIn) else { return }
        let request = UNNotificationRequest(
            identifier: "post-session.\(checkIn.activityId)",
            content: content,
            trigger: nil
        )
        try? await UNUserNotificationCenter.current().add(request)
    }

    /// Sends the answer. When it calls for adapting, the follow-up offers « Ajuster le planning »
    /// with the reason said; when it cannot be sent, it offers to give it in the app; otherwise
    /// nothing follows.
    @MainActor static func followUp(
        answer: String,
        to checkIn: V1PostSessionCheckIn,
        client: any PostSessionCheckInServing = PostSessionCheckInClient(),
        token: () async throws -> String? = { try await Clerk.shared.auth.getToken() }
    ) async -> UNMutableNotificationContent? {
        do {
            guard let bearer = try await token() else { throw SharpitAPIError.unauthorized }
            let status = try await client.answerPostSession(checkIn, answer: answer, token: bearer)
            return status.adaptFocus.map(adaptContent(focus:))
        } catch {
            return retryContent(activityId: checkIn.activityId)
        }
    }

    static func adaptContent(focus: String) -> UNMutableNotificationContent {
        let content = UNMutableNotificationContent()
        content.title = String(localized: "On allège la suite ?")
        content.body = String(localized: "Bien noté. Je te propose une semaine plus légère, à toi de valider.")
        content.threadIdentifier = "session-done"
        content.userInfo = ["url": PushNotificationManager.adaptPath, "adapt": ["focus": focus]]
        return content
    }

    static func retryContent(activityId: String) -> UNMutableNotificationContent {
        let content = UNMutableNotificationContent()
        content.title = String(localized: "Ta réponse n’est pas passée")
        content.body = String(localized: "Redonne-la depuis ta séance, ça prend deux secondes.")
        content.threadIdentifier = "session-done"
        content.userInfo = ["url": PushNotificationManager.activityPathPrefix + activityId]
        return content
    }
}

/// Under the session's figures when its answers call for it (a zone at 5/10 or worse, a session
/// felt very hard, or a harder one coming): one line that opens « Ajuster le planning » with the
/// reason already said, as « Rattraper ma semaine » does for a missed one.
struct PostSessionAdaptRow: View {
    let action: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            ActivitySectionHeader(title: String(localized: "Après ta réponse"), trailing: nil)
            ActivityContextRow(
                title: String(localized: "Ajuster le planning"),
                value: String(localized: "Alléger la suite"),
                action: action,
                symbol: "calendar.badge.clock"
            )
        }
    }
}

extension EnvironmentValues {
    /// What « Ajuster le planning » opens with when this session's answers call for it.
    @Entry var postSessionAdaptFocus: String? = nil
}
