import Foundation

/// Where the athlete usually stands, read from their own past: never a norm, never a judgement.
nonisolated enum SteelUsual {
    /// The mean and its everyday swing; nil under five values. `floor` is the least swing worth drawing.
    static func range(_ values: [Double], floor: Double) -> ClosedRange<Double>? {
        guard values.count > 4 else { return nil }
        let mean = values.reduce(0, +) / Double(values.count)
        let swing = (values.map { ($0 - mean) * ($0 - mean) }.reduce(0, +) / Double(values.count)).squareRoot()
        let half = max(swing * 0.9, floor)
        return (mean - half)...(mean + half)
    }

    /// The same, sliding along the values: what was usual around each of them.
    static func lane(_ values: [Double?], span: Int, floor: Double) -> [ClosedRange<Double>?] {
        let known = values.indices.map { index in
            range(values[max(0, index - span)...min(values.count - 1, index + 2)].compactMap(\.self), floor: floor)
        }
        // The first ones have no past yet: they borrow the nearest.
        guard let first = known.first(where: { $0 != nil }) else { return known }
        let start = known.firstIndex { $0 != nil } ?? 0
        return known.enumerated().map { $0 < start ? first : $1 }
    }
}

/// One of the four measures through time.
nonisolated struct SteelFactor: Equatable, Sendable {
    /// Oldest first, nil where nothing was measured.
    var values: [Double?]
    var usual: [ClosedRange<Double>?]
    /// The dates written under the curve, from 0 to 1 along it.
    var axis: [Tick]

    struct Tick: Equatable, Sendable {
        var name: String
        var at: Double
    }

    /// Days one by one, holes kept, ending on the last one measured.
    init?(days points: [CorpsPoint], last count: Int, floor: Double, calendar: Calendar = .current, now: Date = .now) {
        let days = Dictionary(points.map { (calendar.startOfDay(for: $0.date), $0.value) }, uniquingKeysWith: { $1 })
        guard let end = days.keys.max(), let oldest = days.keys.min() else { return nil }
        let length = min(count, (calendar.dateComponents([.day], from: oldest, to: end).day ?? 0) + 1)
        guard length > 2, let start = calendar.date(byAdding: .day, value: 1 - length, to: end) else { return nil }
        let dates = (0..<length).compactMap { calendar.date(byAdding: .day, value: $0, to: start) }
        values = dates.map { days[$0] }
        usual = SteelUsual.lane(values, span: 21, floor: floor)
        axis = Self.ticks(dates, now: now, calendar: calendar)
    }

    /// A level through one day, slot by slot from midnight, the hours under it.
    init?(day slots: [Int?]) {
        guard slots.compactMap(\.self).count > 1 else { return nil }
        values = slots.map { $0.map(Double.init) }
        usual = slots.map { _ in nil }
        axis = [0.0, 6, 12, 18].map { Tick(name: SteelWords.clock($0), at: $0 / 24) }
    }

    // MARK: - Where a value stands once drawn

    /// The least and the most drawn; nil for what makes no line.
    var ends: ClosedRange<Double>? {
        let known = values.compactMap(\.self), lanes = usual.compactMap(\.self)
        guard values.count > 1, let low = (known + lanes.map(\.lowerBound)).min(), let high = (known + lanes.map(\.upperBound)).max(), high > low else { return nil }
        return low...high
    }

    func x(_ index: Int, width: CGFloat) -> CGFloat { 6 + (width - 12) * CGFloat(index) / CGFloat(values.count - 1) }

    static func y(_ value: Double, in ends: ClosedRange<Double>, height: CGFloat) -> CGFloat {
        6 + (height - 12) * CGFloat(1 - (value - ends.lowerBound) / (ends.upperBound - ends.lowerBound))
    }

    func point(at index: Int, in size: CGSize) -> CGPoint? {
        guard let ends, values.indices.contains(index), let value = values[index] else { return nil }
        return CGPoint(x: x(index, width: size.width), y: Self.y(value, in: ends, height: size.height))
    }

    /// The value measured nearest a finger: over a hole, or past the last one, it rests on the closest.
    func nearest(to finger: CGFloat, width: CGFloat) -> Int? {
        guard values.count > 1 else { return nil }
        return values.indices.filter { values[$0] != nil }.min { abs(x($0, width: width) - finger) < abs(x($1, width: width) - finger) }
    }

    /// Weeks, each the mean of its days.
    init?(weeks points: [CorpsPoint], last count: Int, floor: Double, calendar: Calendar = .current) {
        let weeks = Dictionary(grouping: points) { calendar.dateInterval(of: .weekOfYear, for: $0.date)?.start ?? $0.date }
            .mapValues { $0.reduce(0) { $0 + $1.value } / Double($0.count) }
        guard let end = weeks.keys.max(), let oldest = weeks.keys.min() else { return nil }
        let length = min(count, (calendar.dateComponents([.weekOfYear], from: oldest, to: end).weekOfYear ?? 0) + 1)
        guard length > 2 else { return nil }
        let dates = (0..<length).compactMap { calendar.date(byAdding: .weekOfYear, value: $0 - length + 1, to: end) }
        values = dates.map { weeks[$0] }
        usual = SteelUsual.lane(values, span: 8, floor: floor)
        axis = Self.months(dates, calendar: calendar)
    }

    /// Values already added up by the server, under their own names.
    init?(named points: [(name: String, value: Double)], floor: Double) {
        guard points.count > 2 else { return nil }
        values = points.map(\.value)
        usual = SteelUsual.lane(values, span: 8, floor: floor)
        axis = [.init(name: points[0].name, at: 0), .init(name: points[points.count - 1].name, at: 1)]
    }

    private static func ticks(_ dates: [Date], now: Date, calendar: Calendar) -> [Tick] {
        let last = dates.count - 1
        return [0, last / 3, last * 2 / 3, last].reduce(into: [Tick]()) { ticks, index in
            let isToday = calendar.isDate(dates[index], inSameDayAs: now)
            let name = isToday ? String(localized: "auj.") : SteelBodyWords.shortDay(dates[index])
            if ticks.last?.name != name { ticks.append(.init(name: name, at: Double(index) / Double(last))) }
        }
    }

    /// Every other month, where it starts.
    private static func months(_ dates: [Date], calendar: Calendar) -> [Tick] {
        let starts = dates.indices.filter { index in
            index == 0 || calendar.component(.month, from: dates[index]) != calendar.component(.month, from: dates[index - 1])
        }
        let step = starts.count > 4 ? 2 : 1
        return starts.enumerated().filter { $0.offset.isMultiple(of: step) }.map { _, index in
            Tick(name: dates[index].formatted(.dateTime.month(.abbreviated).locale(AppLanguage.locale)), at: Double(index) / Double(dates.count - 1))
        }
    }
}

/// The page's first sentence: what weighs on the body this morning.
nonisolated struct SteelBodySentence: Equatable, Sendable {
    var lead: String
    var word: String

    init(_ recovery: V1RecoveryResponse?) {
        guard let recovery, let score = recovery.readinessScore else {
            (lead, word) = (String(localized: "Je n’ai pas encore lu"), String(localized: "ta récupération."))
            return
        }
        let weakest = recovery.dimensions.filter { $0.score != nil }.min { ($0.score ?? 0) < ($1.score ?? 0) }
        guard score < 70 else {
            (lead, word) = (String(localized: "Ton corps a"), String(localized: "bien récupéré."))
            return
        }
        guard let weakest, let value = weakest.score, value < 60 else {
            (lead, word) = (String(localized: "Ton corps"), String(localized: "récupère encore."))
            return
        }
        word = String(localized: "ta récupération.")
        lead = switch weakest.key {
        case "sleep": String(localized: "Ta nuit a pesé sur")
        case "autonomic": String(localized: "Ton système nerveux freine")
        case "loadContext": String(localized: "Ta charge pèse sur")
        default: String(localized: "Ton ressenti pèse sur")
        }
    }
}

/// How the fitness has moved over four weeks.
nonisolated enum SteelFitness {
    static func word(_ points: [Double]) -> String? {
        guard let last = points.last, points.count > 7 else { return nil }
        let before = points[max(0, points.count - 29)]
        guard before > 0 else { return nil }
        return switch (last - before) / before {
        case ..<(-0.2): String(localized: "baisse.")
        case ..<(-0.05): String(localized: "baisse doucement.")
        case ...0.05: String(localized: "tient.")
        case ...0.2: String(localized: "monte doucement.")
        default: String(localized: "monte.")
        }
    }
}

/// The night's course, laid from bed to wake.
nonisolated struct SteelNightCourse: Equatable, Sendable {
    enum Depth: Int, CaseIterable, Sendable { case awake, light, rem, deep }

    struct Stretch: Equatable, Sendable {
        var depth: Depth
        /// From 0 to 1 along the night.
        var from: Double
        var to: Double
    }

    var stretches: [Stretch]
    var start: Date
    var end: Date
    /// Drawn from the night's totals: the watch's own course has not reached Apple Health.
    var isEstimate: Bool

    init?(_ samples: [HealthSleepSample], isEstimate: Bool) {
        let read = samples.sorted { $0.start < $1.start }.compactMap { sample in Depth(sample.stage).map { ($0, sample) } }
        guard let first = read.first?.1.start, let last = read.map(\.1.end).max(), last > first else { return nil }
        let span = last.timeIntervalSince(first)
        stretches = read.reduce(into: []) { stretches, next in
            let (from, to) = (next.1.start.timeIntervalSince(first) / span, next.1.end.timeIntervalSince(first) / span)
            if stretches.last?.depth == next.0 { stretches[stretches.count - 1].to = to } else { stretches.append(.init(depth: next.0, from: from, to: to)) }
        }
        (start, end, self.isEstimate) = (first, last, isEstimate)
    }
}

nonisolated extension SteelNightCourse {
    /// The times woken: the stretches awake between two of sleep, a minute or more. A drawn course knows none.
    var wakings: Int? {
        guard !isEstimate else { return nil }
        let minutes = end.timeIntervalSince(start) / 60
        return stretches.dropFirst().dropLast().count { $0.depth == .awake && ($0.to - $0.from) * minutes >= 1 }
    }
}

/// The night in figures: how long in bed, how much of it asleep, and the share of each depth.
nonisolated enum SteelNightFigures {
    /// From the bedtime to the waking, across midnight.
    static func inBed(_ sleep: V1SleepResponse) -> Double? {
        guard let bed = sleep.bedtimeMin, let wake = sleep.wakeMin else { return nil }
        let span = (wake - bed).truncatingRemainder(dividingBy: 1_440)
        return span < 0 ? span + 1_440 : span
    }

    static func facts(_ sleep: V1SleepResponse, wakings: Int?) -> [(value: String, name: String)] {
        var facts: [(value: String, name: String)] = []
        if let bed = inBed(sleep), bed > 0 {
            facts.append((SteelBodyWords.minutes(bed), String(localized: "au lit")))
            if let asleep = sleep.durationMin { facts.append(("\(Int(min(asleep / bed, 1) * 100)) %", String(localized: "du temps endormi"))) }
        }
        if let wakings { facts.append(("\(wakings)", wakings == 1 ? String(localized: "réveil") : String(localized: "réveils"))) }
        return facts
    }

    /// Of the sleep itself: the time awake is no part of it.
    static func share(_ depth: SteelNightCourse.Depth, of stages: V1SleepStages) -> Int? {
        guard depth != .awake, let minutes = depth.minutes(in: stages) else { return nil }
        let asleep = SteelNightCourse.Depth.allCases.filter { $0 != .awake }.compactMap { $0.minutes(in: stages) }.reduce(0, +)
        return asleep > 0 ? Int((minutes / asleep * 100).rounded()) : nil
    }

    /// « profond, 18 % ».
    static func name(_ depth: SteelNightCourse.Depth, of stages: V1SleepStages) -> String {
        share(depth, of: stages).map { "\(depth.name), \($0) %" } ?? depth.name
    }
}

nonisolated extension SteelNightCourse.Depth {
    /// Nil for « in bed », which says nothing about the sleep itself.
    init?(_ stage: HealthSleepSample.Stage) {
        switch stage {
        case .awake: self = .awake
        case .asleep, .core: self = .light
        case .rem: self = .rem
        case .deep: self = .deep
        case .inBed: return nil
        }
    }

    var name: String {
        switch self {
        case .awake: String(localized: "éveillé")
        case .light: String(localized: "léger")
        case .rem: String(localized: "paradoxal")
        case .deep: String(localized: "profond")
        }
    }

    var ink: SteelInk {
        switch self {
        case .awake: .rose
        case .light: .sky
        case .rem: .flame
        case .deep: .indigo
        }
    }

    func minutes(in stages: V1SleepStages) -> Double? {
        switch self {
        case .awake: stages.awakeMin
        case .light: stages.lightMin
        case .rem: stages.remMin
        case .deep: stages.deepMin
        }
    }
}

nonisolated enum SteelBodyWords {
    /// « 9 déc. »
    static func shortDay(_ date: Date) -> String {
        date.formatted(.dateTime.day().month(.abbreviated).locale(AppLanguage.locale))
    }

    static func number(_ value: Double, digits: Int = 0) -> String {
        value.formatted(.number.precision(.fractionLength(0...digits)).locale(AppLanguage.locale))
    }

    /// The word of a night, on its length first, then on how broken it was.
    static func night(_ sleep: V1SleepResponse) -> String? {
        guard sleep.durationMin != nil else { return nil }
        if let awake = sleep.stages.awakeMin, awake >= 60 { return String(localized: "agitée.") }
        return switch sleep.adequacy.key {
        case .excellent: String(localized: "très bonne nuit.")
        case .adequate: String(localized: "bonne nuit.")
        case .insufficient: String(localized: "un peu court.")
        case .severelyInsufficient: String(localized: "trop court.")
        default: nil
        }
    }

    /// Minutes after midnight, « 22 h 30 ».
    static func clock(_ minutes: Double) -> String { SteelWords.clock((minutes / 60).truncatingRemainder(dividingBy: 24)) }

    static func minutes(_ value: Double) -> String { SteelWords.duration(Int(value.rounded())) }

    /// « au genou gauche », « aux deux épaules », « au dos »: where it hurts, inside a sentence.
    static func place(_ part: String, side: String) -> String {
        guard AppLanguage.current == .french else {
            return (SensitiveZoneBody.caption(part: part, side: side) ?? part).lowercasedFirst
        }
        let small = part.lowercasedFirst
        if side == "BILATERAL" { return small.hasSuffix("s") ? "aux deux \(small)" : "aux deux \(small)s" }
        let said = (SensitiveZoneBody.caption(part: part, side: side) ?? part).lowercasedFirst
        if ["abdominaux", "adducteurs", "lombaires", "pectoraux", "trapèzes"].contains(small) { return "aux \(small)" }
        if let first = small.first, "aeéiouh".contains(first) { return "à l’\(said)" }
        return ["cheville", "cuisse"].contains(small) ? "à la \(said)" : "au \(said)"
    }
}
