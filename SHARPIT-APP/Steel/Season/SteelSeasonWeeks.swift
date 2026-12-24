import Foundation

/// The season week by week: what was really done, against what the plan asks.
struct SteelSeasonWeeks: Equatable, Sendable {
    struct Week: Identifiable, Equatable, Sendable {
        var start: Date
        /// What the plan asks; nil outside of it.
        var asked: Double?
        /// What was done; nil for a week still to come.
        var done: Double?
        var sessions = 0
        var seconds = 0.0
        var phase: V1PlanPhase?

        var id: Date { start }
    }

    var weeks: [Week]
    /// This week's place; nil when it is not among them.
    var now: Int?

    /// Weeks shown before a plan that has just begun.
    static let before = 8

    init(plan: V1TrainingPlan?, goals: [V1Goal], activities: [V1ActivityListItem], today: Date = .now, calendar: Calendar = .current) {
        func monday(_ date: Date) -> Date { calendar.date(byAdding: .day, value: -SteelSessionReading.weekday(date, calendar), to: calendar.startOfDay(for: date)) ?? date }
        func after(_ date: Date, _ weeks: Int) -> Date { calendar.date(byAdding: .day, value: 7 * weeks, to: date) ?? date }
        let here = monday(today)
        let asked = Dictionary((plan?.weeks ?? []).map { (monday($0.weekStart), $0) }, uniquingKeysWith: { $1 })
        let races = goals.filter { !$0.isReached }.compactMap(\.targetDate).filter { $0 >= here }.map(monday)
        // Back to the last race run, half a year at most: it is where this season comes from.
        let run = goals.filter(\.isReached).compactMap(\.targetDate).filter { $0 < here && $0 >= after(here, -26) }.map(monday)
        let first = min(asked.keys.min() ?? here, after(here, -Self.before), run.max() ?? here), last = max(asked.keys.max() ?? here, races.max() ?? here)
        let done = Dictionary(grouping: activities) { monday($0.date) }
        var found: [Week] = [], start = first
        // Two years at most: past them a week would be thinner than a point.
        while start <= last, found.count < 104 {
            let acts = done[start] ?? []
            found.append(Week(
                start: start, asked: asked[start]?.targetLoad, done: start <= here ? acts.reduce(0) { $0 + Self.load(of: $1) } : nil,
                sessions: acts.count, seconds: acts.reduce(0) { $0 + ($1.duration ?? 0) }, phase: asked[start]?.phase
            ))
            start = after(start, 1)
        }
        weeks = found
        now = found.firstIndex { $0.start == here }
    }

    /// What a session cost. The watch does not always say: it is then read from how hard it felt, on the
    /// server's own scale (an hour at 10 is worth 100), or as an easy one.
    static func load(of activity: V1ActivityListItem) -> Double {
        if let load = activity.load, load > 0 { return load }
        return (activity.duration ?? 0) / 60 * (activity.rpe ?? 5) / 6
    }

    /// The weeks of the plan already lived whole: what was done of what was asked.
    var kept: (sessions: Int, seconds: Double, share: Double?) {
        let lived = weeks.prefix(now ?? 0).filter { $0.asked != nil }, all = weeks.prefix((now ?? -1) + 1).filter { $0.asked != nil }
        let asked = lived.reduce(0) { $0 + ($1.asked ?? 0) }
        return (all.reduce(0) { $0 + $1.sessions }, all.reduce(0) { $0 + $1.seconds }, asked > 0 ? lived.reduce(0) { $0 + ($1.done ?? 0) } / asked : nil)
    }

    /// The phases as runs of weeks.
    var spans: [(phase: V1PlanPhase, weeks: Range<Int>)] {
        weeks.indices.reduce(into: []) { spans, index in
            guard let phase = weeks[index].phase else { return }
            if let last = spans.last, last.phase == phase, last.weeks.upperBound == index { spans[spans.count - 1].weeks = last.weeks.lowerBound..<(index + 1) } else { spans.append((phase, index..<(index + 1))) }
        }
    }
}
