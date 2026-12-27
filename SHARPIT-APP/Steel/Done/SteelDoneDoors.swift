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

/// The session kilometre by kilometre, five at a time on a bike, as the shipped page cuts it.
nonisolated enum SteelSplits {
    struct Row: Identifiable, Equatable, Sendable {
        let id: Int
        let name: String
        let figure: String
        let heart: Double?
        /// How fast it was among the others, from 0 to 1.
        let rise: Double
    }

    /// Empty for a sport that is not cut, or a session shorter than one stretch.
    static func rows(of detail: V1ActivityDetail, samples: [V1ActivityStreamSample]) -> [Row] {
        let type = detail.type
        guard type.supportsSplits, (samples.last?.d ?? 0) > type.splitDistance else { return [] }
        let splits = ActivitySplit.make(samples: samples, totalDuration: detail.duration, segmentDistance: type.splitDistance)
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

/// Every kilometre on the page itself, a thin line each: how fast, and the heart that went with it.
struct SteelKilometres: View {
    let rows: [SteelSplits.Row]
    let type: V1ActivityType
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SteelHead(title: String(localized: "Tes kilomètres"), trailing: type == .bike ? "km/h" : String(localized: "au kilomètre")).padding(.bottom, 6)
            ForEach(rows) { line($0) }
        }
    }

    private func line(_ row: SteelSplits.Row) -> some View {
        let isLarge = typeSize.isAccessibilitySize
        let layout = isLarge ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6)) : AnyLayout(HStackLayout(spacing: 12))
        return layout {
            Text(row.name).font(SteelType.note).foregroundStyle(SharpitColor.slate).frame(width: isLarge ? nil : 58, alignment: .leading)
            GeometryReader { proxy in
                Capsule().fill(SharpitColor.divider)
                Capsule().fill(SteelColor.line(0.40 + row.rise * 0.56, isDark: colorScheme == .dark)).frame(width: max(6, proxy.size.width * row.rise))
            }
            .frame(height: 6)
            Text(row.figure).font(SteelType.row).frame(width: isLarge ? nil : 54, alignment: .trailing)
            if let heart = row.heart {
                HStack(spacing: 4) {
                    Image(systemName: "heart.fill").font(.system(size: 9)).accessibilityHidden(true)
                    Text(verbatim: "\(Int(heart.rounded()))").accessibilityLabel("\(Int(heart.rounded())) battements")
                }
                .font(SteelType.note).foregroundStyle(SharpitColor.slate)
                .frame(width: isLarge ? nil : 44, alignment: .trailing)
            }
        }
        .monospacedDigit()
        .lineLimit(1)
        .padding(.vertical, isLarge ? 8 : 0)
        .frame(minHeight: 36)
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
