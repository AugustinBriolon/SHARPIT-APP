import Foundation

/// The season as its line shows it: what each week held or asks, and what stands on the way, each at its
/// true date, behind as well as ahead.
struct SteelYear: Equatable, Sendable {
    struct Stop: Identifiable, Equatable, Sendable {
        enum Kind: Equatable, Sendable {
            /// Today, in the phase it falls in; nil without a plan.
            case now(V1PlanPhase?)
            case phase(V1PlanPhase)
            case goal(isRun: Bool)
        }

        var id: String
        var kind: Kind
        var name: String
        /// Its date, beside the name.
        var note = ""
        /// What is known of it, under the name, a line each.
        var under: [String] = []
        /// From 0, the season's first week, to 1, the end of its last.
        var share: Double
    }

    var season: SteelSeasonWeeks
    var stops: [Stop]

    /// Nil when nothing stands ahead: a season is on its way somewhere. `short` is what the athlete's week
    /// cannot hold of one of the races.
    init?(season: SteelSeasonWeeks, goals: [V1Goal], short: (goal: String, words: String)? = nil, now: Date = .now, calendar: Calendar = .current) {
        guard let first = season.weeks.first?.start, let last = season.weeks.last, let here = season.now else { return nil }
        let today = calendar.startOfDay(for: now), end = calendar.date(byAdding: .day, value: 7, to: last.start) ?? last.start
        func share(_ date: Date) -> Double { min(1, max(0, date.timeIntervalSince(first) / max(1, end.timeIntervalSince(first)))) }
        let dated = goals.compactMap { goal in goal.targetDate.map { (goal: goal, day: $0) } }.filter { $0.day >= first && $0.day < end }
        let ahead = dated.filter { !$0.goal.isReached && $0.day >= today }, behind = dated.filter { $0.goal.isReached }
        guard !ahead.isEmpty || season.weeks[here...].contains(where: { $0.asked != nil }) else { return nil }

        var stops = season.spans.filter { $0.phase != .race }.map { span in
            Stop(id: "phase-\(span.weeks.lowerBound)", kind: .phase(span.phase), name: span.phase.label, note: SteelSeasonWords.day(season.weeks[span.weeks.lowerBound].start, now: now), share: share(season.weeks[span.weeks.lowerBound].start))
        }
        stops.append(Stop(id: "now", kind: .now(season.weeks[here].phase), name: String(localized: "Aujourd’hui"), under: [Self.load(of: season.weeks[here])].compactMap(\.self), share: share(now)))
        for (goal, day) in behind {
            stops.append(Stop(id: goal.id, kind: .goal(isRun: true), name: goal.title, note: SteelSeasonWords.day(day, now: now), under: [goal.result?.durationSec.map(SteelSeasonWords.time)].compactMap(\.self), share: share(day)))
        }
        for (goal, day) in ahead {
            stops.append(Stop(id: goal.id, kind: .goal(isRun: false), name: goal.title, note: SteelSeasonWords.day(day, now: now), under: [SteelSeasonWords.forecast(goal), short?.goal == goal.id ? short?.words : nil].compactMap(\.self), share: share(day)))
        }
        self.season = season
        self.stops = stops.enumerated().sorted { ($0.element.share, $0.offset) < ($1.element.share, $1.offset) }.map(\.element)
    }

    /// « 122 faits sur 295 », « 306 prévus »; nil for a week that held and asks nothing.
    static func load(of week: SteelSeasonWeeks.Week) -> String? {
        switch (week.done.map { Int($0.rounded()) }, week.asked.map { Int($0.rounded()) }) {
        case (let done?, let asked?): String(localized: "\(done) sur \(asked) de charge")
        case (let done?, nil): done > 0 ? String(localized: "\(done) de charge") : nil
        case (nil, let asked?): String(localized: "\(asked) de charge prévue")
        case (nil, nil): nil
        }
    }

    /// Where each name stands, so that two close dates are never written one over the other: as near its
    /// date as the names around it allow. `rooms` is what each one takes under its name.
    static func places(of shares: [Double], height: Double, gap: Double, rooms: [Double]? = nil) -> [Double] {
        let steps = shares.indices.map { gap + (rooms?[$0] ?? 0) }
        var places = shares.map { $0 * height }
        for index in places.indices.dropFirst() { places[index] = max(places[index], places[index - 1] + steps[index - 1]) }
        guard let foot = places.last, foot > height else { return places }
        places[places.count - 1] = height
        for index in places.indices.dropLast().reversed() { places[index] = min(places[index], places[index + 1] - steps[index]) }
        return places
    }
}

extension SteelYear.Stop {
    /// What it opens; nil where there is no plan to open yet.
    var leaf: SteelSeasonLeaf? {
        switch kind {
        case .now(let phase): phase.map(SteelSeasonLeaf.phase)
        case .phase(let phase): .phase(phase)
        case .goal: .goal(id)
        }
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

    /// « Prévu en 5 h 38, objectif 5 h 30 » : the time foreseen for a race ahead, against the one aimed at.
    static func forecast(_ goal: V1Goal) -> String? {
        let foreseen = goal.projection.map { time($0.finishSec) }
        let aim = (goal.projection?.targetSec ?? RaceTime.targetSeconds(from: goal.targetPerformance)).map(time)
        return switch (foreseen, aim) {
        case (let foreseen?, let aim?): String(localized: "Prévu en \(foreseen), objectif \(aim)")
        case (let foreseen?, nil): String(localized: "Prévu en \(foreseen)")
        case (nil, let aim?): String(localized: "Objectif \(aim)")
        case (nil, nil): nil
        }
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
