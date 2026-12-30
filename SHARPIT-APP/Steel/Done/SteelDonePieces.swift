import SwiftUI

/// What a sport is best read by beside its figures, each on its rule.
nonisolated enum SteelDoneRule {
    /// The load against a usual day; nil without one to stand against.
    @MainActor
    static func load(of recording: SteelRecording, usualDay: Double?) -> SteelWideRule? {
        guard let load = recording.detail.load, load > 0 else { return nil }
        // The server compared the load to that day's own usual: the athlete has changed since.
        let usual = recording.detail.loadImpact.flatMap { $0.ratio > 0 ? load / $0.ratio : nil } ?? usualDay
        return usual.flatMap { $0 > 0 ? SteelWideRule.load(load, usualDay: $0) : nil }
    }

    /// How far the heart left the pace by the end.
    @MainActor
    static func drift(of recording: SteelRecording) -> SteelWideRule? {
        guard ![.swim, .hike].contains(recording.detail.type), let drift = recording.stream?.analysis?.hr?.decouplingPct, drift.isFinite else { return nil }
        let note = switch abs(drift) {
        case ..<5: String(localized: "stable jusqu’au bout")
        case ..<10: String(localized: "il monte un peu sur la fin")
        default: String(localized: "il monte nettement sur la fin")
        }
        return SteelWideRule(
            name: String(localized: "Dérive du cœur"), value: "\(Int(drift.rounded())) %", note: note,
            place: min(0.98, max(0.02, drift / 15)), usual: 0...0.33, ink: .rose, isNamed: false
        )
    }

    /// Between the fastest and the slowest of the sets that were swum the same.
    @MainActor
    static func regularity(of recording: SteelRecording) -> SteelWideRule? {
        guard let sets = SteelSwimReading.mainSets(recording.swim), sets.count > 1 else { return nil }
        let paces = sets.compactMap(\.paceSecPer100m)
        guard let fast = paces.min(), let slow = paces.max() else { return nil }
        return SteelWideRule(
            name: String(localized: "Régularité"), value: "\(Int((slow - fast).rounded())) s", note: String(localized: "entre tes \(sets.count) blocs"),
            place: min(0.98, max(0.02, (slow - fast) / 24)), usual: 0...0.33, ink: .azure, isNamed: false
        )
    }

    @MainActor
    static func descent(of recording: SteelRecording) -> SteelWideRule? {
        guard recording.detail.type == .hike, let down = SteelDoneFacts.descent(of: recording), down > 50 else { return nil }
        let isHard = down >= 800
        return SteelWideRule(
            name: String(localized: "Descente"), value: "\(Int(down.rounded())) m", note: isHard ? String(localized: "tes cuisses le sentiront") : String(localized: "sans abîmer tes cuisses"),
            place: min(0.98, down / 1_450), usual: 0.14...0.5, ink: .hike, isNamed: false
        )
    }
}

/// How a zone is coloured and said.
nonisolated enum SteelZones {
    /// « 138 à 157 bpm ».
    static func range(_ zone: V1ActivityAnalysis.Zone, unit: String) -> String {
        guard let low = zone.min.map({ Int($0.rounded()) }) else { return zone.label }
        guard let high = zone.max.map({ Int($0.rounded()) }) else { return String(localized: "dès \(low)") + " " + unit }
        return (low <= 0 ? String(localized: "sous \(high)") : String(localized: "\(low) à \(high)")) + " " + unit
    }

    /// From bare steel to blue, whether the athlete's zones are five or seven.
    static func heats(_ count: Int) -> [Double] {
        let five = [0.34, 0.52, 0.67, 0.80, 1]
        guard count != 5, count > 1 else { return Array(five.prefix(max(count, 1))) }
        return (0..<count).map { index in
            let at = Double(index) / Double(count - 1) * 4
            let low = Int(at)
            return five[low] + (five[min(4, low + 1)] - five[low]) * (at - Double(low))
        }
    }
}

/// The pool seen from above: a lane a set, as long as it was swum, as deep a blue as it was fast.
struct SteelSwimLanes: View {
    let recording: SteelRecording
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let sets = recording.swim
        let longest = max(sets.map(\.distanceM).max() ?? 1, 1)
        let paces = sets.compactMap(\.paceSecPer100m)
        let (fast, slow) = (paces.min() ?? 0, paces.max() ?? 1)
        VStack(spacing: 8) {
            ForEach(sets) { set in
                let depth = set.paceSecPer100m.map { slow > fast ? (slow - $0) / (slow - fast) : 0.5 } ?? 0
                let note = SteelSwimReading.note(on: set)
                VStack(alignment: .leading, spacing: 5) {
                    HStack(alignment: .firstTextBaseline) {
                        Text("\(Int(set.distanceM)) m").font(SteelType.font(16, weight: depth > 0.5 ? .medium : .regular))
                        if let note { Text(note).font(SteelType.note).foregroundStyle(SharpitColor.slate) }
                        Spacer(minLength: 8)
                        Text(set.paceSecPer100m.map(SteelMeasureWords.clock) ?? "—").font(SteelType.font(16, weight: .medium))
                    }
                    .tracking(-0.3)
                    lane(share: set.distanceM / longest, depth: depth)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(Int(set.distanceM)) m")
                .accessibilityValue([set.paceSecPer100m.map { String(localized: "\(SteelMeasureWords.clock($0)) aux 100 mètres") }, note].compactMap(\.self).joined(separator: ", "))
            }
        }
    }

    private func lane(share: Double, depth: Double) -> some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(SharpitColor.divider)
                Capsule().fill(SportHue.swim.opacity(0.45 + 0.55 * depth)).frame(width: max(8, proxy.size.width * share))
            }
        }
        .frame(height: 8)
    }
}

nonisolated enum SteelSwimReading {
    /// « Crawl, 30 s de repos »: how the set was swum, and what came after it.
    static func note(on set: SwimInterval) -> String? {
        let parts = [set.stroke.map(SwimReadout.strokeLabel), set.restSec > 0 ? String(localized: "\(SwimReadout.clock(set.restSec)) de repos") : nil].compactMap(\.self)
        return parts.isEmpty ? nil : parts.joined(separator: ", ")
    }

    /// The sets that make the session: the distance swum most often in a row, at a pace of work.
    static func mainSets(_ sets: [SwimInterval]) -> [SwimInterval]? {
        let same = Dictionary(grouping: sets.filter { $0.distanceM >= 50 }) { Int($0.distanceM) }
        // A warm-up of the same length is swum well slower: it says nothing of how even the work was.
        let work = same.values.map { sets in
            let fast = sets.compactMap(\.paceSecPer100m).min() ?? 0
            return sets.filter { ($0.paceSecPer100m ?? .infinity) <= fast * 1.08 }
        }
        return work.filter { $0.count > 1 }.max { $0.reduce(0) { $0 + $1.distanceM } < $1.reduce(0) { $0 + $1.distanceM } }
    }
}

/// The figures the measures leave out. The load has its rule and the effort its answer, further down.
nonisolated enum SteelDoneFacts {
    /// To the second; a race says how it went against its aim.
    static func length(of detail: V1ActivityDetail) -> String? {
        detail.raceAnalysis?.total.deltaSec == nil ? detail.duration.map(SteelMeasureWords.clock) : SteelRace.length(of: detail)
    }

    /// Every figure of the page, in its order.
    @MainActor
    static func all(of recording: SteelRecording) -> [(value: String, name: String)] {
        (length(of: recording.detail).map { [($0, String(localized: "durée"))] } ?? []) + recording.measures.map { ($0.total, $0.unit) } + recording.figures + facts(of: recording)
    }

    @MainActor
    static func facts(of recording: SteelRecording) -> [(value: String, name: String)] {
        let detail = recording.detail
        let samples = recording.stream?.samples ?? []
        let shown = Set(recording.measures.map(\.kind))
        var facts: [(value: String, name: String)] = []
        func add(_ value: Double?, _ name: String, _ words: (Double) -> String = { "\(Int($0.rounded()))" }) {
            if let value, value.isFinite, value > 0 { facts.append((words(value), name)) }
        }
        if !shown.contains(.power) { add(detail.avgPower, String(localized: "puissance")) { "\(Int($0.rounded())) W" } }
        add(recording.stream?.analysis?.power?.normalized, String(localized: "normalisée")) { "\(Int($0.rounded())) W" }
        if !shown.contains(.cadence) { add(detail.avgCadence ?? detail.cadence, detail.type == .bike ? String(localized: "tours par minute") : String(localized: "pas par minute")) }
        add(samples.compactMap(\.hr).max(), String(localized: "battements max"))
        if detail.type == .hike { add(descent(of: recording), String(localized: "de descente")) { "\(Int($0.rounded())) m" } }
        if detail.type == .swim {
            add(detail.swolf, "swolf")
            add(Double(detail.swimLengths.filter(\.active).count), String(localized: "longueurs"))
        }
        add(detail.calories, String(localized: "dépensées")) { "\(Int($0.rounded())) kcal" }
        // Said above already for a sport that has figures of its own.
        guard !recording.figures.isEmpty else { return facts }
        return facts.filter { ![String(localized: "battements max"), String(localized: "dépensées")].contains($0.name) }
    }

    /// Metres lost, small shakes of the altimeter left out.
    static func descent(of recording: SteelRecording) -> Double? {
        guard let heights = recording.measures.first(where: { $0.kind == .climb })?.values, heights.count > 1 else { return nil }
        return zip(heights, heights.dropFirst()).reduce(0) { $0 + max(0, $1.0 - $1.1) }
    }
}
