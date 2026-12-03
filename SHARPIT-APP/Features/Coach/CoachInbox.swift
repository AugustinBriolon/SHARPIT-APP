import Foundation
import Observation
import SwiftUI

/// The coach's inbox (web ADR-155): the morning proposal, a missed key session and the week in
/// review, kept as coach messages in one conversation the athlete can answer. The server says
/// which conversation it is and when its messages came; what is new is counted here, against the
/// last time the athlete read it on this iPhone — the coach lives on the iPhone only.
nonisolated struct V1CoachInbox: Decodable, Equatable, Sendable {
    let conversationId: String?
    /// When each inbox message arrived, ISO 8601 in UTC, newest first.
    let recent: [String]
}

nonisolated protocol CoachInboxServing: Sendable {
    func inbox(token: String) async throws -> V1CoachInbox
}

actor CoachInboxClient: CoachInboxServing {
    private let session: URLSession
    private let baseURL: URL

    init(session: URLSession = .shared, baseURL: URL = APIConfiguration.baseURL) {
        self.session = session
        self.baseURL = baseURL
    }

    func inbox(token: String) async throws -> V1CoachInbox {
        var request = URLRequest(url: baseURL.appending(path: "/api/v1/coach/inbox"))
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        let (data, response) = try await session.sharpitData(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        if status == 401 { throw SharpitAPIError.unauthorized }
        guard (200...299).contains(status) else { throw SharpitAPIError.server }
        return try JSONDecoder().decode(V1CoachInbox.self, from: data)
    }
}

@Observable
@MainActor
final class CoachInboxStore {
    private(set) var conversationId: String?
    private(set) var recent: [String] = []
    private var seenAt: String?

    static let seenKey = "coachInboxSeenAt"
    private let client: any CoachInboxServing
    private let defaults: UserDefaults

    init(client: any CoachInboxServing = CoachInboxClient(), defaults: UserDefaults = .standard) {
        self.client = client
        self.defaults = defaults
        seenAt = defaults.string(forKey: Self.seenKey)
    }

    /// The coach's messages since the athlete last read the inbox. ISO strings in UTC compare as
    /// dates do.
    var unreadCount: Int {
        guard let seenAt else { return recent.count }
        return recent.filter { $0 > seenAt }.count
    }

    /// A failed read keeps what was known: a badge never blinks out for a dropped connection.
    func refresh(token: () async throws -> String) async {
        guard let bearer = try? await token(),
              let inbox = try? await client.inbox(token: bearer)
        else { return }
        conversationId = inbox.conversationId
        recent = inbox.recent
    }

    /// The athlete has the inbox on screen: everything in it is read.
    func markSeen() {
        guard let newest = recent.first, newest != seenAt else { return }
        seenAt = newest
        defaults.set(newest, forKey: Self.seenKey)
    }
}

/// What the Coach tab does with unread inbox messages. The badge promises them, so arriving on
/// the tab shows them — even over another conversation, which stays in the history (the
/// athlete's remark, 2026-12-03: the tab opened on an old thread and the badge led nowhere).
/// Never over an exchange under way, and never by swapping the thread under the athlete's eyes.
nonisolated enum CoachInboxOpening: Equatable {
    case nothing
    /// The inbox is already on screen: read it again so the new message shows.
    case reload
    case open

    static func decide(unread: Int, isInboxOnScreen: Bool, isThreadEmpty: Bool, isBusy: Bool, isArriving: Bool) -> Self {
        guard unread > 0, !isBusy else { return .nothing }
        if isInboxOnScreen { return .reload }
        return isThreadEmpty || isArriving ? .open : .nothing
    }
}

/// What a coach message from the inbox offers to open — the same place its push opens.
struct CoachInboxAction: Equatable {
    let label: String
    let destination: NotificationDestination

    init?(message: CoachMessage) {
        guard message.role == .assistant,
              let action = message.stored?["metadata"]?["inbox"]?["action"],
              let label = action["label"]?.string, !label.isEmpty,
              let userInfo = action.foundationObject as? [String: Any],
              let destination = PushNotificationManager.destination(for: userInfo)
        else { return nil }
        self.label = label
        self.destination = destination
    }
}

/// The inbox message's action, one line under it as the follow-ups read.
struct CoachInboxActionLine: View {
    let action: CoachInboxAction
    let onOpen: (NotificationDestination) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            CliniqueDivider()
            Button {
                onOpen(action.destination)
            } label: {
                HStack(alignment: .firstTextBaseline, spacing: SharpitSpacing.sm) {
                    Image(systemName: "arrow.up.right")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(SharpitColor.pillarCoach)
                        .accessibilityHidden(true)
                    Text(action.label)
                        .font(SharpitTypography.system(size: 15, weight: .semibold, relativeTo: .subheadline))
                        .foregroundStyle(SharpitColor.foreground)
                    Spacer(minLength: 0)
                }
                .padding(.vertical, 12)
                .frame(minHeight: SharpitSpacing.minimumTouchTarget)
                .contentShape(Rectangle())
            }
            .buttonStyle(.sharpitPressable)
        }
        .padding(.top, SharpitSpacing.sm)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
