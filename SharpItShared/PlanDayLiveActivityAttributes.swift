import ActivityKit
import Foundation

/// « Séance du jour »: the server starts it about an hour before a planned session, on a locked
/// iPhone, with a push-to-start (`docs/adr/0052`, SHARPIT ADR-182). Every field
/// is written by the server's JSON: the names here are its keys, and a date is a Unix time in
/// seconds since ActivityKit decodes pushed dates by its own default.
nonisolated struct SessionDayAttributes: ActivityAttributes {
    var sessionId: String
    /// `V1ActivityType`'s raw value: « RUN », « BIKE »…
    var sport: String
    /// « Course · Seuil »
    var title: String
    /// « 3 × 10' · 58 min », or the planned length alone.
    var detail: String
    var startsAt: Double
    var isKey: Bool
    /// The session's shape for its profile: work and easy steps by length; empty when a step has
    /// no time (a distance or a lap), since a profile of guessed lengths would lie.
    var blocks: [Block]

    nonisolated struct Block: Codable, Hashable, Sendable {
        var work: Bool
        var seconds: Int
    }

    nonisolated struct ContentState: Codable, Hashable, Sendable {
        /// A line the server may add later (the session moved, the forecast changed).
        var note: String?

        init(note: String? = nil) {
            self.note = note
        }
    }

    var activityType: V1ActivityType { V1ActivityType(rawValue: sport) ?? .other }
    var startDate: Date { Date(timeIntervalSince1970: startsAt) }
}

/// « Jour de course »: started on race morning with the eve's frozen projection, leg by leg.
nonisolated struct RaceDayAttributes: ActivityAttributes {
    var goalId: String
    var title: String
    var legs: [Leg]
    var finishSec: Int?
    var targetSec: Int?

    nonisolated struct Leg: Codable, Hashable, Sendable {
        /// « RUN », « BIKE », « SWIM »
        var sport: String
        var seconds: Int

        var activityType: V1ActivityType { V1ActivityType(rawValue: sport) ?? .other }
    }

    nonisolated struct ContentState: Codable, Hashable, Sendable {
        var note: String?

        init(note: String? = nil) {
            self.note = note
        }
    }
}

/// How the plan's activities read their figures — pure, so it is tested.
nonisolated enum PlanDayLiveCopy {
    /// « 28' », « 1 h 12 », « 2 h 31 »: a race's clock, minutes rounded.
    static func raceClock(_ seconds: Int) -> String {
        let minutes = Int((Double(max(seconds, 0)) / 60).rounded())
        guard minutes >= 60 else { return "\(minutes)'" }
        return String(format: "%d h %02d", minutes / 60, minutes % 60)
    }

    /// Each block's share of the session, for the profile's widths.
    static func shares(_ blocks: [SessionDayAttributes.Block]) -> [Double] {
        let total = blocks.reduce(0) { $0 + max($1.seconds, 0) }
        guard total > 0 else { return [] }
        return blocks.map { Double(max($0.seconds, 0)) / Double(total) }
    }
}
