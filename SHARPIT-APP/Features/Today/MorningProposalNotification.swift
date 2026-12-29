import ClerkKit
import Foundation
import UserNotifications

/// The morning's notification answered from the lock screen (SHARPIT ADR-249). Its words name neither a
/// length nor a direction, and nor do its buttons: others read that screen.
nonisolated enum MorningProposalNotification {
    static let category = "MORNING_PROPOSAL"
    static let follow = "morning-proposal.follow"
    static let keep = "morning-proposal.keep"

    /// Registered at launch: without its category, iOS shows the push with no buttons.
    static func categories() -> Set<UNNotificationCategory> {
        [UNNotificationCategory(
            identifier: category,
            // Behind the lock: the first of them changes the plan.
            actions: [
                UNNotificationAction(identifier: follow, title: String(localized: "Suivre ton conseil"), options: .authenticationRequired),
                UNNotificationAction(identifier: keep, title: String(localized: "Garder mon plan"), options: .authenticationRequired),
            ],
            intentIdentifiers: []
        )]
    }

    /// The decision a push carries, nil when none waits.
    static func decision(from userInfo: [AnyHashable: Any]) -> String? {
        (userInfo["decisionId"] as? String).flatMap { $0.isEmpty ? nil : $0 }
    }

    /// What a button stands for, nil for a plain tap or a dismissal.
    static func answer(forAction identifier: String) -> MorningAnswer? {
        switch identifier {
        case follow: .accept(minutes: nil)
        case keep: .keep
        default: nil
        }
    }

    /// Sends the answer. Never lost silently: when it cannot be sent, a notification offers to give it in the app.
    @MainActor static func handle(_ answer: MorningAnswer, to decision: String) async {
        guard let content = await followUp(answer, to: decision) else { return }
        try? await UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "morning-proposal", content: content, trigger: nil))
    }

    @MainActor static func followUp(
        _ answer: MorningAnswer, to decision: String, client: any MorningProposalServing = SharpitClient(),
        token: () async throws -> String? = { try await Clerk.shared.auth.getToken() }
    ) async -> UNMutableNotificationContent? {
        do {
            guard let bearer = try await token() else { throw SharpitAPIError.unauthorized }
            try await client.answerMorningProposal(decision, answer, token: bearer)
            return nil
        } catch {
            let content = UNMutableNotificationContent()
            content.title = String(localized: "Ta réponse n’est pas partie")
            content.body = String(localized: "Ouvre SharpIt pour me redire ton choix.")
            content.threadIdentifier = "morning-verdict"
            content.userInfo = ["decisionId": decision]
            return content
        }
    }
}
