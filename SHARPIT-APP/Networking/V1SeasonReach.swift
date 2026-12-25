import Foundation

/// The season's heaviest week as the athlete's days and slots would hold it, against what the race asks,
/// and the smallest change of settings that closes the gap (`GET /api/v1/training-plans/reach`).
nonisolated struct V1SeasonReach: Decodable, Sendable, Equatable {
    struct Week: Decodable, Sendable, Equatable {
        let hours: Double
        let longRideMin: Int
        let longRunMin: Int
    }

    struct Lever: Decodable, Sendable, Equatable {
        /// 0 for Sunday, 6 for Saturday; nil when no day has to change.
        let openWeekday: Int?
        let sessionsPerWeek: Int?
        let reach: Week
    }

    let needs: Week
    let now: Week
    let enough: Bool
    let lever: Lever?
}
