import Foundation
import Observation
import SwiftData

/// The list of past conversations, and removing from it.
@MainActor
@Observable
final class CoachHistoryStore {
    enum Phase: Equatable {
        case loading
        case loaded([CoachConversationSummary])
        case failed(String)
    }

    private(set) var phase: Phase = .loading
    /// Shown above the list when a deletion did not go through; the list is restored.
    private(set) var deletionFailure: String?

    private let conversations: any CoachConversationServing
    private let tokenProvider: () async throws -> String
    private let onDeleted: (String) -> Void
    private let modelContext: ModelContext?

    /// The list kept on the iPhone paints the history on its first frame; the read refreshes it
    /// behind (the athlete's remark, 2026-11-29: the history always took a while to come).
    init(
        conversations: any CoachConversationServing,
        tokenProvider: @escaping () async throws -> String,
        modelContext: ModelContext? = nil,
        onDeleted: @escaping (String) -> Void
    ) {
        self.conversations = conversations
        self.tokenProvider = tokenProvider
        self.onDeleted = onDeleted
        self.modelContext = modelContext
        if let kept = ResponseCache.read([CoachConversationSummary].self, key: ResponseCacheKey.coachConversations, context: modelContext) {
            phase = .loaded(kept)
        }
    }

    private func show(_ list: [CoachConversationSummary]) {
        phase = .loaded(list)
        ResponseCache.write(list, key: ResponseCacheKey.coachConversations, context: modelContext)
    }

    /// Reads the list. Conversations already shown stay while it is read again, and when the
    /// read fails: only a history never read opens on its skeleton or its error.
    func load() async {
        let shown: [CoachConversationSummary]? = if case .loaded(let list) = phase { list } else { nil }
        if shown == nil { phase = .loading }
        do {
            show(try await conversations.conversations(token: try await tokenProvider()))
        } catch is CancellationError {
        } catch let error as SharpitAPIError where error == .unauthorized {
            phase = .failed(String(localized: "Session expirée. Reconnecte-toi."))
        } catch {
            guard shown == nil else { return }
            phase = .failed(String(localized: "L'historique n'a pas pu être chargé."))
        }
    }

    /// The row leaves at once and comes back if the server refuses, so a swipe feels done.
    func delete(_ summary: CoachConversationSummary) async {
        guard case .loaded(let list) = phase else { return }
        deletionFailure = nil
        show(list.filter { $0.id != summary.id })
        do {
            try await SharpitRetry.run {
                try await conversations.delete(id: summary.id, token: try await tokenProvider())
            }
            onDeleted(summary.id)
        } catch {
            show(list)
            deletionFailure = String(localized: "La conversation n'a pas pu être supprimée.")
        }
    }
}
