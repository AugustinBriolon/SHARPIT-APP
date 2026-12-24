import Foundation
import HealthKit
import simd

/// The heart at one moment of the day, in hours after midnight.
nonisolated struct SteelBeat: Equatable, Sendable {
    var hour: Double
    var bpm: Double
}

nonisolated protocol SteelHeartReading: Sendable {
    /// The heart through a day, ten minutes by ten minutes; empty where nothing was recorded.
    func beats(on day: Date) async -> [SteelBeat]
}

/// Apple Health's, which never leaves the iPhone.
nonisolated struct SteelHealthHeart: SteelHeartReading {
    private static let store = HKHealthStore()

    func beats(on day: Date) async -> [SteelBeat] {
        guard HKHealthStore.isHealthDataAvailable(), let whole = Calendar.current.dateInterval(of: .day, for: day) else { return [] }
        let samples = HKSamplePredicate.quantitySample(
            type: HKQuantityType(.heartRate), predicate: HKQuery.predicateForSamples(withStart: whole.start, end: whole.end)
        )
        let query = HKStatisticsCollectionQueryDescriptor(
            predicate: samples, options: .discreteAverage, anchorDate: whole.start, intervalComponents: DateComponents(minute: 10)
        )
        guard let read = try? await query.result(for: Self.store) else { return [] }
        return read.statistics().compactMap { slot in
            slot.averageQuantity().map { mean in
                SteelBeat(hour: slot.startDate.timeIntervalSince(whole.start) / 3_600 + 1.0 / 12, bpm: mean.doubleValue(for: .count().unitDivided(by: .minute())))
            }
        }
    }
}

/// How hard the body worked through the day, for the ring's colours: the heart of every hour, and each
/// session's own recording where there is one. An hour nothing was read of stays without a colour.
nonisolated struct SteelDayHeat: Equatable, Sendable {
    /// A session done: its own heart when it was recorded, else how hard it was.
    struct Bout: Equatable, Sendable {
        var start: Double
        var hours: Double
        var beats: [Double] = []
        var effort: Double
    }

    static let steps = 96

    private(set) var levels: [Double?]
    private(set) var beats: [Double?]
    private let hours: ClosedRange<Double>

    init(beats read: [SteelBeat] = [], bouts: [Bout] = [], hours: ClosedRange<Double>, rest: Double = 55, top: Double = 188) {
        self.hours = hours
        let width = (hours.upperBound - hours.lowerBound) / Double(Self.steps)
        let slots = Dictionary(grouping: read) { Int((($0.hour - hours.lowerBound) / width).rounded(.down)) }
        var heart = (0..<Self.steps).map { index in slots[index].map { beats in beats.map(\.bpm).reduce(0, +) / Double(beats.count) } }
        Self.bridge(&heart, upTo: Int((1 / width).rounded(.up)))
        var levels = heart.map { $0.map { Self.level(bpm: $0, rest: rest, top: top) } }
        for bout in bouts where bout.hours > 0 {
            for index in 0..<Self.steps {
                let share = (hours.lowerBound + (Double(index) + 0.5) * width - bout.start) / bout.hours
                guard (0...1).contains(share) else { continue }
                if bout.beats.isEmpty { levels[index] = max(levels[index] ?? 0, bout.effort) } else {
                    let bpm = bout.beats[Int((share * Double(bout.beats.count - 1)).rounded())]
                    (heart[index], levels[index]) = (bpm, Self.level(bpm: bpm, rest: rest, top: top))
                }
            }
        }
        beats = heart
        self.levels = levels.indices.map { index in
            guard levels[index] != nil else { return nil }
            let near = levels[max(0, index - 2)...min(Self.steps - 1, index + 2)].compactMap(\.self)
            return near.reduce(0, +) / Double(near.count)
        }
    }

    /// The heart at an hour, when it was read.
    func bpm(at hour: Double) -> Int? {
        let share = (hour - hours.lowerBound) / (hours.upperBound - hours.lowerBound)
        return beats[min(Self.steps - 1, max(0, Int(share * Double(Self.steps))))].map { Int($0.rounded()) }
    }

    /// A short silence of the watch is crossed; past an hour, it is left as one.
    private static func bridge(_ values: inout [Double?], upTo longest: Int) {
        let known = values.indices.filter { values[$0] != nil }
        for (from, to) in zip(known, known.dropFirst()) where to - from > 1 && to - from <= longest {
            guard let low = values[from], let high = values[to] else { continue }
            for index in (from + 1)..<to { values[index] = low + (high - low) * Double(index - from) / Double(to - from) }
        }
    }

    /// The share of the heart's own room, stretched where a day is lived: sitting is blue, walking or a
    /// tense hour green, and only training reaches the last zones.
    static func level(bpm: Double, rest: Double, top: Double) -> Double {
        let room = (bpm - rest) / max(40, top - rest)
        let stops: [(at: Double, level: Double)] = [(0.08, 0.34), (0.24, 0.52), (0.42, 0.68), (0.6, 0.8), (0.8, 0.94)]
        guard room > stops[0].at else { return stops[0].level }
        for (low, high) in zip(stops, stops.dropFirst()) where room <= high.at {
            return low.level + (high.level - low.level) * (room - low.at) / (high.at - low.at)
        }
        return 0.94
    }

    /// The ring's colours, one a slot, never missing: a ring with holes read as one that wipes itself out
    /// (the athlete, 2026-12-24). A silence passes from the colour before it to the one after; with no
    /// heart read at all, it is the brand's own green. The heart itself is only said where it was read.
    func tints(isDark: Bool) -> [SIMD4<Float>] {
        let known = levels.indices.filter { levels[$0] != nil }
        guard beats.contains(where: { $0 != nil }), let first = known.first, let last = known.last else {
            return levels.map { SteelColor.rgb($0 ?? 0.52, isDark: isDark) }
        }
        return levels.indices.map { index in
            let before = known.last { $0 <= index } ?? first, after = known.first { $0 >= index } ?? last
            let low = levels[before] ?? 0, high = levels[after] ?? 0
            return SteelColor.rgb(before == after ? low : low + (high - low) * Double(index - before) / Double(after - before), isDark: isDark)
        }
    }
}
