import SwiftUI

// What a session page gives back on opening (the athlete's call, 2026-11-29): the records it set,
// how it compares with the last session of its sport, a burst of confetti the first time a fresh
// record is seen.

/// A record this session holds: the category's name, and when it was set.
nonisolated struct ActivityRecordWin: Equatable, Sendable {
    let label: String
    let date: Date
}

nonisolated enum ActivityWinsReadout {
    /// The categories where this session stands first, as the server ranked them.
    static func records(of activityId: String, in records: V1Records?) -> [ActivityRecordWin] {
        guard let records else { return [] }
        let categories = records.prs.run + records.prs.bike + records.prs.swim
        return categories.compactMap { category in
            category.entries.first { $0.rank == 1 && $0.activityId == activityId }
                .map { ActivityRecordWin(label: category.label, date: $0.date) }
        }
    }

    /// Worth a burst only while fresh: a record seen weeks later is still said, not celebrated.
    static func isFresh(_ wins: [ActivityRecordWin], now: Date = .now) -> Bool {
        wins.contains { now.timeIntervalSince($0.date) < 14 * 86_400 }
    }

    /// The exercises of this session that reach their best load ever: a tie counts, since the
    /// library's best already holds this session once it is saved.
    /// shortcut: a tie with an older best reads as a record too; the server keeps no date per best.
    static func strengthRecords(_ sets: [V1ActivityStrengthSet], best: (String) -> (weightKg: Double, sessions: Int)?) -> Set<String> {
        var top: [String: Double] = [:]
        for set in sets {
            guard let weight = set.weightKg, weight > 0 else { continue }
            top[set.exercise] = max(top[set.exercise] ?? 0, weight)
        }
        return Set(top.compactMap { name, weight in
            guard let known = best(name), known.sessions > 1, weight >= known.weightKg else { return nil }
            return name
        })
    }
}

/// Which records were already celebrated on this iPhone: the burst falls the first time only.
enum ActivityCelebrations {
    private static let key = "celebratedRecordActivityIds"

    /// True the first time it is asked for `id`; remembers the answer. The oldest are forgotten first.
    static func claim(_ id: String, defaults: UserDefaults = .standard) -> Bool {
        let seen = defaults.stringArray(forKey: key) ?? []
        guard !seen.contains(id) else { return false }
        defaults.set(Array((seen + [id]).suffix(200)), forKey: key)
        return true
    }
}
