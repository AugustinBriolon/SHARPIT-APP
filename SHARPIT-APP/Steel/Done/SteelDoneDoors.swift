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
                SteelDoneCard(title: String(localized: "Avant et après")) {
                    Text(said(of: routines)).font(SteelType.label).fixedSize(horizontal: false, vertical: true)
                } accessory: { SteelPoint() }
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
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

/// Every kilometre as a bar, the longer the faster, with what it cost beside it.
struct SteelKilometres: View {
    let recording: SteelRecording
    /// The sport's hue.
    let color: Color
    @State private var step: Double?
    /// Cut again only for another stretch: the recording holds the usual one.
    @State private var others: [SteelSplits.Row]?

    var body: some View {
        let rows = others ?? recording.splits, steps = SteelSplits.steps(of: recording), isRide = recording.detail.type == .bike
        let hasWatts = isRide && rows.contains { $0.watts != nil }, hasHeart = rows.contains { $0.heart != nil }
        SteelDoneCard {
            VStack(spacing: SharpitSpacing.sm) {
                ForEach(rows) { split in
                    SteelBarRow(
                        // The slowest was run too: only what sets them apart is stretched.
                        name: split.name, share: 0.45 + 0.5 * split.rise, color: color, figure: split.figure,
                        beside: hasWatts ? split.watts.map(whole) ?? "—" : hasHeart ? split.heart.map(whole) ?? "—" : nil
                    )
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(String(localized: "Kilomètre \(split.name)"))
                    .accessibilityValue([split.figure, split.heart.map { String(localized: "\(whole($0)) battements") }, split.watts.map { "\(whole($0)) W" }, "\(whole(split.climb)) m +"].compactMap(\.self).joined(separator: ", "))
                }
            }
        } accessory: {
            // The name leads the row: it is also how the stretch is chosen.
            HStack {
                name(steps)
                Spacer(minLength: 8)
                Text(verbatim: (isRide ? "km/h" : "/km") + (hasWatts ? ", W" : hasHeart ? ", bpm" : ""))
            }
        }
    }

    @ViewBuilder
    private func name(_ steps: [Double]) -> some View {
        let shown = step ?? steps[0], title = Text(Self.said(shown)).font(SteelType.font(14, weight: .semibold, relativeTo: .subheadline))
        if steps.count > 1 {
            Menu {
                Picker("Découpage", selection: Binding(get: { shown }, set: cut)) { ForEach(steps, id: \.self) { Text(Self.said($0)).tag($0) } }
            } label: {
                HStack(spacing: 4) { title; Image(systemName: "chevron.up.chevron.down").font(.system(size: 10, weight: .semibold)) }.frame(minHeight: 44).contentShape(.rect)
            }
            .buttonStyle(.plain).padding(.vertical, -SharpitSpacing.sm)
        } else { title }
    }

    private static func said(_ step: Double) -> String { step <= 1_000 ? String(localized: "Kilomètres") : String(localized: "Par \(Int(step / 1_000)) km") }

    private func whole(_ value: Double) -> String { "\(Int(value.rounded()))" }

    private func cut(_ next: Double) {
        step = next
        others = next == SteelSplits.steps(of: recording)[0] ? nil : SteelSplits.rows(of: recording.detail, samples: recording.stream?.samples ?? [], step: next)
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
