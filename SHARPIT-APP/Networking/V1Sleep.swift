import Foundation

/// `GET /api/v1/sleep` — mirrors `projectV1Sleep` in the web repository.
///
/// Every measure decodes as `Double`: the server computes some of them (averages,
/// regularity) and nothing guarantees they arrive whole, and one fractional value would
/// fail the whole payload.
nonisolated struct V1SleepResponse: Decodable, Sendable, Equatable {
    let apiVersion: Int
    let trainingDayId: String
    let nightStatus: V1SleepNightStatus
    let empty: V1DayEmpty?
    let score: Double?
    let adequacy: V1SleepAdequacy
    let durationMin: Double?
    let targetMin: Double
    let targetDeltaMin: Double?
    let delta7dMin: Double?
    let stages: V1SleepStages
    /// Minutes after midnight.
    let bedtimeMin: Double?
    let wakeMin: Double?
    let breakdown: V1SleepBreakdown
    let averages: V1SleepAverages
    let regularityMin: Double?
    let recommendedBedtimeMin: Double?
    /// Wind-down start, 45 min before recommended bedtime. API: GET /api/v1/sleep.
    var windDownStartMin: Double? = nil
    let recommendedDurationMin: Double?
    /// ADR-079 sleep needed. API: GET /api/v1/sleep.
    var sleepNeededMin: Double? = nil
    var sleepNeededContributors: V1SleepNeededContributors? = nil
    let debt7Min: Double?
    let debt14Min: Double?
    let recoveryNote: String?
    let history: [V1SleepNight]
    let insights: [V1SleepInsight]
    let confidencePct: Double?
    /// Tonight's bedtime (moved earlier for an early session tomorrow) and wind-down start, for
    /// the evening reminder. Absent from servers before it existed.
    var tonight: V1SleepTonight? = nil
    /// The night against the athlete's own months (SHARPIT ADR-254); absent from an older server.
    var reading: V1SleepReading? = nil
}

nonisolated struct V1SleepNights: Decodable, Sendable {
    let nights: [V1SleepResponse]
}

nonisolated struct V1SleepReading: Decodable, Sendable, Equatable {
    let measures: [V1SleepMeasure]
    let weights: [V1SleepWeight]
    /// From bed to wake, a mean every ten minutes; nil where the watch read nothing.
    let heart: [Double?]?

    func measure(_ key: V1SleepMeasure.Key) -> V1SleepMeasure? { measures.first { $0.key == key } }
}

nonisolated struct V1SleepMeasure: Decodable, Sendable, Hashable, Identifiable {
    let key: Key
    /// One value a day, oldest first, ending on the night read; a bedtime of the evening is under zero.
    let values: [Double?]
    /// Where eight nights in ten fall.
    let usual: Usual?

    var id: Key { key }

    nonisolated struct Usual: Decodable, Sendable, Hashable {
        let low: Double
        let high: Double
        /// The day in the middle, where it is sent.
        var middle: Double? = nil
    }

    nonisolated enum Key: String, Decodable, Sendable {
        case awake, hrv, restingHr, rem, deep, bedtime, wake, debt
        /// Of the day (`V1BodyDay`).
        case sleep, stress, steps
        case unknown

        init(from decoder: Decoder) throws { self = try Key(rawValue: decoder.singleValueContainer().decode(String.self)) ?? .unknown }
    }
}

/// Sleep gained, or lost under zero, on the nights that had it; not sure while it may still be chance.
nonisolated struct V1SleepWeight: Decodable, Sendable, Equatable, Identifiable {
    let key: Key
    let minutes: Double
    let nights: Int
    let isSure: Bool

    var id: Key { key }

    nonisolated enum Key: String, Decodable, Sendable {
        case beforeMidnight, mobility, strength, cardio, lateSport, unknown

        init(from decoder: Decoder) throws { self = try Key(rawValue: decoder.singleValueContainer().decode(String.self)) ?? .unknown }
    }
}

nonisolated struct V1SleepTonight: Decodable, Sendable, Equatable {
    /// Minutes after midnight.
    let bedtimeMin: Double
    let windDownStartMin: Double
    let tomorrow: Tomorrow?

    nonisolated struct Tomorrow: Decodable, Sendable, Equatable {
        let sportLabel: String
        /// "HH:mm", or nil for a session without a time.
        let startTime: String?
    }
}

nonisolated enum V1SleepNightStatus: String, Decodable, Sendable {
    case present
    case pending
    case missing
}

/// The empty state of a v1 day resource.
nonisolated struct V1DayEmpty: Decodable, Sendable, Equatable {
    let title: String
    let message: String?
}

nonisolated struct V1SleepAdequacy: Decodable, Sendable, Equatable {
    let key: Key
    let label: String

    nonisolated enum Key: String, Decodable, Sendable {
        case excellent = "EXCELLENT"
        case adequate = "ADEQUATE"
        case insufficient = "INSUFFICIENT"
        case severelyInsufficient = "SEVERELY_INSUFFICIENT"
        case pending = "PENDING"
        case missing = "MISSING"
        case unknown

        init(from decoder: Decoder) throws {
            let raw = try decoder.singleValueContainer().decode(String.self)
            self = Key(rawValue: raw) ?? .unknown
        }
    }
}

nonisolated struct V1SleepStages: Decodable, Sendable, Equatable {
    let deepMin: Double?
    let remMin: Double?
    let lightMin: Double?
    let awakeMin: Double?
}

nonisolated struct V1SleepBreakdown: Decodable, Sendable, Equatable {
    let durationScore: Double?
    let architectureScore: Double?
    let restorativeRatio: Double?
}

nonisolated struct V1SleepAverages: Decodable, Sendable, Equatable {
    let score: Double?
    let durationMin: Double?
    let deepPct: Double?
    let remPct: Double?
    let nights: Int
}

nonisolated struct V1SleepNight: Decodable, Sendable, Equatable, Identifiable {
    let date: String
    let minutes: Double?

    var id: String { date }
}

/// The web's `RecoveryTone` — shared by sleep and recovery insights.
nonisolated enum V1RecoveryTone: String, Decodable, Sendable {
    case good
    case moderate
    case low
    case neutral

    init(from decoder: Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        self = V1RecoveryTone(rawValue: raw) ?? .neutral
    }
}

nonisolated struct V1SleepInsight: Decodable, Sendable, Equatable, Hashable {
    let tone: V1RecoveryTone
    let title: String
    let detail: String
}

nonisolated struct V1SleepNeededContributors: Decodable, Sendable, Equatable {
    let debtBoostMin: Double
    let strainBoostMin: Double
    let efficiencyBoostMin: Double
}
