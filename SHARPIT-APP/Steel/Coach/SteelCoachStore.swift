import Foundation
import Observation
import SwiftData

/// What the coach is read from and written through.
struct SteelCoachServices {
    var chat: any CoachChatServing = CoachChatClient()
    var conversations: any CoachConversationServing = CoachConversationClient()
    var quota: any CoachQuotaServing = CoachQuotaClient()
    var turns: (any CoachTurnServing)? = CoachTurnClient()
    var feedback: (any CoachAnswerFeedbackServing)? = CoachAnswerFeedbackClient()
    var checkIns: any CoachCheckInServing = CoachCheckInClient()
}

/// The coach, kept by the shell: a page closed while an answer is being written loses nothing. Everything
/// in it is the shipped store of the same thing.
@Observable
final class SteelCoachStore {
    let talk: CoachStore
    let history: CoachHistoryStore
    let subjects: CoachSubjectsStore
    let memory: CoachMemoryStore
    let checkIns: CoachCheckInsStore
    /// The meals added from this thread, by the card that showed them.
    var addedMeals: [String: FoodLogMeal] = [:]
    /// Set by the shell: the session a change bears on, when the weeks read hold it.
    @ObservationIgnored var planned: (String) -> V1PlannedSessionItem? = { _ in nil }

    init(
        services: SteelCoachServices, memory: any CoachMemoryServing, sessions: any PlannedSessionServing, activities: any ActivityServing,
        tokenProvider: @escaping () async throws -> String, modelContext: ModelContext?
    ) {
        let talk = CoachStore(
            client: services.chat, conversations: services.conversations, quota: services.quota, turns: services.turns, feedback: services.feedback,
            tokenProvider: tokenProvider
        )
        self.talk = talk
        history = CoachHistoryStore(
            conversations: services.conversations, tokenProvider: tokenProvider, modelContext: modelContext, onDeleted: { talk.forget(conversationId: $0) }
        )
        subjects = CoachSubjectsStore(sessions: sessions, activities: activities, tokenProvider: tokenProvider)
        self.memory = CoachMemoryStore(client: memory, tokenProvider: tokenProvider)
        checkIns = CoachCheckInsStore(client: services.checkIns, tokenProvider: tokenProvider)
    }

    /// Read ahead, behind the thread: the menu's sessions and the past conversations are there when asked.
    func readAhead() async {
        async let quota: Void = talk.refreshQuota()
        async let choices: Void = SharpitLastAnswer.load(subjects) { await subjects.refresh() }
        async let past: Void = history.load()
        async let kept: Void = memory.load()
        _ = await (quota, choices, past, kept)
    }
}
