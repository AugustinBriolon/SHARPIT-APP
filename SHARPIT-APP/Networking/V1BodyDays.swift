import Foundation

/// `GET /api/v1/body/days` — a month of recovery and effort in one answer (SHARPIT ADR-256).
nonisolated struct V1BodyDays: Decodable, Sendable {
    let days: [V1BodyDay]
}

nonisolated struct V1BodyDay: Decodable, Sendable {
    let trainingDayId: String
    /// As their own routes give them; nil for a day the server never read.
    let recovery: V1RecoveryResponse?
    let effort: V1EffortResponse?
    let heart: V1BodyDayHeart
    /// The heart, the night, the stress and the steps, each against the athlete's own months.
    let measures: [V1SleepMeasure]
    let sessions: [V1BodyDaySession]

    func measure(_ key: V1SleepMeasure.Key) -> V1SleepMeasure? { measures.first { $0.key == key } }
}

/// Ten minutes by ten minutes from midnight, nil where nothing was read.
nonisolated struct V1BodyDayHeart: Decodable, Sendable {
    let bpm: [Int?]
    let battery: [Int?]
    let batterySource: String?
}

nonisolated struct V1BodyDaySession: Decodable, Sendable, Identifiable {
    let id: String
    let sport: V1ActivityType
    let title: String?
    /// Minutes after midnight, on the athlete's clock.
    let startMin: Double
    let minutes: Double
}

/// A month ending on `until`, or on the athlete's today without one.
nonisolated protocol BodyDaysServing: Sendable {
    func bodyDays(until: String?, token: String) async throws -> [V1BodyDay]
}
