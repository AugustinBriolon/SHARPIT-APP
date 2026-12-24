import HealthKit
import simd
import SwiftUI

/// The heart at one moment of the day, in hours after midnight.
nonisolated struct SteelBeat: Equatable, Sendable {
    var hour: Double
    var bpm: Double
}

nonisolated extension SteelBeat {
    static func read(_ day: V1DayHeart) -> [SteelBeat] {
        day.bpm.enumerated().compactMap { index, bpm in bpm.map { SteelBeat(hour: (Double(index) + 0.5) * Double(day.slotMinutes) / 60, bpm: Double($0)) } }
    }

    /// The first ones, and the others where the first are silent.
    static func merged(_ first: [SteelBeat], _ others: [SteelBeat]) -> [SteelBeat] {
        let told = Set(first.map { Int($0.hour * 6) })
        return (first + others.filter { !told.contains(Int($0.hour * 6)) }).sorted { $0.hour < $1.hour }
    }
}

/// Ten minutes of moving, in hours after midnight.
nonisolated struct SteelMove: Equatable, Sendable {
    var hour: Double
    var steps: Double = 0
    /// What moving burnt, on top of being alive.
    var kcal: Double = 0
}

nonisolated protocol SteelHeartReading: Sendable {
    /// The heart through a day, ten minutes by ten minutes; empty where nothing was recorded.
    func beats(on day: Date) async -> [SteelBeat]
    /// The steps and the energy of the same ten minutes: the iPhone counts them with no watch on.
    func moves(on day: Date) async -> [SteelMove]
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

    func moves(on day: Date) async -> [SteelMove] {
        async let steps = sums(of: .stepCount, in: .count(), on: day)
        async let energy = sums(of: .activeEnergyBurned, in: .kilocalorie(), on: day)
        let (walked, burnt) = await (steps, energy)
        return Set(walked.keys).union(burnt.keys).sorted().map { SteelMove(hour: $0, steps: walked[$0] ?? 0, kcal: burnt[$0] ?? 0) }
    }

    /// Added up by ten minutes; Apple Health counts once what the watch and the iPhone both saw.
    private func sums(of kind: HKQuantityTypeIdentifier, in unit: HKUnit, on day: Date) async -> [Double: Double] {
        guard HKHealthStore.isHealthDataAvailable(), let whole = Calendar.current.dateInterval(of: .day, for: day) else { return [:] }
        let samples = HKSamplePredicate.quantitySample(type: HKQuantityType(kind), predicate: HKQuery.predicateForSamples(withStart: whole.start, end: whole.end))
        let query = HKStatisticsCollectionQueryDescriptor(predicate: samples, options: .cumulativeSum, anchorDate: whole.start, intervalComponents: DateComponents(minute: 10))
        guard let read = try? await query.result(for: Self.store) else { return [:] }
        return Dictionary(read.statistics().compactMap { slot in
            slot.sumQuantity().map { (slot.startDate.timeIntervalSince(whole.start) / 3_600 + 1.0 / 12, $0.doubleValue(for: unit)) }
        }, uniquingKeysWith: +)
    }
}

/// How much the body did through the day, for the ring's colours: at every hour the most telling of the
/// heart, the steps and the energy burnt, and each session's own recording where there is one. The heart
/// alone left a day of thirteen thousand steps all blue (the athlete, 2026-12-24). An hour nothing was read
/// of stays without a colour.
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
    private let moves: [SteelMove]
    private let hours: ClosedRange<Double>

    init(beats read: [SteelBeat] = [], moves: [SteelMove] = [], bouts: [Bout] = [], hours: ClosedRange<Double>, rest: Double = 55, top: Double = 188) {
        (self.hours, self.moves) = (hours, moves)
        let width = (hours.upperBound - hours.lowerBound) / Double(Self.steps)
        let slots = Dictionary(grouping: read) { Int((($0.hour - hours.lowerBound) / width).rounded(.down)) }
        var heart = (0..<Self.steps).map { index in slots[index].map { beats in beats.map(\.bpm).reduce(0, +) / Double(beats.count) } }
        Self.bridge(&heart, upTo: Int((1 / width).rounded(.up)))
        var levels = heart.map { $0.map { Self.level(bpm: $0, rest: rest, top: top) } }
        for index in 0..<Self.steps {
            // The ten minutes the slot falls in: on a long day a slot is a little longer than they are.
            let at = hours.lowerBound + (Double(index) + 0.5) * width
            guard let move = moves.min(by: { abs($0.hour - at) < abs($1.hour - at) }), abs(move.hour - at) <= 1.0 / 6 else { continue }
            levels[index] = max(levels[index] ?? Self.calm, Self.level(of: move))
        }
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
            // Softened, but a short burst keeps most of its colour.
            return near.reduce(0, +) / Double(near.count) * 0.45 + (levels[index] ?? 0) * 0.55
        }
    }

    /// The steps of the hour around one, when there are some.
    func steps(around hour: Double) -> Int? {
        let near = moves.filter { abs($0.hour - hour) <= 0.5 }.reduce(0) { $0 + $1.steps }
        return near >= 20 ? Int(near.rounded()) : nil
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

    /// The share of the heart's own room, on the training zones: a day lived sitting is blue, walking tends
    /// to green, an easy run is yellow at most, and only hard training turns red.
    static func level(bpm: Double, rest: Double, top: Double) -> Double {
        let room = (bpm - rest) / max(40, top - rest)
        return place(room, on: [(0.12, calm), (0.25, 0.43), (0.4, 0.5), (0.6, 0.55), (0.7, 0.62), (0.8, 0.72), (0.9, 0.84), (1, 0.94)])
    }

    /// Ten minutes of moving on the same scale: a few steps about the house are calm, a real walk is green,
    /// a run without a watch orange. The energy speaks for what has no steps, a ride or a load carried.
    static func level(of move: SteelMove) -> Double {
        max(
            place(move.steps, on: [(40, calm), (150, 0.43), (400, 0.52), (900, 0.6), (1_300, 0.7), (1_700, 0.8)]),
            place(move.kcal, on: [(6, calm), (18, 0.43), (35, 0.52), (65, 0.62), (100, 0.74), (140, 0.86)])
        )
    }

    private static func place(_ value: Double, on stops: [(at: Double, level: Double)]) -> Double {
        guard value > stops[0].at else { return stops[0].level }
        for (low, high) in zip(stops, stops.dropFirst()) where value <= high.at {
            return low.level + (high.level - low.level) * (value - low.at) / (high.at - low.at)
        }
        return stops[stops.count - 1].level
    }

    /// An hour at rest.
    static let calm = 0.34

    /// The ring's colours, one a slot, never missing. An hour nothing was read of is a calm one: coloured
    /// from what surrounds it, one run turned the whole day red (the athlete, 2026-12-24). The heart itself
    /// is only said where it was read.
    func tints(isDark: Bool) -> [SIMD4<Float>] { levels.map { SteelColor.rgb($0 ?? Self.calm, isDark: isDark) } }
}

/// What the ring's colours say.
struct SteelHeatKey: View {
    var body: some View {
        HStack(spacing: 7) {
            Text("Calme")
            Capsule().fill(LinearGradient(colors: stride(from: SteelDayHeat.calm, through: 0.94, by: 0.12).map { SteelColor.heat($0) }, startPoint: .leading, endPoint: .trailing)).frame(width: 52, height: 5)
            Text("Intense")
        }
        .font(SteelType.fixed(12)).foregroundStyle(SharpitColor.slate)
        .accessibilityHidden(true)
    }
}
