import SwiftUI

/// Nine weeks, done against asked: a warm column for what was done, a dark notch for what was asked.
/// A touch opens that week.
struct SteelWeekColumns: View {
    let totals: [Int: PlanWeekTotals]
    let shown: Int
    let weekStart: (Int) -> Date
    let choose: (Int) -> Void

    @State private var isByLoad = false
    @Namespace private var glass

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 7) {
                Text("Fait et prévu").font(SteelType.label).opacity(0.85)
                GlassWord(isByLoad ? String(localized: "en charge") : String(localized: "en temps"), size: 17) {
                    withAnimation(.smooth(duration: 0.5)) { isByLoad.toggle() }
                }
                Spacer(minLength: 0)
                Text(sum(of: shown)).font(SteelType.font(17, weight: .medium)).contentTransition(.numericText()).lineLimit(1).minimumScaleFactor(0.7)
            }
            HStack(spacing: 0) {
                ForEach(SteelWeeksStore.offsets, id: \.self) { offset in
                    Button { choose(offset) } label: { column(offset) }
                        .buttonStyle(.plain)
                        .background {
                            if offset == shown {
                                Color.clear.glassEffect(.regular.interactive(), in: .rect(cornerRadius: 19)).matchedGeometryEffect(id: "week", in: glass)
                            }
                        }
                        .accessibilityLabel("Semaine du \(name(of: offset))")
                        .accessibilityValue(sum(of: offset))
                        .accessibilityAddTraits(offset == shown ? .isSelected : [])
                }
            }
        }
    }

    private func column(_ offset: Int) -> some View {
        let figures = figures(of: offset)
        return VStack(spacing: 6) {
            WeekColumn(asked: figures.asked / top, done: figures.done / top).frame(height: 96)
            Text(offset % 2 == shown % 2 ? shortName(of: offset) : " ")
                .font(SteelType.font(12, relativeTo: .caption))
                .opacity(offset == shown ? 1 : 0.76)
                .fixedSize()
                .dynamicTypeSize(...DynamicTypeSize.xxLarge) // nine columns share the width
        }
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity)
        .contentShape(.rect)
    }

    private func figures(of offset: Int) -> (asked: Double, done: Double) {
        guard let week = totals[offset] else { return (0, 0) }
        return isByLoad ? (week.totalLoad, week.doneLoad) : (Double(week.totalMinutes), Double(week.doneMinutes))
    }

    /// The tallest week fills the height.
    private var top: Double {
        max(1, SteelWeeksStore.offsets.map { figures(of: $0) }.map { max($0.asked, $0.done) }.max() ?? 1)
    }

    private func sum(of offset: Int) -> String {
        let week = figures(of: offset)
        guard week.asked > 0 || week.done > 0 else { return String(localized: "rien de prévu") }
        let say = { (value: Double) in isByLoad ? "\(Int(value.rounded()))" : SteelWords.duration(Int(value)) }
        if week.done == 0 { return isByLoad ? String(localized: "\(say(week.asked)) prévus") : String(localized: "\(say(week.asked)) prévues") }
        return String(localized: "\(say(week.done)) sur \(say(week.asked))")
    }

    private func name(of offset: Int) -> String {
        weekStart(offset).formatted(.dateTime.day().month(.wide).locale(AppLanguage.locale))
    }

    private func shortName(of offset: Int) -> String { weekStart(offset).formatted(.dateTime.day().month(.abbreviated).locale(AppLanguage.locale)) }
}

private struct WeekColumn: View, Animatable {
    var asked: Double
    var done: Double
    var animatableData: AnimatablePair<Double, Double> {
        get { .init(asked, done) }
        set { (asked, done) = (newValue.first, newValue.second) }
    }

    var body: some View {
        Canvas { context, size in
            let middle = size.width / 2, foot = size.height - 3
            func line(_ from: CGPoint, _ to: CGPoint) -> Path { Path { $0.move(to: from); $0.addLine(to: to) } }
            func height(_ share: Double) -> CGFloat { foot - (size.height - 6) * share }
            let base = CGPoint(x: middle, y: foot)
            context.stroke(line(base, CGPoint(x: middle, y: 3)), with: .color(.primary.opacity(0.13)), style: StrokeStyle(lineWidth: 2, lineCap: .round))
            if done > 0.004 {
                let warm = Gradient(colors: [0.46, 0.68, 0.84, 0.95].map(SteelColor.heat))
                context.stroke(
                    line(base, CGPoint(x: middle, y: height(done))),
                    with: .linearGradient(warm, startPoint: CGPoint(x: 0, y: size.height), endPoint: .zero),
                    style: StrokeStyle(lineWidth: 5, lineCap: .round)
                )
            }
            if asked > 0.004 {
                let y = height(asked)
                context.stroke(line(CGPoint(x: middle - 9, y: y), CGPoint(x: middle + 9, y: y)), with: .color(.primary), style: StrokeStyle(lineWidth: 2.4, lineCap: .round))
            }
        }
        .accessibilityHidden(true)
    }
}
