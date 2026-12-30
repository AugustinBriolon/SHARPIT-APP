import SwiftUI

/// What a sport is best read by beside its figures.
nonisolated enum SteelDoneRule {
    /// The load against a usual day, « 1,6 »; nil without one to stand against.
    static func loadRatio(of recording: SteelRecording, usualDay: Double?) -> Double? {
        guard let load = recording.detail.load, load > 0 else { return nil }
        // The server compared the load to that day's own usual: the athlete has changed since.
        if let ratio = recording.detail.loadImpact?.ratio, ratio > 0 { return ratio }
        return usualDay.flatMap { $0 > 0 ? load / $0 : nil }
    }

    /// A hike's way down, and what the legs will say of it.
    static func descent(of recording: SteelRecording) -> (metres: Int, note: String)? {
        guard recording.detail.type == .hike, let down = SteelDoneFacts.descent(of: recording), down > 50 else { return nil }
        return (Int(down.rounded()), down >= 800 ? String(localized: "Tes cuisses le sentiront un jour ou deux.") : String(localized: "Sans abîmer tes cuisses."))
    }
}

/// How a zone is coloured and said.
nonisolated enum SteelZones {
    /// « 138–157 »: the card says the unit.
    static func range(_ zone: V1ActivityAnalysis.Zone) -> String {
        guard let low = zone.min.map({ Int($0.rounded()) }) else { return zone.label }
        guard let high = zone.max.map({ Int($0.rounded()) }) else { return "> \(low)" }
        return low <= 0 ? "< \(high)" : "\(low)–\(high)"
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

/// A swim's sets, the longer the bar the faster the set.
struct SteelSwimLanes: View {
    let recording: SteelRecording

    var body: some View {
        let paces = recording.swim.compactMap(\.paceSecPer100m), fast = paces.min() ?? 0, slow = paces.max() ?? 1
        VStack(spacing: SharpitSpacing.sm) {
            ForEach(recording.swim) { set in
                // Every set was swum: the slowest still fills half its lane.
                let share = set.paceSecPer100m.map { slow > fast ? 0.55 + 0.4 * (slow - $0) / (slow - fast) : 0.8 } ?? 0
                SteelBarRow(name: "\(Int(set.distanceM)) m", share: share, color: SportHue.swim, figure: set.paceSecPer100m.map(SteelMeasureWords.clock) ?? "—")
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(Int(set.distanceM)) m")
                    .accessibilityValue([set.paceSecPer100m.map { String(localized: "\(SteelMeasureWords.clock($0)) aux 100 mètres") }, SteelSwimReading.note(on: set)].compactMap(\.self).joined(separator: ", "))
            }
        }
    }
}

nonisolated enum SteelSwimReading {
    /// « Crawl, 30 s de repos »: how the set was swum, and what came after it.
    static func note(on set: SwimInterval) -> String? {
        let parts = [set.stroke.map(SwimReadout.strokeLabel), set.restSec > 0 ? String(localized: "\(SwimReadout.clock(set.restSec)) de repos") : nil].compactMap(\.self)
        return parts.isEmpty ? nil : parts.joined(separator: ", ")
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
