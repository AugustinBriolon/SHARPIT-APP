@preconcurrency import ActivityKit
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
