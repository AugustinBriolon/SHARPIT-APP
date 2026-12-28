import SwiftUI

extension V1ActivityGoal {
    /// The link as the session page shows it before the server answers — which marks a race
    /// reached once its day has come and a session is linked to it.
    init(goal: V1Goal) {
        self.init(
            id: goal.id,
            title: goal.title,
            raceFormat: goal.raceFormat,
            targetPerformance: goal.targetPerformance,
            targetDate: goal.targetDate?.toAPI,
            achieved: goal.achieved || (goal.kind == .race && goal.isRaceDayReached)
        )
    }
}

enum ActivityGoalCandidates {
    /// The races a session can be linked to, the one nearest its day first; undated ones last.
    /// A race already run before the session cannot be what it was raced for: it is left out,
    /// unless it is the one linked now, which must stay there to be seen and changed.
    static func ordered(_ goals: [V1Goal], around date: Date, linked: String? = nil, calendar: Calendar = .current) -> [V1Goal] {
        let day = calendar.startOfDay(for: date)
        return goals
            .filter { $0.kind == .race }
            .filter { goal in goal.id == linked || goal.targetDate.map { $0 >= day } ?? true }
            .sorted { lhs, rhs in
                switch (lhs.targetDate, rhs.targetDate) {
                case let (l?, r?): abs(l.timeIntervalSince(date)) < abs(r.timeIntervalSince(date))
                case (.some, nil): true
                case (nil, .some): false
                case (nil, nil): lhs.title < rhs.title
                }
            }
    }
}
