@preconcurrency import ActivityKit
import ClerkKit
import Foundation

/// The push-to-start tokens of « Séance du jour » and « Jour de course »: the server starts those
/// activities on a locked iPhone (`docs/adr/0052`), so it needs each token iOS issues, and each
/// new one as iOS rotates them. Watched for the life of the process once notifications are on.
@MainActor
final class PlanDayLiveActivityTokens {
    static let shared = PlanDayLiveActivityTokens()

    private var watches: [Task<Void, Never>] = []

    func watch(
        tokenProvider: @escaping () async throws -> String,
        client: LiveActivityTokenServing
    ) {
        guard watches.isEmpty else { return }
        // Two main-actor tasks: each waits on its own sequence, the provider never leaves the actor.
        watches = [
            Task {
                await Self.forward(
                    Activity<SessionDayAttributes>.pushToStartTokenUpdates, kind: .sessionDay,
                    tokenProvider: tokenProvider, client: client
                )
            },
            Task {
                await Self.forward(
                    Activity<RaceDayAttributes>.pushToStartTokenUpdates, kind: .raceDay,
                    tokenProvider: tokenProvider, client: client
                )
            },
        ]
    }

    /// Notifications off: the server forgets this iPhone's tokens and stops starting activities.
    func forget(tokenProvider: () async throws -> String, client: LiveActivityTokenServing) async {
        watches.forEach { $0.cancel() }
        watches = []
        guard let token = try? await tokenProvider() else { return }
        try? await client.forgetLiveActivityTokens(token: token)
    }

    private static func forward(
        _ updates: some AsyncSequence<Data, Never>,
        kind: LiveActivityTokenKind,
        tokenProvider: () async throws -> String,
        client: LiveActivityTokenServing
    ) async {
        for await data in updates {
            let hex = data.map { String(format: "%02.2hhx", $0) }.joined()
            #if DEBUG
            let debug = true
            #else
            let debug = false
            #endif
            // Upkeep nobody asked for: a failure is not said; the next launch sends it again.
            _ = try? await SharpitRetry.run {
                try await client.registerLiveActivityToken(hex, kind: kind, debug: debug, token: try await tokenProvider())
            }
        }
    }
}

// MARK: - The end of « Séance du jour »

/// A start push cannot take « Séance du jour » away (iOS reads a dismissal date on an end event
/// only), so the card stayed for hours once its countdown reached zero (the athlete's remark,
/// 2026-12-05). iOS wakes the app to hand over each started activity's own token: the server keeps
/// it with the session's start and ends the activity once the start has come (SHARPIT-WEBAPP
/// `sendLiveActivityEnds`). Opening the app ends any it missed.
extension PlanDayLiveActivityTokens {
    private static var sessionEndsWatch: Task<Void, Never>?

    /// Started at launch, a background one included: that is when iOS hands the token over.
    static func watchSessionEnds(client: LiveActivityTokenServing = SharpitClient()) {
        guard sessionEndsWatch == nil else { return }
        sessionEndsWatch = Task {
            // Any wake ends what has started: a HealthKit delivery, a notification, a launch.
            await endStartedSessions()
            for activity in Activity<SessionDayAttributes>.activities { follow(activity, client: client) }
            for await activity in Activity<SessionDayAttributes>.activityUpdates { follow(activity, client: client) }
        }
    }

    private static func follow(_ activity: Activity<SessionDayAttributes>, client: LiveActivityTokenServing) {
        let startsAt = activity.attributes.startsAt
        Task {
            for await data in activity.pushTokenUpdates {
                let hex = data.map { String(format: "%02.2hhx", $0) }.joined()
                #if DEBUG
                let debug = true
                #else
                let debug = false
                #endif
                // Upkeep nobody asked for: a failure is not said; opening the app ends the card anyway.
                _ = try? await SharpitRetry.run {
                    try await client.registerSessionDayEndToken(hex, startsAt: startsAt, debug: debug, token: try await sessionToken())
                }
            }
        }
    }

    private static func sessionToken() async throws -> String {
        if Clerk.shared.user == nil { _ = try? await Clerk.shared.refreshClient() }
        guard let token = try await Clerk.shared.auth.getToken() else { throw SharpitAPIError.unauthorized }
        return token
    }

    /// The session whose time has come, as `endStartedSessions` reads it: its start reached.
    nonisolated static func hasStarted(_ attributes: SessionDayAttributes, now: Date) -> Bool {
        attributes.startDate <= now
    }

    /// On opening the app: every « Séance du jour » whose session has started leaves at once.
    static func endStartedSessions(now: Date = .now) async {
        for activity in Activity<SessionDayAttributes>.activities where hasStarted(activity.attributes, now: now) {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
    }
}
