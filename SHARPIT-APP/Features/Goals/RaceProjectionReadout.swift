import Foundation

/// The server's race projection (`V1RaceProjection`) as the goal page reads it: the finish and
/// its range, the gap to the aim, how far to trust it, what would sharpen it, and each leg with
/// where its pace came from. The app never computes a projection itself.
struct RaceProjectionReadout: Sendable, Equatable {
    struct Leg: Sendable, Equatable, Identifiable {
        let segment: RaceLegSegment
        /// « d'après tes courses récentes »; nil when the server did not say.
        let sourceLabel: String?

        var id: Int { segment.id }
    }

    /// A point of the trajectory chart: a week's race-day projection, or today's.
    struct TrajectoryPoint: Sendable, Equatable {
        let date: Date
        let finishSec: Double
    }

    let projection: V1RaceProjection
    /// Where the current projection sits on the trajectory.
    let now: Date

    init(_ projection: V1RaceProjection, now: Date = Date()) {
        self.projection = projection
        self.now = now
    }

    /// « −7:12 vs objectif »; nil when the race names no target.
    var delta: RaceDelta? { projection.deltaSec.map(RaceDelta.init(seconds:)) }

    var confidenceLabel: String? {
        switch projection.confidence {
        case .low?: String(localized: "fiabilité faible")
        case .medium?: String(localized: "fiabilité moyenne")
        case .high?: String(localized: "fiabilité bonne")
        case nil: nil
        }
    }

    /// The weekly race-day projections then the current one; empty below two points, a line of
    /// one point saying nothing.
    var trajectory: [TrajectoryPoint] {
        let points = projection.history.map { TrajectoryPoint(date: $0.date, finishSec: $0.finishSec) }
            + [TrajectoryPoint(date: now, finishSec: projection.finishSec)]
        return points.count >= 2 ? points : []
    }

    var missing: [String] { projection.missing.filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty } }

    var legs: [Leg] {
        let timed = projection.legs.filter { $0.sec > 0 }
        let total = timed.reduce(0) { $0 + $1.sec }
        guard total > 0 else { return [] }
        return timed.enumerated().map { index, leg in
            Leg(
                segment: RaceLegSegment(
                    id: index,
                    sport: Self.sport(leg.kind),
                    label: Self.sport(leg.kind)?.label ?? leg.kind.rawValue.uppercased(),
                    durationSec: leg.sec,
                    fraction: leg.sec / total
                ),
                sourceLabel: leg.source.map(Self.sourceLabel)
            )
        }
    }

    private static func sport(_ kind: V1RaceProjection.LegKind) -> V1ActivityType? {
        switch kind {
        case .swim: .swim
        case .bike: .bike
        case .run: .run
        case .t1, .t2: nil
        }
    }

    private static func sourceLabel(_ source: V1RaceProjection.LegSource) -> String {
        switch source {
        case .history: String(localized: "d'après ton historique")
        case .recent: String(localized: "d'après tes courses récentes")
        case .profile: String(localized: "valeur du profil")
        case .default: String(localized: "valeur par défaut")
        }
    }
}
