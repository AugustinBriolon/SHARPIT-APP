import SwiftUI

/// The routines around a session, a line that opens their page.
struct SteelDoneDoors: View {
    let store: SteelDoneStore
    let recording: SteelRecording
    let small: String
    @State private var isOpen: Bool?

    var body: some View {
        if let routines = store.routines, SessionRoutinesReadout.hasMoves(routines) {
            Button { isOpen = true } label: {
                SteelItem(name: String(localized: "Avant et après"), note: said(of: routines)) {
                    Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).opacity(0.6)
                }
            }
            .buttonStyle(.plain)
            .padding(.top, 26)
            .steelPush(item: $isOpen) { _ in
                SteelRoutinePage(routines: routines, small: small, sport: recording.detail.type) { store.mark($0, as: $1) }
            }
        }
    }

    private func said(of routines: V1SessionRoutines) -> String {
        let said: [V1RoutinePart: V1RoutineStatus?] = [.warmup: routines.warmup.routineStatus, .cooldown: routines.cooldown.routineStatus]
        return ActivityRoutinesReadout.line(routines, said: said.compactMapValues(\.self)).replacingOccurrences(of: " · ", with: ", ")
    }
}

/// The session kilometre by kilometre, or by longer stretches.
nonisolated enum SteelSplits {
    struct Row: Identifiable, Equatable, Sendable {
        let id: Int
        let name: String
        let figure: String
        let heart: Double?
        let watts: Double?
        let climb: Double
        /// How fast it was among the others, from 0 to 1.
        let rise: Double
    }

    /// The stretches offered, in metres: the first is the one shown.
    static func steps(of recording: SteelRecording) -> [Double] {
        let steps: [Double] = recording.detail.type == .bike ? [5_000, 10_000] : [1_000, 5_000]
        return steps.filter { $0 == steps[0] || (recording.stream?.samples.last?.d ?? 0) > $0 }
    }

    /// Empty for a sport that is not cut, or a session shorter than one stretch.
    static func rows(of detail: V1ActivityDetail, samples: [V1ActivityStreamSample], step: Double? = nil) -> [Row] {
        let type = detail.type, step = step ?? type.splitDistance
        guard type.supportsSplits, (samples.last?.d ?? 0) > step else { return [] }
        let splits = ActivitySplit.make(samples: samples, totalDuration: detail.duration, segmentDistance: step)
        let scale = SteelMeasureReading.spread(of: splits.map { 1_000 / $0.paceSeconds }, least: 0.4)
        return splits.map { split in
            let watts = samples.filter { $0.d >= Double(split.id) * step && $0.d < Double(split.id + 1) * step }.compactMap(\.watts)
            return Row(
                id: split.id, name: split.distanceLabel.replacingOccurrences(of: " km", with: ""),
                figure: type == .bike ? SteelMeasureWords.decimal(3_600 / split.paceSeconds) : SteelMeasureWords.clock(split.paceSeconds),
                heart: split.heartRate, watts: watts.isEmpty ? nil : watts.reduce(0, +) / Double(watts.count), climb: split.elevationGain,
                rise: SteelMeasure.height(1_000 / split.paceSeconds, on: scale)
            )
        }
    }
}

/// Every kilometre in a table: its pace in a bar as long as it was fast, then what it cost.
struct SteelKilometres: View {
    let recording: SteelRecording
    @State private var step: Double?
    /// Cut again only for another stretch: the recording holds the usual one.
    @State private var others: [SteelSplits.Row]?
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let rows = others ?? recording.splits, steps = SteelSplits.steps(of: recording)
        let hasHeart = rows.contains { $0.heart != nil }, hasWatts = rows.contains { $0.watts != nil }
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                SteelHead(title: String(localized: "Tes kilomètres"))
                if steps.count > 1 {
                    Picker("Découpage", selection: Binding(get: { step ?? steps[0] }, set: cut)) {
                        ForEach(steps, id: \.self) { Text(verbatim: "\(Int($0 / 1_000)) km").tag($0) }
                    }
                    .pickerStyle(.segmented).fixedSize()
                }
            }
            .padding(.bottom, 8)
            row(name: "km", heart: hasHeart ? "bpm" : nil, watts: hasWatts ? "W" : nil, climb: "m +") {
                Text(verbatim: recording.detail.type == .bike ? "km/h" : "/km").frame(maxWidth: .infinity, alignment: .leading).padding(.leading, 8)
            }
            .font(SteelType.caption).foregroundStyle(SharpitColor.slate)
            .accessibilityHidden(true)
            ForEach(rows) { split in
                row(
                    name: split.name, heart: hasHeart ? split.heart.map(whole) ?? "—" : nil, watts: hasWatts ? split.watts.map(whole) ?? "—" : nil, climb: whole(split.climb)
                ) { bar(split) }
                .font(SteelType.font(15, relativeTo: .subheadline))
                .frame(minHeight: 38)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(String(localized: "Kilomètre \(split.name)"))
                .accessibilityValue([split.figure, split.heart.map { String(localized: "\(whole($0)) battements") }, split.watts.map { "\(whole($0)) W" }].compactMap(\.self).joined(separator: ", "))
            }
        }
        .monospacedDigit()
        .dynamicTypeSize(...DynamicTypeSize.accessibility1) // a table: larger, its columns would no longer stand side by side
    }

    private func whole(_ value: Double) -> String { "\(Int(value.rounded()))" }

    private func cut(_ next: Double) {
        step = next
        others = next == SteelSplits.steps(of: recording)[0] ? nil : SteelSplits.rows(of: recording.detail, samples: recording.stream?.samples ?? [], step: next)
    }

    private func row(name: String, heart: String?, watts: String?, climb: String, @ViewBuilder pace: () -> some View) -> some View {
        let column: CGFloat = typeSize.isAccessibilitySize ? 54 : 38
        return HStack(spacing: 8) {
            Text(name).frame(width: column, alignment: .leading)
            pace()
            if let heart { Text(heart).frame(width: column, alignment: .trailing) }
            if let watts { Text(watts).frame(width: column, alignment: .trailing) }
            Text(climb).frame(width: column, alignment: .trailing)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
    }

    private func bar(_ split: SteelSplits.Row) -> some View {
        GeometryReader { proxy in
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(SteelColor.line(0.40 + split.rise * 0.56, isDark: colorScheme == .dark).opacity(0.3))
                .frame(width: max(54, proxy.size.width * (0.35 + 0.65 * split.rise)))
                .overlay(alignment: .leading) { Text(split.figure).font(SteelType.font(15, weight: .semibold, relativeTo: .subheadline)).padding(.leading, 8) }
        }
        .frame(height: 28)
    }
}

/// How the athlete felt, asked the same way after a session and after a brick.
struct SteelFeelingAsk: View {
    let feeling: SessionFeeling?
    var size: CGFloat = 26
    let answer: (SessionFeeling) -> Void

    var body: some View {
        SteelWordFlow {
            SteelSentence(String(localized: "Tu t’es senti"), size: size)
            GlassFaces(
                name: String(localized: "Ton ressenti"), text: feeling?.storedValue.lowercasedFirst.appending(".") ?? String(localized: "comment ?"), faces: .feelings,
                chosen: feeling.flatMap { SessionFeeling.allCases.firstIndex(of: $0) }, size: size
            ) { place in withAnimation(.snappy) { answer(SessionFeeling.allCases[place]) } }
        }
    }
}
