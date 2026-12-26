import SwiftUI

/// What else a session done has to say, a line each, opening its page.
struct SteelDoneDoors: View {
    let store: SteelDoneStore
    let recording: SteelRecording
    let small: String
    @State private var inner: Inner?

    private enum Inner: Hashable { case splits, routines }

    var body: some View {
        let routines = store.routines.flatMap { SessionRoutinesReadout.hasMoves($0) ? $0 : nil }
        let hasSplits = SteelSplits.hasSome(in: recording)
        if hasSplits || routines != nil {
            VStack(spacing: 0) {
                if hasSplits { door(.splits, String(localized: "Tes kilomètres")) }
                if let routines { door(.routines, String(localized: "Avant et après"), note: said(of: routines)) }
            }
            .padding(.top, 26)
            .steelPush(item: $inner) { page($0) }
        }
    }

    private func door(_ page: Inner, _ name: String, note: String? = nil) -> some View {
        Button { inner = page } label: {
            SteelItem(name: name, note: note) {
                Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).opacity(0.6)
            }
        }
        .buttonStyle(.plain)
    }

    private func said(of routines: V1SessionRoutines) -> String {
        let said: [V1RoutinePart: V1RoutineStatus?] = [.warmup: routines.warmup.routineStatus, .cooldown: routines.cooldown.routineStatus]
        return ActivityRoutinesReadout.line(routines, said: said.compactMapValues(\.self)).replacingOccurrences(of: " · ", with: ", ")
    }

    @ViewBuilder
    private func page(_ inner: Inner) -> some View {
        switch inner {
        case .splits: SteelSplitsPage(recording: recording, small: small)
        case .routines:
            if let routines = store.routines {
                SteelRoutinePage(routines: routines, small: small, sport: recording.detail.type) { store.mark($0, as: $1) }
            }
        }
    }
}

/// The session kilometre by kilometre, five at a time on a bike, as the shipped page cuts it.
enum SteelSplits {
    struct Row: Identifiable, Equatable {
        let id: Int
        let name: String
        let figure: String
        let heart: Double?
        /// How fast it was among the others, from 0 to 1.
        let rise: Double
    }

    /// Asked at every frame of a finger on the line: the splits themselves are only cut on their page.
    static func hasSome(in recording: SteelRecording) -> Bool {
        let type = recording.detail.type
        return type.supportsSplits && (recording.stream?.samples.last?.d ?? 0) > type.splitDistance
    }

    static func rows(of recording: SteelRecording) -> [Row] {
        let type = recording.detail.type
        let splits = ActivitySplit.make(samples: recording.stream?.samples ?? [], totalDuration: recording.detail.duration, segmentDistance: type.splitDistance)
        let scale = SteelMeasureReading.spread(of: splits.map { 1_000 / $0.paceSeconds }, least: 0.4)
        return splits.map { split in
            Row(
                id: split.id, name: split.distanceLabel,
                figure: type == .bike ? SteelMeasureWords.decimal(3_600 / split.paceSeconds) : SteelMeasureWords.clock(split.paceSeconds),
                heart: split.heartRate, rise: SteelMeasure.height(1_000 / split.paceSeconds, on: scale)
            )
        }
    }
}

struct SteelSplitsPage: View {
    private let rows: [SteelSplits.Row]
    private let unit: String
    private let small: String
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var typeSize

    init(recording: SteelRecording, small: String) {
        rows = SteelSplits.rows(of: recording)
        unit = recording.detail.type == .bike ? "km/h" : String(localized: "au kilomètre")
        self.small = small
    }

    var body: some View {
        SteelLeaf(small: small) {
            SteelHead(title: String(localized: "Tes kilomètres"), trailing: unit).padding(.top, 8).padding(.bottom, 6)
            ForEach(rows) { line($0) }
        }
    }

    private func line(_ row: SteelSplits.Row) -> some View {
        let isLarge = typeSize.isAccessibilitySize
        let layout = isLarge ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6)) : AnyLayout(HStackLayout(spacing: 14))
        return layout {
            Text(row.name).font(SteelType.note).foregroundStyle(SharpitColor.slate).frame(width: isLarge ? nil : 62, alignment: .leading)
            GeometryReader { proxy in
                Capsule().fill(SharpitColor.divider)
                Capsule().fill(SteelColor.line(0.40 + row.rise * 0.56, isDark: colorScheme == .dark)).frame(width: max(6, proxy.size.width * row.rise))
            }
            .frame(height: 6)
            VStack(alignment: isLarge ? .leading : .trailing, spacing: 1) {
                Text(row.figure).font(SteelType.row).monospacedDigit()
                if let heart = row.heart { Text("\(Int(heart.rounded())) battements").font(SteelType.caption).foregroundStyle(SharpitColor.slate) }
            }
            .lineLimit(1)
            .frame(width: isLarge ? nil : 92, alignment: .trailing)
        }
        .padding(.vertical, 8)
        .frame(minHeight: 52)
        .overlay(alignment: .bottom) { CliniqueDivider() }
        .accessibilityElement(children: .combine)
    }
}

/// The hour of a session; its end, its place and its weather are behind it.
struct SteelMomentLine: View {
    let detail: V1ActivityDetail
    @State private var isOpen = false

    var body: some View {
        let weather = detail.weather.map { V1ActivityWeather(rawValue: $0) }
        if ActivityMomentReadout.hasMore(durationSec: detail.duration, weather: weather) {
            Button { isOpen = true } label: {
                HStack(spacing: 6) {
                    Text(Self.hour(of: detail.date))
                    Image(systemName: "info.circle").accessibilityHidden(true)
                }
                .font(SteelType.note)
                .foregroundStyle(SharpitColor.slate)
                .frame(minHeight: 44)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityHint("Voir le lieu, la météo et l’heure de fin")
            .steelPopover(isPresented: $isOpen, width: 330) {
                let rows = ActivityMomentReadout.rows(date: detail.date, durationSec: detail.duration, weather: weather)
                VStack(spacing: 0) {
                    ForEach(rows) { row in
                        HStack(alignment: .firstTextBaseline, spacing: 12) {
                            Image(systemName: row.symbol).font(.system(size: 14, weight: .medium)).foregroundStyle(SharpitColor.slate).frame(width: 22).accessibilityHidden(true)
                            Text(row.label).font(SteelType.font(15, relativeTo: .subheadline)).foregroundStyle(SharpitColor.slate)
                            Spacer(minLength: 12)
                            Text(row.value).font(SteelType.font(15, weight: .semibold, relativeTo: .subheadline)).multilineTextAlignment(.trailing)
                        }
                        .padding(.vertical, 11)
                        .overlay(alignment: .bottom) { if row.id != rows.last?.id { CliniqueDivider() } }
                        .accessibilityElement(children: .combine)
                    }
                }
                .padding(.horizontal, 18).padding(.vertical, 6)
            }
        }
    }

    /// « 18 h 31 ».
    static func hour(of date: Date) -> String {
        let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
        return SteelWords.clock(Double(parts.hour ?? 0) + Double(parts.minute ?? 0) / 60)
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
