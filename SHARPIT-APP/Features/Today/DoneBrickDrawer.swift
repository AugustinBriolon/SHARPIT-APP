import SwiftUI

/// A brick under way, as Résumé opens it: the chain it was, each leg beside the activity that
/// realized it — its duration, RPE and feeling — and the transitions between legs as measured.
struct DoneBrickPreview: Identifiable, Equatable {
    struct Leg: Equatable, Identifiable {
        let id: String
        let sport: String
        let title: String
        let activityId: String?
        let actual: V1TodayBrickLegActual?

        var isDone: Bool { activityId != nil }
    }

    let id: String
    /// The brick's group, which its evaluation is saved under; nil from servers that predate it.
    let brickGroupId: String?
    let summary: String?
    let legs: [Leg]
    /// Seconds from each leg's end to the next's start; nil where unknown.
    let transitionsSec: [Int?]

    var chain: String { legs.map(\.sport).joined(separator: " → ") }

    /// Every leg done — the brick can be judged as a whole.
    var isComplete: Bool { legs.allSatisfy(\.isDone) }

    /// Résumé's done brick line; nil for any other line.
    init?(card: SessionCardModel) {
        guard card.kind == .done, let legs = card.brickLegs, legs.count > 1 else { return nil }
        self.id = card.id
        self.brickGroupId = card.brickGroupId
        self.summary = card.subtitle
        self.legs = legs.map { leg in
            Leg(
                id: leg.id,
                sport: V1ActivityType(rawValue: leg.type)?.label ?? leg.type,
                title: leg.title,
                activityId: (leg.completed ?? false) ? leg.activityId : nil,
                actual: leg.actual
            )
        }
        self.transitionsSec = card.brickTransitionsSec ?? []
    }

    /// Plan's done brick: the prescribed legs beside the activities that realized them.
    init(planned brick: PlanDoneBrick) {
        self.id = brick.id
        self.brickGroupId = brick.id
        self.summary = brick.totalDurationMin.map { DoneBrickFormat.duration($0 * 60) + String(localized: " au total") }
        self.legs = brick.legs.map { leg in
            Leg(
                id: leg.session.id,
                sport: leg.activity?.type.label ?? leg.session.displayType,
                title: leg.session.title ?? leg.activity?.title ?? leg.session.displayType,
                activityId: leg.activity?.id,
                actual: leg.activity.map { activity in
                    V1TodayBrickLegActual(
                        durationSec: activity.duration.map { Int($0.rounded()) },
                        load: activity.load,
                        rpe: activity.rpe.map { Int($0.rounded()) },
                        feeling: nil
                    )
                }
            )
        }
        self.transitionsSec = zip(brick.legs, brick.legs.dropFirst()).map { previous, next in
            Self.transitionSec(from: previous.activity, to: next.activity)
        }
    }

    /// From one leg's end to the next's start; nil when either is unknown or they overlap.
    static func transitionSec(from previous: V1ActivityListItem?, to next: V1ActivityListItem?) -> Int? {
        guard let previous, let next, let duration = previous.duration else { return nil }
        let gap = next.date.timeIntervalSince(previous.date.addingTimeInterval(duration))
        return gap >= 0 ? Int(gap.rounded()) : nil
    }

    /// The transition before leg `index` (1 is T2), when measured.
    func transition(before index: Int) -> Int? {
        let position = index - 1
        guard position >= 0, position < transitionsSec.count else { return nil }
        return transitionsSec[position]
    }
}

enum DoneBrickFormat {
    /// « 2 min 04 », « 45 s » — as the web writes it.
    static func transition(_ seconds: Int) -> String {
        guard seconds >= 60 else { return "\(seconds) s" }
        return "\(seconds / 60) min \(String(format: "%02d", seconds % 60))"
    }

    /// « 1 h 20 », « 30 min ».
    static func duration(_ seconds: Int) -> String {
        SharpitFigureFormat.duration(seconds: Double(seconds))
    }
}
