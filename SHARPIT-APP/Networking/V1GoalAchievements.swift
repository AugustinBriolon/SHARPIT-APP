import Foundation

/// `GET /api/v1/goals/achievements` — each time a goal was reached, newest first: a weekly
/// volume kept for a week, a month, a chrono run once (`periodKey` `_performance`).
nonisolated struct V1GoalAchievement: Decodable, Sendable, Equatable, Identifiable {
    let id: String
    /// `auto` (a session met it) or `manual` (marked by the athlete).
    let source: String
    let value: Double?
    let targetValue: Double?
    /// `2026-W27`, `2026-07`, `2026`, or `_performance`.
    let periodKey: String
    let achievedAt: Date
    let goal: Goal
    let activity: Activity?

    nonisolated struct Goal: Decodable, Sendable, Equatable {
        let id: String
        let title: String
        let unit: String?
        let metricKey: String?
    }

    nonisolated struct Activity: Decodable, Sendable, Equatable {
        let id: String
        let title: String?
    }

    init(
        id: String,
        source: String = "auto",
        value: Double? = nil,
        targetValue: Double? = nil,
        periodKey: String,
        achievedAt: Date,
        goal: Goal,
        activity: Activity? = nil
    ) {
        self.id = id
        self.source = source
        self.value = value
        self.targetValue = targetValue
        self.periodKey = periodKey
        self.achievedAt = achievedAt
        self.goal = goal
        self.activity = activity
    }

    private enum CodingKeys: String, CodingKey {
        case id, source, value, targetValue, periodKey, achievedAt, goal, activity
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        source = (try? container.decodeIfPresent(String.self, forKey: .source)) ?? "auto"
        value = try? container.decodeIfPresent(Double.self, forKey: .value)
        targetValue = try? container.decodeIfPresent(Double.self, forKey: .targetValue)
        periodKey = (try? container.decodeIfPresent(String.self, forKey: .periodKey)) ?? ""
        achievedAt = try Date.fromAPI(try container.decode(String.self, forKey: .achievedAt))
        goal = try container.decode(Goal.self, forKey: .goal)
        activity = try? container.decodeIfPresent(Activity.self, forKey: .activity)
    }
}
