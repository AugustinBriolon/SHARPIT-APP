import SwiftUI

private extension CoachConversationSummary {
    static let placeholders: [CoachConversationSummary] = (0..<6).map { index in
        CoachConversationSummary(
            id: "skeleton-\(index)",
            title: String(localized: "Conversation avec le coach sur la semaine"),
            updatedAt: Date(timeIntervalSinceNow: -Double(index) * 86_400)
        )
    }
}
