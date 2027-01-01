import Foundation

/// What a year of steps says of the athlete (`docs/adr/0125`): their usual day, what makes them walk, their months.
nonisolated struct SteelWalk {
    struct Day: Equatable {
        let date: Date
        let steps: Double
    }

    /// What was done that day, the one that makes the most steps first.
    enum Kind: CaseIterable {
        case hike, run, rest, strength, swim, other, bike

        init(_ sports: [V1ActivityType]) {
            self = sports.isEmpty ? .rest
                : sports.contains(.hike) ? .hike
                : sports.contains(.run) || sports.contains(.triathlon) ? .run
                : sports.contains(.bike) ? .bike
                : sports.contains(.swim) ? .swim
                : sports.contains(.strength) ? .strength : .other
        }

        var emoji: String {
            switch self {
            case .hike: "🥾"
            case .run: "🏃"
            case .rest: "🛋️"
            case .strength: "🏋️"
            case .swim: "🏊"
            case .other: "✨"
            case .bike: "🚴"
            }
        }

        var name: String {
            switch self {
            case .hike: String(localized: "Randonnée")
            case .run: String(localized: "Course")
            case .rest: String(localized: "Repos")
            case .strength: String(localized: "Musculation")
            case .swim: String(localized: "Natation")
            case .other: String(localized: "Autre sport")
            case .bike: String(localized: "Vélo")
            }
        }
    }

    struct Habit: Identifiable, Equatable {
        let kind: Kind
        let days: Int
        let steps: Double
        var id: Kind { kind }
    }

    struct Month: Identifiable, Equatable {
        let start: Date
        let steps: Double
        var id: Date { start }
    }

    /// Oldest first, today last when it is known.
    let days: [Day]
    private let today: Date
    private let calendar: Calendar

    /// A watch left in a drawer counts a few dozen steps: those days are no walk of the athlete's.
    init(_ points: [CorpsPoint], now: Date = .now, calendar: Calendar = .current) {
        let today = calendar.startOfDay(for: now)
        (self.today, self.calendar) = (today, calendar)
        days = points.map { Day(date: calendar.startOfDay(for: $0.date), steps: $0.value) }.filter { $0.steps >= 500 || $0.date == today }.sorted { $0.date < $1.date }
    }

    /// Today is still being walked: no mean counts it.
    private var past: [Day] { days.filter { $0.date < today } }

    var now: Double? { days.last { $0.date == today }?.steps }

    private static func mean(_ values: [Double]) -> Double? { values.isEmpty ? nil : values.reduce(0, +) / Double(values.count) }

    /// The same day of the week, over the year; nil under eight of them.
    var usualToday: Double? {
        let weekday = calendar.component(.weekday, from: today), same = past.filter { calendar.component(.weekday, from: $0.date) == weekday }
        return same.count < 8 ? nil : Self.mean(same.map(\.steps))
    }

    /// The last seven days, nil where nothing was read.
    var week: [(date: Date, steps: Double?)] {
        (0..<7).reversed().compactMap { back in
            calendar.date(byAdding: .day, value: -back, to: today).map { day in (day, days.last { $0.date == day }?.steps) }
        }
    }

    /// The mean of each kind of day, over five of them at least, the most walked first.
    func habits(sports: [Date: [V1ActivityType]]) -> [Habit] {
        let first = sports.keys.min() ?? today
        return Dictionary(grouping: past.filter { $0.date >= first }) { Kind(sports[$0.date] ?? []) }
            .compactMap { kind, days in days.count < 5 ? nil : Self.mean(days.map(\.steps)).map { Habit(kind: kind, days: days.count, steps: $0) } }
            .sorted { $0.steps > $1.steps }
    }

    /// The last twelve months that hold ten days at least.
    var months: [Month] {
        Dictionary(grouping: past) { calendar.dateInterval(of: .month, for: $0.date)?.start ?? $0.date }
            .compactMap { start, days in days.count < 10 ? nil : Self.mean(days.map(\.steps)).map { Month(start: start, steps: $0) } }
            .sorted { $0.start < $1.start }.suffix(12)
    }

    /// The month that stands out, by a tenth over the next one at least.
    var greatest: Month? {
        let ranked = months.sorted { $0.steps > $1.steps }
        return ranked.count > 2 && ranked[0].steps >= ranked[1].steps * 1.1 ? ranked[0] : nil
    }

    /// How much more is walked at the weekend, in tens of percent; nil when it is not a tenth.
    var weekend: Int? {
        let ends = past.filter { calendar.isDateInWeekend($0.date) }.map(\.steps), others = past.filter { !calendar.isDateInWeekend($0.date) }.map(\.steps)
        guard ends.count >= 8, others.count >= 20, let end = Self.mean(ends), let other = Self.mean(others), other > 0 else { return nil }
        let gap = Int(((end / other - 1) * 10).rounded()) * 10
        return gap == 0 ? nil : gap
    }

    var records: [Day] { Array(past.sorted { $0.steps > $1.steps }.prefix(3)) }

    /// How many steps a print stands for, so that a great day still fits: a thousand, then two, then five.
    static func stride(_ most: Double) -> Double { most <= 16_000 ? 1_000 : most <= 32_000 ? 2_000 : 5_000 }

    /// « 7 200 ».
    static func said(_ steps: Double, to round: Double = 100) -> String { Int((steps / round).rounded() * round).formatted(.number.locale(AppLanguage.locale)) }
}
