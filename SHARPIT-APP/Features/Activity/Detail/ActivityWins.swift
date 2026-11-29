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

    /// « 🏆 Record · Plus longue sortie », « 🏆 2 records ».
    static func recordPill(_ wins: [ActivityRecordWin]) -> String? {
        switch wins.count {
        case 0: nil
        case 1: String(localized: "🏆 Record · \(wins[0].label)")
        default: String(localized: "🏆 \(wins.count) records")
        }
    }

    /// Worth a burst only while fresh: a record seen weeks later is still said, not celebrated.
    static func isFresh(_ wins: [ActivityRecordWin], now: Date = .now) -> Bool {
        wins.contains { now.timeIntervalSince($0.date) < 14 * 86_400 }
    }

    /// How the session compares with the last one of its sport, better first.
    struct Progress: Equatable {
        let text: String
        let isBetter: Bool
    }

    static func progress(
        type: V1ActivityType,
        duration: Double?,
        distanceM: Double?,
        volumeKg: Double?,
        previous: V1ActivityListItem?
    ) -> Progress? {
        guard let previous else { return nil }
        let day = previous.date.formatted(.dateTime.day().month(.abbreviated).locale(AppLanguage.locale))
        switch type {
        case .run, .hike, .swim:
            let per = type == .swim ? 100.0 : 1_000.0
            guard let now = paceOf(duration, distanceM, per: per), let before = paceOf(previous.duration, previous.distanceM, per: per)
            else { return nil }
            let gained = Int((before - now).rounded())
            guard abs(gained) >= 2 else { return nil }
            let unit = type == .swim ? "s/100 m" : "s/km"
            return gained > 0
                ? Progress(text: String(localized: "↑ \(gained) \(unit) plus vite que le \(day)"), isBetter: true)
                : Progress(text: String(localized: "\(-gained) \(unit) plus lent que le \(day)"), isBetter: false)
        case .bike:
            guard let now = speedOf(duration, distanceM), let before = speedOf(previous.duration, previous.distanceM) else { return nil }
            let gained = now - before
            guard abs(gained) >= 0.3 else { return nil }
            let figure = abs(gained).formatted(.number.precision(.fractionLength(1)).locale(AppLanguage.locale))
            return gained > 0
                ? Progress(text: String(localized: "↑ +\(figure) km/h vs le \(day)"), isBetter: true)
                : Progress(text: String(localized: "−\(figure) km/h vs le \(day)"), isBetter: false)
        case .strength:
            guard let volumeKg, let before = previous.strengthVolumeKg, before > 0 else { return nil }
            let change = Int(((volumeKg - before) / before * 100).rounded())
            guard abs(change) >= 3 else { return nil }
            return change > 0
                ? Progress(text: String(localized: "↑ +\(change) % de volume vs le \(day)"), isBetter: true)
                : Progress(text: String(localized: "\(change) % de volume vs le \(day)"), isBetter: false)
        default:
            return nil
        }
    }

    /// The last session of the same sport before this one, from the list kept on the iPhone.
    static func previous(of id: String, type: V1ActivityType, date: Date, in list: [V1ActivityListItem]) -> V1ActivityListItem? {
        list.filter { $0.id != id && $0.type == type && $0.date < date }.max { $0.date < $1.date }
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

    private static func paceOf(_ duration: Double?, _ distance: Double?, per: Double) -> Double? {
        guard let duration, let distance, duration > 0, distance > 0 else { return nil }
        return duration / (distance / per)
    }

    private static func speedOf(_ duration: Double?, _ distance: Double?) -> Double? {
        guard let duration, let distance, duration > 0, distance > 0 else { return nil }
        return distance / 1_000 / (duration / 3_600)
    }
}

/// The confetti a fresh record earns, once per session on this iPhone.
@MainActor
enum ActivityCelebrations {
    private static let key = "celebratedRecordActivityIds"

    /// True the first time it is asked for `id`; remembers the answer.
    static func claim(_ id: String, defaults: UserDefaults = .standard) -> Bool {
        var seen = Set(defaults.stringArray(forKey: key) ?? [])
        guard !seen.contains(id) else { return false }
        seen.insert(id)
        defaults.set(Array(seen.suffix(200)), forKey: key)
        return true
    }
}
