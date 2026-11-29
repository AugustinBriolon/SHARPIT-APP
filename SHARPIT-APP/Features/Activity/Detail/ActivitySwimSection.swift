import Charts
import SwiftUI

/// A pool swim read length by length (SHARPIT `garmin-fit-swim.ts`, from the watch's FIT): the
/// pace of each length as a line, faster up, rests left as gaps; then the sets as a table — what
/// was swum, its time, its pace per 100 m, its swolf and the rest after it.
struct ActivitySwimSection: View {
    let lengths: [V1SwimLength]

    private var intervals: [SwimInterval] { SwimReadout.intervals(lengths) }
    private var points: [SwimReadout.PacePoint] { SwimReadout.pacePoints(lengths) }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ActivitySectionHeader(
                title: String(localized: "Longueurs"),
                trailing: SwimReadout.headline(lengths: lengths, intervals: intervals)
            )
            if points.count > 1 {
                paceChart
            }
            setsTable
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var paceChart: some View {
        let hue = SharpitSportTone.hue(for: .swim)
        let average = points.map(\.pace).reduce(0, +) / Double(points.count)
        return VStack(alignment: .leading, spacing: 6) {
            Text("Allure par longueur, /100 m")
                .font(SharpitTypography.system(size: 13, weight: .regular, relativeTo: .caption))
                .foregroundStyle(SharpitColor.slate)
            Chart {
                ForEach(points) { point in
                    LineMark(
                        x: .value(String(localized: "Longueur"), point.index),
                        y: .value(String(localized: "Allure"), point.pace),
                        series: .value(String(localized: "Série"), point.set)
                    )
                    .foregroundStyle(hue)
                    .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round))
                    PointMark(
                        x: .value(String(localized: "Longueur"), point.index),
                        y: .value(String(localized: "Allure"), point.pace)
                    )
                    .foregroundStyle(hue)
                    .symbolSize(18)
                }
                RuleMark(y: .value(String(localized: "Moyenne"), average))
                    .foregroundStyle(SharpitColor.slate.opacity(0.6))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3]))
            }
            // Faster is higher: a pace's seconds run the other way.
            .chartYScale(domain: .automatic(includesZero: false, reversed: true))
            .chartYAxis {
                AxisMarks(position: .leading, values: .automatic(desiredCount: 3)) { value in
                    AxisGridLine().foregroundStyle(SharpitColor.divider)
                    AxisValueLabel {
                        if let seconds = value.as(Double.self) {
                            Text(ActivityFormat.paceClock(seconds)).font(.system(size: 10))
                        }
                    }
                }
            }
            .chartXAxis(.hidden)
            .frame(height: 140)
            .accessibilityLabel(String(localized: "Allure moyenne \(ActivityFormat.paceClock(average)) par 100 m"))
        }
    }

    private var setsTable: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Série").frame(maxWidth: .infinity, alignment: .leading)
                Text("Temps").frame(width: 56, alignment: .trailing)
                Text("/100 m").frame(width: 56, alignment: .trailing)
                Text("Swolf").frame(width: 46, alignment: .trailing)
                Text("Repos").frame(width: 50, alignment: .trailing)
            }
            .font(SharpitTypography.system(size: 13, weight: .regular, relativeTo: .footnote))
            .foregroundStyle(SharpitColor.slate)
            .padding(.bottom, 8)
            ForEach(intervals) { interval in
                CliniqueDivider()
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(Int(interval.distanceM)) m")
                            .font(SharpitTypography.system(size: 16, weight: .semibold, relativeTo: .callout, digits: true))
                        Text(SwimReadout.strokeLabel(interval.stroke))
                            .font(SharpitTypography.system(size: 13, weight: .regular, relativeTo: .caption))
                            .foregroundStyle(SharpitColor.slate)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    Text(SwimReadout.clock(interval.durationSec)).frame(width: 56, alignment: .trailing)
                    Text(interval.paceSecPer100m.map(ActivityFormat.paceClock) ?? "—").frame(width: 56, alignment: .trailing)
                    Text(interval.swolf.map { "\($0)" } ?? "—").frame(width: 46, alignment: .trailing)
                    Text(interval.restSec > 0 ? SwimReadout.clock(interval.restSec) : "—")
                        .foregroundStyle(SharpitColor.slate)
                        .frame(width: 50, alignment: .trailing)
                }
                .font(SharpitTypography.system(size: 15, weight: .regular, relativeTo: .callout, digits: true))
                .foregroundStyle(SharpitColor.foreground)
                .padding(.vertical, 10)
                .accessibilityElement(children: .combine)
            }
        }
    }
}

/// A set of a pool swim: active lengths in a row, and the rest that follows.
nonisolated struct SwimInterval: Identifiable, Equatable {
    let id: Int
    let distanceM: Double
    let durationSec: Double
    let restSec: Double
    /// Seconds and strokes of the lengths the swolf can trust, and how many.
    let swolfSeconds: Double
    let swolfStrokes: Int
    let swolfLengths: Int
    /// The stroke of most of its lengths.
    let stroke: String?

    var paceSecPer100m: Double? { distanceM > 0 ? durationSec / distanceM * 100 : nil }

    func adding(rest more: Double) -> SwimInterval {
        SwimInterval(id: id, distanceM: distanceM, durationSec: durationSec, restSec: restSec + more,
                     swolfSeconds: swolfSeconds, swolfStrokes: swolfStrokes, swolfLengths: swolfLengths, stroke: stroke)
    }

    /// Seconds plus strokes per length, averaged.
    var swolf: Int? {
        guard swolfLengths > 0 else { return nil }
        return Int(((swolfSeconds + Double(swolfStrokes)) / Double(swolfLengths)).rounded())
    }
}

/// How a pool swim's lengths are read.
nonisolated enum SwimReadout {
    struct PacePoint: Identifiable, Equatable {
        let index: Int
        let set: Int
        let pace: Double
        var id: Int { index }
    }

    static func intervals(_ lengths: [V1SwimLength]) -> [SwimInterval] {
        // Runs of active lengths, each with the rest that follows it.
        var runs: [(lengths: [V1SwimLength], rest: Double)] = []
        for length in lengths {
            if length.active {
                if runs.isEmpty || runs[runs.count - 1].rest > 0 { runs.append(([], 0)) }
                runs[runs.count - 1].lengths.append(length)
            } else if !runs.isEmpty {
                runs[runs.count - 1].rest += length.durationSec
            }
        }
        var result: [SwimInterval] = []
        for run in runs {
            let duration = run.lengths.map(\.durationSec).reduce(0, +)
            // A run under 10 s is the watch misfiring off the wall: it and its rest join the rest before.
            guard duration >= minSetSec else {
                if let last = result.popLast() { result.append(last.adding(rest: duration + run.rest)) }
                continue
            }
            let trusted = run.lengths.filter(isPlausible)
            let strokeCounts = Dictionary(grouping: run.lengths.compactMap(\.stroke), by: { $0 }).mapValues(\.count)
            result.append(SwimInterval(
                id: result.count,
                distanceM: run.lengths.map(\.distanceM).reduce(0, +),
                durationSec: duration,
                restSec: run.rest,
                swolfSeconds: trusted.map(\.durationSec).reduce(0, +),
                swolfStrokes: trusted.compactMap(\.strokes).reduce(0, +),
                swolfLengths: trusted.count,
                stroke: strokeCounts.max { $0.value < $1.value }?.key
            ))
        }
        return result
    }

    /// The watch's misfires (SHARPIT `garmin-fit-swim.ts`): a set under 10 s is noise, and a length
    /// faster than 40 s per 100 m was cut in two — counted in the distance, left out of the pace.
    static let minSetSec = 10.0

    static func isPlausible(_ length: V1SwimLength) -> Bool {
        length.active && (length.strokes ?? 0) > 0 && length.distanceM > 0 && length.durationSec >= length.distanceM * 0.4
    }

    /// One point a length swum, its pace per 100 m; a rest starts a new line.
    static func pacePoints(_ lengths: [V1SwimLength]) -> [PacePoint] {
        var points: [PacePoint] = []
        var set = 0
        var resting = false
        for length in lengths {
            guard length.active else { resting = true; continue }
            if resting { set += 1; resting = false }
            guard isPlausible(length) else { continue }
            points.append(PacePoint(index: points.count, set: set, pace: length.durationSec / length.distanceM * 100))
        }
        return points
    }

    /// « 41 longueurs · 18 séries ».
    static func headline(lengths: [V1SwimLength], intervals: [SwimInterval]) -> String {
        let swum = lengths.filter(\.active).count
        let lengthWord = swum <= 1 ? String(localized: "\(swum) longueur") : String(localized: "\(swum) longueurs")
        let setWord = intervals.count <= 1 ? String(localized: "\(intervals.count) série") : String(localized: "\(intervals.count) séries")
        return "\(lengthWord) · \(setWord)"
    }

    /// The FIT profile's stroke in words.
    static func strokeLabel(_ stroke: String?) -> String {
        switch stroke {
        case "freestyle": String(localized: "Crawl")
        case "backstroke": String(localized: "Dos")
        case "breaststroke": String(localized: "Brasse")
        case "butterfly": String(localized: "Papillon")
        case "drill": String(localized: "Éducatif")
        case "im": String(localized: "4 nages")
        case "mixed": String(localized: "Mixte")
        default: String(localized: "Nage")
        }
    }

    /// « 45 s », « 1:44 ».
    static func clock(_ seconds: Double) -> String {
        let whole = Int(seconds.rounded())
        return whole < 60 ? "\(whole) s" : "\(whole / 60):\(String(format: "%02d", whole % 60))"
    }
}
