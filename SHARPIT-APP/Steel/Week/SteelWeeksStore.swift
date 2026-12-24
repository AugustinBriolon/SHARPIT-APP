import Foundation
import Observation

/// Nine weeks at a glance: what was asked and what was done, in time and in load. One read of the
/// range rather than a read a week.
@Observable
final class SteelWeeksStore {
    /// From seven weeks ago to next week.
    static let offsets = Array(-7...1)

    /// The nine weeks drawn around one: the usual ones, or as many that end or begin on it.
    static func offsets(around shown: Int) -> [Int] {
        shown < -7 ? Array(shown...shown + 8) : shown > 1 ? Array(shown - 8...shown) : offsets
    }

    private(set) var totals: [Int: PlanWeekTotals] = [:]

    private let sessions: any PlannedSessionServing
    private let activities: any ActivityServing
    private let tokenProvider: () async throws -> String

    init(
        sessions: any PlannedSessionServing, activities: any ActivityServing,
        tokenProvider: @escaping () async throws -> String
    ) {
        self.sessions = sessions
        self.activities = activities
        self.tokenProvider = tokenProvider
    }

    /// Reads the weeks around the one shown, unless they are known.
    func show(_ shown: Int, weekStart: @MainActor (Int) -> Date) async {
        let offsets = Self.offsets(around: shown)
        if !totals.isEmpty, offsets.contains(where: { totals[$0] == nil }) { await load(offsets, weekStart: weekStart) }
    }

    func load(_ offsets: [Int] = SteelWeeksStore.offsets, weekStart: @MainActor (Int) -> Date, calendar: Calendar = .current) async {
        guard let first = offsets.first, let last = offsets.last,
              let end = calendar.date(byAdding: .day, value: 7, to: weekStart(last)),
              let lastDay = calendar.date(byAdding: .day, value: 6, to: weekStart(last)),
              let token = try? await tokenProvider()
        else { return }
        let start = weekStart(first)
        async let asked = try? sessions.plannedSessions(from: start, to: lastDay, token: token)
        async let done = try? activities.activities(from: start, to: end, token: token)
        guard let planned = await asked else { return }
        let recorded = await done ?? []
        // The weeks looked at farther away stay known.
        var read = totals
        for offset in offsets {
            let monday = weekStart(offset)
            guard let next = calendar.date(byAdding: .day, value: 7, to: monday) else { continue }
            let week = monday..<next
            read[offset] = PlanWeekTotals(PlanEntryBuilder.entries(
                planned: planned.filter { week.contains($0.date) },
                activities: recorded.filter { week.contains($0.date) },
                calendar: calendar
            ))
        }
        totals = read
    }
}
