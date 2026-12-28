import SwiftUI

/// « Rattraper ma semaine »: a session missed in the last days opens « Ajuster le planning » with
/// the miss already said, so the coach proposes the rest of the week in one tap. An old miss is
/// history, not something to catch up on, so it offers nothing.
struct PlanCatchUp: Equatable, Sendable {
    /// Past this, a missed session is left alone.
    static let windowDays = 7

    let label: String
    let date: Date

    /// What the coach is told the athlete asks for.
    func focus(now: Date = .now, calendar: Calendar = .current) -> String {
        String(localized: "J'ai raté « \(label) » \(dayText(now: now, calendar: calendar)). ")
            + String(localized: "Réorganise la suite de ma semaine sans surcharge, en gardant les séances clés.")
    }

    /// One miss, once: the session stays missed in the past after the week is reshuffled.
    var id: String { "\(label)|\(Int(date.timeIntervalSince1970))" }

    private static let settledKey = "planCatchUpSettled"

    func markSettled(in defaults: UserDefaults = .standard) {
        var settled = defaults.stringArray(forKey: Self.settledKey) ?? []
        guard !settled.contains(id) else { return }
        settled.append(id)
        defaults.set(Array(settled.suffix(50)), forKey: Self.settledKey)
    }

    private func isSettled(in defaults: UserDefaults) -> Bool {
        defaults.stringArray(forKey: Self.settledKey)?.contains(id) ?? false
    }

    static func offer(
        for entry: PlanEntry,
        now: Date = .now,
        calendar: Calendar = .current,
        defaults: UserDefaults = .standard
    ) -> PlanCatchUp? {
        let missed: PlanCatchUp? = switch entry {
        case .missed(let session):
            PlanCatchUp(label: session.title ?? session.displayType, date: session.date)
        case .brick(let brick) where brick.isMissed:
            PlanCatchUp(label: String(localized: "Brick \(brick.chain)"), date: brick.date)
        default:
            nil
        }
        guard let missed, !missed.isSettled(in: defaults) else { return nil }
        let age = calendar.dateComponents(
            [.day],
            from: calendar.startOfDay(for: missed.date),
            to: calendar.startOfDay(for: now)
        ).day ?? .max
        return (1...windowDays).contains(age) ? missed : nil
    }

    private func dayText(now: Date, calendar: Calendar) -> String {
        if calendar.isDate(date, inSameDayAs: calendar.date(byAdding: .day, value: -1, to: now) ?? now) {
            return "hier"
        }
        return "le " + date.sharpitFormatted(.dateTime.weekday(.wide).day().month(.wide)).lowercased()
    }
}
