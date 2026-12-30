import SwiftUI

/// One thing the watch recorded, from start to finish: how high its line stands, how warm it is, and
/// what it reads under the finger.
nonisolated struct SteelMeasure: Identifiable, Equatable, Sendable {
    enum Kind: String, Sendable { case distance, pace, speed, swimPace, power, heart, climb, cadence }

    /// Points along the session: the lines, the route and the finger share them.
    static let points = 240

    var kind: Kind
    /// What the session adds up to: « 7,4 km ».
    var total: String
    var unit: String
    /// The value at each point; empty when the watch gave only the total.
    var values: [Double] = []
    var rise: [Double] = []
    var heat: [Double] = []
    var hues = Hues()
    /// Where the line's foot and head stand, in the measure's unit: another session is drawn on the same.
    var scale: ClosedRange<Double> = 0...1
    /// The stretches a distance is read by: where each is centred, and what it was done at.
    var splits: [Split] = []
    /// « 151 en moyenne, 176 au plus haut »; nil for a distance, and when nothing was recorded.
    var summary: String?
    /// The values the line is read by: the athlete's zones, else round figures.
    var marks: [Mark] = []

    var id: Kind { kind }
    var isDrawn: Bool { rise.count > 1 }

    struct Mark: Equatable, Sendable {
        var rise: Double
        var label: String
    }

    struct Split: Equatable, Sendable {
        var share: Double
        var pace: String
    }

    /// The colours resolved once: a curve is redrawn at every frame of a change.
    struct Hues: Equatable, Sendable {
        var light: [Color] = []
        var dark: [Color] = []

        init() {}

        init(_ heat: [Double]) {
            light = heat.map { SteelColor.line($0, isDark: false) }
            dark = heat.map { SteelColor.line($0, isDark: true) }
        }
    }

    /// What it reads at a share of the session.
    func reading(at share: Double) -> String { value(at: share).map(words(for:)) ?? total }

    func value(at share: Double) -> Double? {
        values.isEmpty ? nil : values[min(values.count - 1, max(0, Int((share * Double(values.count - 1)).rounded())))]
    }

    func words(for value: Double) -> String {
        switch kind {
        case .distance: SteelMeasureWords.kilometres(value)
        case .pace: value > 0.5 ? SteelMeasureWords.clock(1_000 / value) : "—"
        case .swimPace: value > 0.2 ? SteelMeasureWords.clock(100 / value) : "—"
        case .speed: SteelMeasureWords.decimal(value * 3.6)
        case .power: "\(Int(value.rounded())) W"
        case .heart, .cadence: "\(Int(value.rounded()))"
        case .climb: "\(Int(value.rounded())) m"
        }
    }

    /// The same line on its own scale, from its easiest to its hardest, in its zones' own colours.
    var alone: SteelMeasure {
        guard !values.isEmpty else { return self }
        var copy = self
        copy.scale = SteelMeasureReading.spread(of: values, least: kind == .heart ? 14 : 30)
        copy.rise = values.map { Self.height($0, on: copy.scale) }
        copy.marks = SteelMeasureReading.marks(on: copy.scale, of: kind)
        return copy
    }

    /// The same line in one colour: the zones' colours are kept for what is read on the zones.
    func inked(_ color: Color) -> SteelMeasure {
        guard kind != .heart, kind != .power else { return self }
        var copy = self
        copy.hues.light = Array(repeating: color, count: rise.count)
        copy.hues.dark = copy.hues.light
        return copy
    }

    /// Another session's line, on this one's scale.
    func rise(of other: SteelMeasure) -> [Double] {
        kind == .heart || kind == .power ? other.rise : other.values.map { Self.height($0, on: scale) }
    }

    static func height(_ value: Double, on scale: ClosedRange<Double>) -> Double {
        min(1, max(0.06, 0.14 + (value - scale.lowerBound) / max(scale.upperBound - scale.lowerBound, .ulpOfOne) * 0.76))
    }
}

nonisolated enum SteelMeasureWords {
    static func kilometres(_ metres: Double) -> String {
        metres < 1_000 ? "\(Int(metres.rounded())) m" : "\(decimal(metres / 1_000)) km"
    }

    static func decimal(_ value: Double) -> String {
        guard value.isFinite else { return "—" }
        return value.formatted(.number.precision(.fractionLength(value >= 100 ? 0...0 : 0...1)).locale(AppLanguage.locale))
    }

    /// « 5:26 », « 1:02:30 ».
    static func clock(_ seconds: Double) -> String {
        guard let total = Int(exactly: seconds.rounded()), total >= 0 else { return "—" }
        let minutes = String(format: total >= 3_600 ? "%02d" : "%d", total % 3_600 / 60)
        return (total >= 3_600 ? "\(total / 3_600):" : "") + minutes + ":" + String(format: "%02d", total % 60)
    }

    static func number(_ text: String) -> Double? { Double(text.replacingOccurrences(of: ",", with: ".")) }

    /// What a session of the list was done at, in its sport's own unit.
    static func pace(of item: V1ActivityListItem) -> String {
        guard let distance = item.distanceM, let duration = item.duration, distance > 0, duration > 0 else {
            return item.duration.map { SteelWords.duration(Int(($0 / 60).rounded())) } ?? "—"
        }
        return switch item.type {
        case .other: SteelWords.duration(Int((duration / 60).rounded()))
        case .bike: "\(decimal(distance / duration * 3.6)) km/h"
        case .swim: clock(duration / distance * 100)
        default: clock(duration / distance * 1_000)
        }
    }
}

/// Reads the lines out of a recording.
nonisolated enum SteelMeasureReading {
    static func measures(of detail: V1ActivityDetail, stream: V1ActivityStreamPayload?) -> [SteelMeasure] {
        let samples = stream.map { $0.available ? $0.samples : [] } ?? []
        let isSwim = detail.type == .swim
        let kinds: [SteelMeasure.Kind] = switch detail.type {
        case .run: [.distance, .pace, .heart, .climb, .cadence]
        case .bike: [.distance, .speed, .power, .heart, .climb, .cadence]
        case .hike: [.distance, .climb, .heart, .pace]
        case .swim: [.distance, .swimPace, .heart]
        default:
            // On a pitch, a mat or a court, a height says nothing.
            switch detail.face.family {
            case .snow, .climbing, .outdoor, .endurance, .lifting: [.distance, .heart, .climb]
            case .water: [.distance, .speed, .heart]
            case .team, .racket: [.distance, .heart]
            case .gym, .mind, .combat: [.heart]
            }
        }
        let read = kinds.compactMap { measure($0, detail: detail, samples: isSwim && !detail.swimLengths.isEmpty ? SwimReadout.samples(samples, lengths: detail.swimLengths) : samples, analysis: stream?.analysis) }
        return heartStandsApart(read) ? read.filter { $0.kind != .heart } + read.filter { $0.kind == .heart } : read
    }

    /// On a bike the power says the effort, and the heart has its own line below.
    static func heartStandsApart(_ measures: [SteelMeasure]) -> Bool {
        Set(measures.map(\.kind)).isSuperset(of: [.power, .climb, .heart])
    }

    private static func measure(
        _ kind: SteelMeasure.Kind, detail: V1ActivityDetail, samples: [V1ActivityStreamSample], analysis: V1ActivityAnalysis?
    ) -> SteelMeasure? {
        guard let (total, unit) = total(kind, of: detail, samples: samples) else { return nil }
        var measure = SteelMeasure(kind: kind, total: total, unit: unit)
        let recorded = raw(kind, in: samples, of: detail.type)
        guard let values = line(of: kind, through: recorded) else { return measure }
        measure.values = values
        measure.summary = summary(of: kind, total: total, recorded: recorded)
        switch kind {
        case .heart, .power:
            let bounds = kind == .heart ? analysis?.hr?.zones.compactMap(\.min) : analysis?.power?.zones.compactMap(\.min)
            let heat = efforts(values, bounds: bounds ?? [])
            measure.heat = heat
            measure.rise = heat.map { pow($0, 1.4) }
            // The first zone starts at rest: its floor is no mark.
            let read = effort(among: values, bounds: bounds ?? [])
            let steps = isZoned(bounds ?? []) ? Array((bounds ?? []).dropFirst()) : round(spread(of: values, least: 12), of: kind)
            measure.marks = steps.map { .init(rise: pow(read($0), 1.4), label: "\(Int($0.rounded()))") }
            // Nothing was asked to stand beside it: an easy ride would lie flat on the scale of all efforts.
            if detail.type == .bike, detail.plannedSession == nil { measure = measure.alone }
        case .climb:
            // A flat run stays flat: under fifteen metres, the scale does not follow.
            let low = values.min() ?? 0
            measure.scale = low...max(low + 15, values.max() ?? 0)
            measure.rise = values.map { SteelMeasure.height($0, on: measure.scale) }
            measure.marks = marks(on: measure.scale, of: kind)
            measure.heat = detail.type == .hike ? measure.rise.map { 0.34 + $0 * 0.4 } : measure.rise.map { _ in 0.34 }
        case .pace, .speed, .swimPace, .cadence:
            measure.scale = spread(of: values, least: kind == .cadence ? 10 : 0.4)
            measure.marks = marks(on: measure.scale, of: kind)
            measure.rise = values.map { SteelMeasure.height($0, on: measure.scale) }
            measure.heat = measure.rise.map { 0.44 + $0 * 0.5 }
        case .distance:
            let speeds = line(of: .speed, through: raw(.speed, in: samples, of: detail.type)) ?? []
            // A match, a surf or a ski run is not cut in kilometres: its speed is drawn as it was.
            let (steps, splits) = detail.type == .other ? ([], []) : splits(of: values, samples: samples, type: detail.type)
            guard !steps.isEmpty else {
                guard !speeds.isEmpty else { return SteelMeasure(kind: kind, total: total, unit: unit) }
                measure.scale = spread(of: speeds, least: 0.4)
                measure.marks = marks(on: measure.scale, of: .speed)
                measure.rise = speeds.map { SteelMeasure.height($0, on: measure.scale) }
                measure.heat = measure.rise.map { 0.44 + $0 * 0.5 }
                break
            }
            measure.scale = spread(of: steps, least: 0.4)
            measure.rise = steps.map { 0.08 + SteelMeasure.height($0, on: measure.scale) * 0.78 }
            measure.heat = measure.rise.map { 0.40 + $0 * 0.56 }
            measure.splits = splits
        }
        measure.hues = SteelMeasure.Hues(measure.heat)
        return measure
    }

    private static func total(_ kind: SteelMeasure.Kind, of detail: V1ActivityDetail, samples: [V1ActivityStreamSample]) -> (String, String)? {
        let speed = detail.distanceM.flatMap { distance in detail.duration.flatMap { $0 > 0 && distance > 0 ? distance / $0 : nil } }
        switch kind {
        case .distance:
            return detail.distanceM.flatMap { $0 > 0 ? (SteelMeasureWords.kilometres($0), String(localized: "distance")) : nil }
        case .pace:
            return (detail.paceSecPerKm ?? speed.map { 1_000 / $0 }).map { (SteelMeasureWords.clock($0), String(localized: "au kilomètre")) }
        case .swimPace:
            return (detail.avgPaceSecPer100m ?? speed.map { 100 / $0 }).map { (SteelMeasureWords.clock($0), String(localized: "aux 100 m")) }
        case .speed:
            return speed.map { (SteelMeasureWords.decimal($0 * 3.6), "km/h") }
        case .power:
            return detail.avgPower.flatMap { $0 > 0 ? ("\(Int($0.rounded())) W", String(localized: "puissance")) : nil }
        case .heart:
            let beats = samples.compactMap(\.hr).filter { $0 > 0 }
            let average = detail.avgHr ?? (beats.isEmpty ? nil : beats.reduce(0, +) / Double(beats.count))
            return average.map { ("\(Int($0.rounded()))", String(localized: "battements")) }
        case .climb:
            return detail.elevationM.map { ("\(Int($0.rounded())) m", String(localized: "de montée")) }
        case .cadence:
            let turns = raw(.cadence, in: samples, of: detail.type).compactMap(\.self)
            let average = detail.avgCadence ?? detail.cadence ?? (turns.isEmpty ? nil : turns.reduce(0, +) / Double(turns.count))
            return average.flatMap {
                $0 > 0 ? ("\(Int($0.rounded()))", detail.type == .bike ? String(localized: "tours par minute") : String(localized: "pas par minute")) : nil
            }
        }
    }

    private static func raw(_ kind: SteelMeasure.Kind, in samples: [V1ActivityStreamSample], of type: V1ActivityType) -> [Double?] {
        let raw = samples.map { sample -> Double? in
            switch kind {
            case .distance: sample.d
            case .pace, .speed, .swimPace: sample.speed.map { max(0, $0) }
            case .power: sample.watts
            case .heart: sample.hr.flatMap { $0 > 0 ? $0 : nil }
            case .climb: sample.alt
            case .cadence: sample.cadence
            }
        }
        // Strava counts one leg in its recording and both in its average: nobody runs under 110 steps.
        guard kind == .cadence, type == .run else { return raw }
        let steps = raw.compactMap(\.self).filter { $0 > 0 }
        return !steps.isEmpty && steps.reduce(0, +) / Double(steps.count) < 110 ? raw.map { $0.map { $0 * 2 } } : raw
    }

    private static func summary(of kind: SteelMeasure.Kind, total: String, recorded: [Double?]) -> String? {
        let known = recorded.compactMap(\.self).filter(\.isFinite).sorted()
        guard kind != .distance, let top = known.last else { return nil }
        let words = SteelMeasure(kind: kind, total: total, unit: "").words(for:)
        switch kind {
        case .pace, .speed, .swimPace:
            // One jump of the GPS is not the best of the session.
            return String(localized: "\(total) en moyenne, \(words(known[Int(Double(known.count - 1) * 0.98)])) au plus vite")
        case .climb:
            return String(localized: "\(words(known.reduce(0, +) / Double(known.count))) en moyenne, \(words(top)) au plus haut")
        default:
            return String(localized: "\(total) en moyenne, \(words(top)) au plus haut")
        }
    }

    /// The recording read at 241 points, each the mean of its neighbours; nil when it carries too little.
    private static func line(of kind: SteelMeasure.Kind, through raw: [Double?]) -> [Double]? {
        let known = raw.compactMap(\.self).filter(\.isFinite)
        guard known.count > 8, known.count * 2 >= raw.count, known.contains(where: { $0 > 0 }) else { return nil }
        var last = known[0]
        let filled = raw.map { value -> Double in
            if let value, value.isFinite { last = value }
            return last
        }
        guard kind != .distance else { return resampled(filled, reach: 0) }
        return resampled(filled, reach: max(1, Double(filled.count) / Double(SteelMeasure.points) * (kind == .power ? 2.2 : 1.6)))
    }

    static func resampled(_ values: [Double], reach: Double) -> [Double] {
        (0...SteelMeasure.points).map { index in
            let centre = Double(index) / Double(SteelMeasure.points) * Double(values.count - 1)
            guard reach > 0 else {
                let low = Int(centre)
                let high = min(values.count - 1, low + 1)
                return values[low] + (values[high] - values[low]) * (centre - Double(low))
            }
            var (sum, weights) = (0.0, 0.0)
            for place in max(0, Int((centre - reach).rounded(.up)))...min(values.count - 1, Int((centre + reach).rounded(.down))) {
                let weight = 1 - abs(Double(place) - centre) / (reach + 1)
                sum += values[place] * weight
                weights += weight
            }
            return sum / weights
        }
    }

    /// How hard each point was, on the scale a session is planned on: from the athlete's own zones, else
    /// from the session's easiest to its hardest.
    static func efforts(_ values: [Double], bounds: [Double]) -> [Double] { values.map(effort(among: values, bounds: bounds)) }

    private static func isZoned(_ bounds: [Double]) -> Bool { bounds.count >= 4 && zip(bounds, bounds.dropFirst()).allSatisfy { $0 < $1 } }

    private static func effort(among values: [Double], bounds: [Double]) -> (Double) -> Double {
        let marks = [0.46, 0.60, 0.74, 0.86, 0.95, 1]
        if isZoned(bounds) {
            // The first zone starts at rest: its own floor says nothing.
            let steps = zip(bounds.dropFirst(), marks).map { (value: $0, effort: $1) }
            return { value in
                guard value > steps[0].value else { return max(0.3, 0.46 - (steps[0].value - value) / steps[0].value * 0.6) }
                for (low, high) in zip(steps, steps.dropFirst()) where value <= high.value {
                    return low.effort + (value - low.value) / (high.value - low.value) * (high.effort - low.effort)
                }
                return min(1, steps[steps.count - 1].effort + 0.04)
            }
        }
        let scale = spread(of: values, least: 12)
        return { min(0.92, max(0.32, 0.38 + ($0 - scale.lowerBound) / (scale.upperBound - scale.lowerBound) * 0.5)) }
    }

    /// The foot, the middle and the head of a scale, said in round figures.
    static func marks(on scale: ClosedRange<Double>, of kind: SteelMeasure.Kind) -> [SteelMeasure.Mark] {
        let measure = SteelMeasure(kind: kind, total: "", unit: "")
        return round(scale, of: kind).map { .init(rise: SteelMeasure.height($0, on: scale), label: measure.words(for: $0).components(separatedBy: " ")[0]) }
    }

    private static func round(_ scale: ClosedRange<Double>, of kind: SteelMeasure.Kind) -> [Double] {
        func near(_ value: Double, _ step: Double) -> Double { (value / step).rounded() * step }
        var found: [Double] = []
        for value in [scale.lowerBound, (scale.lowerBound + scale.upperBound) / 2, scale.upperBound] {
            let said: Double = switch kind {
            // Rounded as it is said, in seconds or in km/h: a speed in metres a second is never read.
            case .pace: value > 0.5 ? 1_000 / near(1_000 / value, 5) : value
            case .swimPace: value > 0.2 ? 100 / near(100 / value, 1) : value
            case .speed: near(value * 3.6, 0.5) / 3.6
            case .heart, .cadence, .climb, .power, .distance: near(value, scale.upperBound - scale.lowerBound > 40 ? 10 : scale.upperBound - scale.lowerBound > 12 ? 5 : 1)
            }
            if !found.contains(said) { found.append(said) }
        }
        return found
    }

    /// Between its slowest and fastest twentieths, so that a stop or a jump of the GPS does not flatten the rest.
    static func spread(of values: [Double], least: Double) -> ClosedRange<Double> {
        let sorted = values.sorted()
        guard sorted.count > 1 else { return 0...1 }
        let low = sorted[Int(Double(sorted.count - 1) * 0.05)]
        let high = sorted[Int(Double(sorted.count - 1) * 0.97)]
        guard high - low < least else { return low...high }
        let middle = (low + high) / 2
        return (middle - least / 2)...(middle + least / 2)
    }

    /// A step a kilometre, five on a bike: the speed held over each, and the pace said over its middle.
    private static func splits(
        of distances: [Double], samples: [V1ActivityStreamSample], type: V1ActivityType
    ) -> (steps: [Double], splits: [SteelMeasure.Split]) {
        guard type != .swim, let total = distances.last, let seconds = samples.last?.t, total > 0, seconds > 0 else { return ([], []) }
        let long = type == .bike ? 5_000.0 : 1_000
        let count = Int(total / long)
        guard count >= 2, count <= 60 else { return ([], []) }
        let times = resampled(samples.map(\.t), reach: 0)
        var steps: [Double] = []
        var said: [SteelMeasure.Split] = []
        var start = 0
        // The last stretch, short, joins no other: it is drawn, not said.
        for index in 0...count {
            let end = distances.firstIndex { $0 >= Double(index + 1) * long } ?? distances.count - 1
            guard end > start else { break }
            let elapsed = times[end] - times[start]
            let speed = elapsed > 0 ? (distances[end] - distances[start]) / elapsed : 0
            steps += Array(repeating: speed, count: end - start)
            if index < count, speed > 0 {
                said.append(.init(
                    share: Double(start + end) / 2 / Double(SteelMeasure.points),
                    pace: type == .bike ? SteelMeasureWords.decimal(speed * 3.6) : SteelMeasureWords.clock(1_000 / speed)
                ))
            }
            start = end
        }
        while steps.count <= SteelMeasure.points { steps.append(steps.last ?? 0) }
        let every = max(1, Int((Double(said.count) / 8).rounded(.up)))
        return (Array(steps.prefix(SteelMeasure.points + 1)), said.enumerated().filter { $0.offset.isMultiple(of: every) }.map(\.element))
    }
}
