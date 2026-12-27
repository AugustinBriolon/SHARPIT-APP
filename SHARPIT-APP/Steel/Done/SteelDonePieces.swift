import SwiftUI

/// What was done, as a warm line on a thin groove; the notch is what it is compared to.
struct SteelVersusRow: View {
    let versus: SteelVersus
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4)) : AnyLayout(HStackLayout(spacing: 10))
        layout {
            Text(versus.name).font(SteelType.note).foregroundStyle(SharpitColor.slate).frame(width: typeSize.isAccessibilitySize ? nil : 122, alignment: .leading)
            Groove(done: versus.doneShare, reference: versus.referenceShare, heat: versus.heat).frame(height: 20)
            HStack(alignment: .firstTextBaseline, spacing: 0) {
                Text(versus.done).font(SteelType.font(16, weight: .medium))
                Text(verbatim: " / \(versus.reference)").font(SteelType.caption).foregroundStyle(SharpitColor.slate)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .frame(width: typeSize.isAccessibilitySize ? nil : 92, alignment: .trailing)
        }
        .frame(minHeight: 32)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(versus.name)
        .accessibilityValue(String(localized: "\(versus.done) pour \(versus.reference)"))
    }

    private struct Groove: View, Animatable {
        var done: Double
        var reference: Double
        let heat: Double
        @Environment(\.colorScheme) private var colorScheme

        var animatableData: AnimatablePair<Double, Double> {
            get { .init(done, reference) }
            set { (done, reference) = (newValue.first, newValue.second) }
        }

        var body: some View {
            Canvas { context, size in
                func x(_ share: Double) -> CGFloat { 2 + (size.width - 4) * share }
                func line(_ from: CGPoint, _ to: CGPoint, _ color: Color, _ width: CGFloat) {
                    context.stroke(Path { $0.move(to: from); $0.addLine(to: to) }, with: .color(color), style: StrokeStyle(lineWidth: width, lineCap: .round))
                }
                let y = size.height / 2
                line(CGPoint(x: x(0), y: y), CGPoint(x: x(1), y: y), SharpitColor.foreground.opacity(0.14), 2)
                if done > 0.01 { line(CGPoint(x: x(0), y: y), CGPoint(x: x(done), y: y), SteelColor.line(heat, isDark: colorScheme == .dark), 4) }
                line(CGPoint(x: x(reference), y: y - 8), CGPoint(x: x(reference), y: y + 8), .primary, 2.4)
            }
        }
    }
}

/// The load against a usual day, and what the sport is best read by beside it.
struct SteelDoneRules: View {
    let recording: SteelRecording
    let usualDay: Double?

    var body: some View {
        HStack(alignment: .top, spacing: 26) {
            if let load = recording.detail.load, load > 0 {
                if let usual, usual > 0 {
                    SteelWideRule.load(load, usualDay: usual)
                } else {
                    SteelFigure(name: String(localized: "Charge"), value: "\(Int(load.rounded()))")
                }
            }
            if let other { other }
            // Alone, a rule keeps half the width it has beside another.
            if (recording.detail.load ?? 0) <= 0 || other == nil { Color.clear.frame(maxWidth: .infinity, maxHeight: 1) }
        }
    }

    /// The server compared the load to that day's own usual: the athlete has changed since.
    private var usual: Double? {
        recording.detail.loadImpact.flatMap { impact in recording.detail.load.flatMap { impact.ratio > 0 ? $0 / impact.ratio : nil } } ?? usualDay
    }

    private var other: SteelWideRule? {
        if recording.detail.type == .swim { return regularity }
        if recording.detail.type == .hike { return descent }
        guard let drift = recording.stream?.analysis?.hr?.decouplingPct, drift.isFinite else { return nil }
        let note = switch abs(drift) {
        case ..<5: String(localized: "stable jusqu’au bout")
        case ..<10: String(localized: "il monte un peu sur la fin")
        default: String(localized: "il monte nettement sur la fin")
        }
        return SteelWideRule(
            name: String(localized: "Dérive du cœur"), value: "\(Int(drift.rounded())) %", note: note,
            place: min(0.98, max(0.02, drift / 15)), usual: 0...0.33, ink: .azure
        )
    }

    /// Between the fastest and the slowest of the sets that were swum the same.
    private var regularity: SteelWideRule? {
        guard let sets = SteelSwimReading.mainSets(recording.swim), sets.count > 1 else { return nil }
        let paces = sets.compactMap(\.paceSecPer100m)
        guard let fast = paces.min(), let slow = paces.max() else { return nil }
        return SteelWideRule(
            name: String(localized: "Régularité"), value: "\(Int((slow - fast).rounded())) s", note: String(localized: "entre tes \(sets.count) blocs"),
            place: min(0.98, max(0.02, (slow - fast) / 24)), usual: 0...0.33, ink: .azure
        )
    }

    private var descent: SteelWideRule? {
        guard let down = SteelDoneFacts.descent(of: recording), down > 50 else { return nil }
        let isHard = down >= 800
        return SteelWideRule(
            name: String(localized: "Descente"), value: "\(Int(down.rounded())) m", note: isHard ? String(localized: "tes cuisses le sentiront") : String(localized: "sans abîmer tes cuisses"),
            place: min(0.98, down / 1_450), usual: 0.14...0.5, ink: .gold
        )
    }
}

/// Time in each zone, poured in one bar as wide as the session, each zone told under it with its values.
struct SteelZones: View {
    let recording: SteelRecording
    /// A ride with power reads on both; the power comes first.
    @State private var wantsPulse = false
    @Environment(\.colorScheme) private var colorScheme

    private var areOfPower: Bool { !recording.powerZones.isEmpty && !wantsPulse }

    var body: some View {
        let zones = areOfPower ? recording.powerZones : recording.heartZones
        let heats = Self.heats(zones.count), whole = max(1, zones.reduce(0) { $0 + $1.seconds })
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                SteelHead(title: String(localized: "Tes zones"))
                if !recording.powerZones.isEmpty, !recording.heartZones.isEmpty {
                    Picker("Tes zones", selection: $wantsPulse.animation(.snappy)) {
                        Text("Puissance").tag(false)
                        Text("Cœur").tag(true)
                    }
                    .pickerStyle(.segmented).fixedSize()
                }
            }
            SteelTrack(parts: zones.enumerated().map { .init(amount: $1.seconds, color: SteelColor.line(heats[$0], isDark: colorScheme == .dark)) }).padding(.top, 12)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 64), spacing: 4, alignment: .topLeading)], alignment: .leading, spacing: 14) {
                ForEach(Array(zones.enumerated()), id: \.element.id) { index, zone in told(index, zone, heat: heats[index], share: zone.seconds / whole) }
            }
            .padding(.top, 12)
        }
    }

    private func told(_ index: Int, _ zone: V1ActivityAnalysis.Zone, heat: Double, share: Double) -> some View {
        let isEmpty = zone.seconds < 30
        return VStack(alignment: .leading, spacing: 1) {
            HStack(spacing: 5) {
                Circle().fill(SteelColor.line(heat, isDark: colorScheme == .dark)).frame(width: 7, height: 7)
                Text("Zone \(index + 1)")
            }
            .font(SteelType.caption).foregroundStyle(SharpitColor.slate)
            Text(isEmpty ? "0" : SteelWords.duration(max(1, Int((zone.seconds / 60).rounded())))).font(SteelType.font(17, weight: .semibold, relativeTo: .headline)).tracking(-0.4)
            Text("\(Int((share * 100).rounded())) %").font(SteelType.caption).foregroundStyle(SharpitColor.slate)
            Text(range(zone)).font(SteelType.caption).foregroundStyle(SharpitColor.slate)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .monospacedDigit()
        .opacity(isEmpty ? 0.5 : 1)
        .accessibilityElement(children: .combine)
    }

    /// Bare: the head says whether they are watts or beats.
    private func range(_ zone: V1ActivityAnalysis.Zone) -> String {
        guard let low = zone.min.map({ Int($0.rounded()) }) else { return zone.label }
        guard let high = zone.max.map({ Int($0.rounded()) }) else { return String(localized: "dès \(low)") }
        return low <= 0 ? String(localized: "sous \(high)") : String(localized: "\(low) à \(high)")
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

    /// « Tempo, 7,4 km en 40:12. »
    static func sentence(of recording: SteelRecording) -> String {
        let detail = recording.detail, name = detail.said.name
        // A figure never leaves its unit, nor the time its « en ».
        func bound(_ figure: String) -> String {
            [" h ", " h", " km", " m", " min"].reduce(figure) { $0.replacingOccurrences(of: $1, with: $1.replacingOccurrences(of: " ", with: "\u{a0}")) }
        }
        let distance = recording.measures.first { $0.kind == .distance }.map { bound($0.total) }
        return switch (distance, length(of: detail).map(bound)) {
        case (let distance?, let length?): String(localized: "\(name), \(distance) en \(length).").replacingOccurrences(of: " \(length)", with: "\u{a0}\(length)")
        case (nil, let said?), (let said?, nil): "\(name), \(said)."
        case (nil, nil): "\(name)."
        }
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
