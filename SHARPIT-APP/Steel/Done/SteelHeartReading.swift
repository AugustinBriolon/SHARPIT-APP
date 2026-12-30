import Foundation

/// How low and how high the heart went.
nonisolated struct SteelPulse: Equatable, Sendable {
    let low: Double
    let high: Double

    init?(_ samples: [V1ActivityStreamSample]) {
        let beats = samples.compactMap(\.hr).filter { $0.isFinite && $0 > 0 }
        guard beats.count > 8, let low = beats.min(), let high = beats.max() else { return nil }
        self.low = low
        self.high = high
    }
}

/// The minute of the session in which the heart came down the most.
nonisolated struct SteelHeartRecovery: Equatable, Sendable {
    /// Every five seconds of that minute.
    let beats: [Double]
    /// Seconds from the start of the session.
    let start: Double

    var from: Int { Int((beats.first ?? 0).rounded()) }
    var to: Int { Int((beats.last ?? 0).rounded()) }
    var drop: Int { from - to }

    private static let minute = 60.0
    private static let step = 5.0
    /// Read further apart than this, a minute is guessed, not measured.
    private static let widestGap = 20.0
    /// Under this the heart only wavered.
    private static let leastDrop = 10

    /// Nil when the heart never came down for good, or was read too rarely to tell.
    static func best(in samples: [V1ActivityStreamSample]) -> SteelHeartRecovery? {
        let known = samples.compactMap { sample in sample.hr.flatMap { $0.isFinite && $0 > 0 ? (t: sample.t, hr: $0) : nil } }
        guard known.count > 8 else { return nil }
        let average = known.reduce(0) { $0 + $1.hr } / Double(known.count)
        // One wrong beat of the watch is no effort: each is read with its neighbours.
        let steady = known.indices.map { index in
            let near = known[max(0, index - 1)...min(known.count - 1, index + 1)]
            return (t: known[index].t, hr: near.reduce(0) { $0 + $1.hr } / Double(near.count))
        }
        var best: SteelHeartRecovery?
        for index in steady.indices where steady[index].hr >= average {
            guard let beats = minute(from: index, in: steady) else { continue }
            let found = SteelHeartRecovery(beats: beats, start: steady[index].t)
            if found.drop >= max(leastDrop, (best?.drop ?? 0) + 1) { best = found }
        }
        return best
    }

    private static func minute(from index: Int, in points: [(t: Double, hr: Double)]) -> [Double]? {
        var beats: [Double] = [], place = index
        for after in stride(from: 0, through: minute, by: step) {
            let time = points[index].t + after
            while place + 1 < points.count, points[place + 1].t < time { place += 1 }
            guard place + 1 < points.count else { return nil }
            let (low, high) = (points[place], points[place + 1])
            guard high.t - low.t <= widestGap else { return nil }
            beats.append(high.t > low.t ? low.hr + (high.hr - low.hr) * max(0, time - low.t) / (high.t - low.t) : low.hr)
        }
        return beats
    }
}

/// What the zones say of a session, in one word and the share that makes it.
nonisolated struct SteelEffortReading: Equatable, Sendable {
    /// From 0, very easy, to 4, at the limit.
    let level: Int
    /// The zone the word comes from, as the athlete counts them.
    let zone: Int
    /// The time spent in that zone or above, from 0 to 1.
    let share: Double

    /// A fifth of the session is enough to name it: intervals are short beside their rests.
    private static let telling = 0.2

    init?(_ zones: [V1ActivityAnalysis.Zone]) {
        let whole = zones.reduce(0) { $0 + $1.seconds }
        guard zones.count > 1, whole > 0 else { return nil }
        var above = 0.0
        for index in zones.indices.reversed() {
            above += zones[index].seconds
            guard above / whole >= Self.telling || index == 0 else { continue }
            zone = index + 1
            share = above / whole
            level = Int((Double(index) / Double(zones.count - 1) * 4).rounded())
            return
        }
        return nil
    }

    var name: String { Self.name(level) }

    static func name(_ level: Int) -> String {
        switch level {
        case ..<1: String(localized: "Très facile")
        case 1: String(localized: "Facile")
        case 2: String(localized: "Modéré")
        case 3: String(localized: "Dur")
        default: String(localized: "Maximal")
        }
    }

    var why: String {
        zone == 1 ? String(localized: "Presque tout en zone 1") : String(localized: "\(Int((share * 100).rounded())) % du temps en zone \(zone) ou plus")
    }
}
