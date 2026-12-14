#if DEBUG
import SwiftUI

/// The weekly review on a fixed week, to check its layout in the simulator without an account.
/// Debug builds only: `-SharpitWeeklyReviewDemo`.
enum WeeklyReviewDemo {
    static var isRequested: Bool {
        ProcessInfo.processInfo.arguments.contains("-SharpitWeeklyReviewDemo")
            || UserDefaults.standard.bool(forKey: "SharpitWeeklyReviewDemo")
    }
}

struct WeeklyReviewDemoHost: View {
    var body: some View {
        NavigationStack {
            WeeklyReviewView(store: WeeklyReviewStore(client: DemoReviewClient(), tokenProvider: { "demo" }))
        }
    }
}

private struct DemoReviewClient: WeeklyReviewServing {
    /// `-SharpitWeeklyReviewFree`: the figures a Free athlete reads, no text (SHARPIT-WEBAPP ADR-196).
    private var isFree: Bool { ProcessInfo.processInfo.arguments.contains("-SharpitWeeklyReviewFree") }

    func latestReview(token: String) async throws -> V1WeeklyReview? {
        let review = written
        guard isFree else { return review }
        return V1WeeklyReview(id: "computed", weekStart: review.weekStart, content: "", stats: review.stats, computedReason: .pro)
    }

    private var written: V1WeeklyReview {
        V1WeeklyReview(
            id: "demo",
            weekStart: "2026-09-21",
            content: String(localized: """
            ## Bilan d'entraînement
            Tu as bouclé **4 séances sur 5**, pour une charge en hausse de 12 %.

            ## Sommeil & récupération
            Nuits régulières autour de **7 h**, avec une nuit courte mercredi.

            ## Ce qui a bien marché
            - Seuil de jeudi tenu à 4:05/km du début à la fin
            - Quatre séances sur cinq, sans trou dans la semaine

            ## Écarts à surveiller
            - Nuit courte mercredi avant la séance de seuil

            ## Focus semaine prochaine
            Reprise du **volume aérobie** : une sortie longue en endurance, le renforcement gardé.

            ## Une action
            - Cale la sortie longue de 1 h 30 jeudi midi
            """),
            stats: V1WeeklyStats(
                weekStart: "2026-09-21",
                dailyLoad: [45, nil, 72, 40, nil, 95, 60],
                dailySleepScore: [80, 76, 58, 82, 79, 85, 81],
                byType: [.init(type: "RUN", count: 3, durationMin: 190), .init(type: "STRENGTH", count: 1, durationMin: 45), .init(type: "BIKE", count: 1, durationMin: 55)],
                sessionsDone: 4,
                sessionsPlanned: 5,
                sessionsCompleted: 4,
                totalLoad: 312,
                totalDurationMin: 290,
                prevTotalLoad: 278,
                sleep: .init(avgDurationMin: 431, avgScore: 78),
                recovery: .init(avgReadiness: 71, avgHrv: 55)
            )
        )
    }

    func generateReview(token: String) async throws -> V1WeeklyReview {
        try await latestReview(token: token)!
    }
}
#endif
