import Foundation

/// The year ahead as one line running down the page: what each week asks, and what stands on the way,
/// each at its true date.
struct SteelYear: Equatable, Sendable {
    struct Stop: Identifiable, Equatable, Sendable {
        enum Kind: Equatable, Sendable {
            /// Today, in the phase it falls in; nil without a plan.
            case now(V1PlanPhase?)
            case phase(V1PlanPhase)
            case goal
        }

        var id: String
        var kind: Kind
        var name: String
        var note: String
        /// From 0, today, to 1, the foot of the page.
        var share: Double
    }

    var stops: [Stop]
    /// Week by week. Past the plan nothing is asked yet: the line rests.
    var shape: [SteelSession.Stretch]

    /// What a week without a plan weighs on the line.
    static let rest = 0.3

    init?(plan: V1TrainingPlan?, goals: [V1Goal], now: Date = .now, calendar: Calendar = .current) {
        let today = calendar.startOfDay(for: now)
        let ahead = GoalOrdering.active(goals.filter { goal in !goal.isReached && (goal.targetDate.map { $0 >= today } ?? false) })
        let weeks = (plan?.weeks ?? []).sorted { $0.weekStart < $1.weekStart }.filter { Self.end(of: $0, calendar) > today }
        guard let last = [ahead.last?.targetDate, weeks.last.map { Self.end(of: $0, calendar) }].compactMap(\.self).max() else { return nil }
        let length = max(7 * 86_400, last.timeIntervalSince(today))
        func share(_ date: Date) -> Double { min(1, max(0, date.timeIntervalSince(today) / length)) }

        let current = weeks.first.flatMap { $0.weekStart <= now ? $0.phase : nil }
        var stops = [Stop(
            id: "now", kind: .now(current), name: current?.label ?? String(localized: "Aujourd’hui"),
            note: current == nil ? "" : String(localized: "Aujourd’hui").lowercasedFirst, share: 0
        )]
        var phase = current
        for week in weeks where week.phase != phase {
            phase = week.phase
            // The race itself is its own stop.
            guard week.phase != .race else { continue }
            stops.append(Stop(id: "phase-\(week.id)", kind: .phase(week.phase), name: week.phase.label, note: SteelSeasonWords.day(week.weekStart, now: now), share: share(week.weekStart)))
        }
        for goal in ahead {
            let day = goal.targetDate ?? today
            let aim = RaceTime.targetSeconds(from: goal.targetPerformance).map(SteelSeasonWords.time)
            stops.append(Stop(id: goal.id, kind: .goal, name: goal.title, note: [SteelSeasonWords.day(day, now: now), aim].compactMap(\.self).joined(separator: ", "), share: share(day)))
        }
        self.stops = stops.enumerated().sorted { ($0.element.share, $0.offset) < ($1.element.share, $1.offset) }.map(\.element)

        let top = weeks.map(\.targetLoad).max() ?? 0
        var shape: [SteelSession.Stretch] = []
        var reached = today
        for week in weeks where top > 0 {
            if week.weekStart > reached { shape.append(.init(seconds: week.weekStart.timeIntervalSince(reached), effort: Self.rest)) }
            let end = Self.end(of: week, calendar)
            shape.append(.init(seconds: end.timeIntervalSince(max(reached, week.weekStart)), effort: Self.rest + week.targetLoad / top * (1 - Self.rest)))
            reached = end
        }
        if last > reached { shape.append(.init(seconds: last.timeIntervalSince(reached), effort: Self.rest)) }
        self.shape = shape
    }

    private static func end(of week: V1PlanWeek, _ calendar: Calendar) -> Date {
        calendar.date(byAdding: .day, value: 7, to: week.weekStart) ?? week.weekStart
    }

    /// Where each name stands, so that two close dates are never written one over the other: as near its
    /// date as the names around it allow.
    static func places(of shares: [Double], height: Double, gap: Double) -> [Double] {
        var places = shares.map { $0 * height }
        for index in places.indices.dropFirst() { places[index] = max(places[index], places[index - 1] + gap) }
        guard let foot = places.last, foot > height else { return places }
        places[places.count - 1] = height
        for index in places.indices.dropLast().reversed() { places[index] = min(places[index], places[index + 1] - gap) }
        return places
    }
}

/// One stretch of the plan, as its page shows it.
struct SteelPhase: Equatable, Sendable {
    var phase: V1PlanPhase
    var weeks: [V1PlanWeek]
    /// The week under way among them; nil before and after the phase.
    var current: Int?

    var end: Date { weeks.last.map { $0.weekStart.addingTimeInterval(6.5 * 86_400) } ?? .now }

    /// The phases in the order they come; a phase met twice is two of them.
    static func all(of plan: V1TrainingPlan, now: Date = .now, calendar: Calendar = .current) -> [SteelPhase] {
        var found: [SteelPhase] = []
        for week in plan.weeks.sorted(by: { $0.weekStart < $1.weekStart }) {
            if found.last?.phase != week.phase { found.append(.init(phase: week.phase, weeks: [])) }
            let end = calendar.date(byAdding: .day, value: 7, to: week.weekStart) ?? week.weekStart
            if week.weekStart <= now, now < end { found[found.count - 1].current = found[found.count - 1].weeks.count }
            found[found.count - 1].weeks.append(week)
        }
        return found
    }
}

/// The latest of the athlete's best marks.
struct SteelLastRecord: Equatable, Sendable {
    var text: String
    var date: Date

    init?(_ records: V1Records?) {
        guard let records else { return nil }
        let runs = records.runBests.compactMap { best in best.entries.first.map { (text: "\(best.label), \($0.displayValue)", date: $0.date) } }
        let watts = records.powerCurve.map { (text: "\($0.label), \(RecordsReadout.watts($0.watts))", date: $0.date) }
        let others = RecordSport.allCases.flatMap { records.categories(for: $0) }.compactMap { kind in kind.entries.first.map { (text: $0.displayValue, date: $0.date) } }
        // A distance or a power names itself; the other marks only speak when there is nothing else.
        guard let last = (runs + watts).max(by: { $0.date < $1.date }) ?? others.max(by: { $0.date < $1.date }) else { return nil }
        (text, date) = last
    }
}

nonisolated enum SteelSeasonWords {
    /// « 25 avril », with its year once it could be mistaken for another.
    static func day(_ date: Date, now: Date = .now) -> String {
        let isFar = abs(date.timeIntervalSince(now)) > 330 * 86_400
        let format = Date.FormatStyle.dateTime.day().month(.wide).locale(AppLanguage.locale)
        let words = date.formatted(isFar ? format.year() : format)
        // French names the first of a month by its rank; the system writes « 1 mars ».
        return AppLanguage.current == .french && words.hasPrefix("1 ") ? "1er" + words.dropFirst() : words
    }

    /// « 5 h 58 » for a long race; « 46:21 » where a second counts.
    static func time(_ seconds: Double) -> String {
        seconds < 7_200 ? RaceTime.clock(seconds) : SteelWords.duration(Int((seconds / 60).rounded()))
    }

    /// « 43 min », « 1:21 » : what stands between two times.
    static func gap(_ seconds: Double) -> String {
        let size = abs(seconds)
        return size < 600 ? RaceTime.clock(size) : SteelWords.duration(Int((size / 60).rounded()))
    }

    /// « dans 123 jours », « demain », « aujourd’hui ».
    static func countdown(_ days: Int) -> String {
        switch days {
        case ..<0: String(localized: "passée")
        case 0: String(localized: "Aujourd’hui").lowercasedFirst
        case 1: String(localized: "Demain").lowercasedFirst
        default: String(localized: "dans \(days) jours")
        }
    }

    static func kilometres(_ metres: Int) -> String {
        "\((Double(metres) / 1_000).formatted(.number.precision(.fractionLength(0...1)).locale(AppLanguage.locale))) km"
    }
}
