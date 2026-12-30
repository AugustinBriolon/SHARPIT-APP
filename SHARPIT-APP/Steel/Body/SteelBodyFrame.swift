import SwiftUI

// One frame for the pages of a day's body — sleep, recovery, effort (approved on mock-ups, 2026-12-26): the
// answer, what explains it, what to do, then the time behind.

/// The answer: one figure, large, and what it means beside it.
struct SteelAnswer<Says: View>: View {
    let value: String
    var of: String?
    @ViewBuilder let says: Says

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(value).font(SteelType.font(52, weight: .semibold, relativeTo: .largeTitle)).tracking(-2)
                if let of { Text(of).font(SteelType.font(19, relativeTo: .title3)).foregroundStyle(SharpitColor.slate) }
                Spacer(minLength: 8)
                SteelCredit()
            }
            .lineLimit(1).minimumScaleFactor(0.6)
            says
        }
        .padding(.top, SharpitSpacing.xs)
    }
}

/// One thing that explains the answer: its name, its figure, where it stands, what it is read against.
struct SteelCause: View {
    let name: String
    let value: String
    let note: String
    let place: Double?
    let usual: ClosedRange<Double>
    let ink: SteelInk

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline) {
                Text(name).font(SteelType.font(16, weight: .medium))
                Spacer(minLength: 12)
                Text(value).font(SteelType.font(16, weight: .semibold)).contentTransition(.numericText())
            }
            SteelMarks(ink: ink.color, place: place, usual: usual).frame(height: 18)
            if !note.isEmpty { Text(note).font(SteelType.caption).foregroundStyle(SharpitColor.slate) }
        }
        .padding(.vertical, 12)
        .accessibilityElement(children: .combine)
    }
}

/// A named part of the page.
struct SteelPart<Content: View>: View {
    let title: String
    var trailing: String?
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SteelHead(title: title, trailing: trailing)
            content
        }
        .padding(.top, SharpitSpacing.xl)
    }
}

/// A line that opens what is behind it.
struct SteelSetting: View {
    let name: String
    let value: String

    var body: some View {
        SteelItem(name: name) {
            HStack(spacing: 8) {
                Text(value).font(SteelType.font(16)).foregroundStyle(SharpitColor.slate)
                Image(systemName: "chevron.up.chevron.down").font(.system(size: 11, weight: .semibold)).foregroundStyle(SharpitColor.slate)
            }
        }
    }
}

/// The night on one line: each stage has its name, its time and its share of the night on the same row, and the
/// blocks are tied, so the eye follows the sleeper down and up.
struct SteelNightStair: View {
    let course: SteelNightCourse
    let stages: V1SleepStages
    @ScaledMetric(relativeTo: .callout) private var row: CGFloat = 46
    @ScaledMetric(relativeTo: .callout) private var names: CGFloat = 92

    var body: some View {
        HStack(spacing: 12) {
            VStack(spacing: 0) {
                ForEach(SteelNightCourse.Depth.allCases, id: \.self) { depth in
                    VStack(alignment: .leading, spacing: 0) {
                        Text(depth.minutes(in: stages).map(SteelBodyWords.minutes) ?? "—").font(SteelType.font(16, weight: .semibold)).tracking(-0.4)
                        Text(SteelNightFigures.name(depth, of: stages)).font(SteelType.caption).foregroundStyle(SharpitColor.slate).lineLimit(1).minimumScaleFactor(0.8)
                    }
                    .frame(width: names, height: row, alignment: .leading)
                    .accessibilityElement(children: .combine)
                }
            }
            Canvas { context, size in draw(in: context, size: size) }.steelTraced(duration: 1).accessibilityHidden(true)
        }
        .frame(height: row * 4)
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }

    private func draw(in context: GraphicsContext, size: CGSize) {
        let tall: CGFloat = 20
        func middle(_ depth: SteelNightCourse.Depth) -> CGFloat { row * (CGFloat(depth.rawValue) + 0.5) }
        for depth in SteelNightCourse.Depth.allCases {
            context.fill(Path(CGRect(x: 0, y: middle(depth) - 0.5, width: size.width, height: 1)), with: .color(SharpitColor.divider))
        }
        for (before, after) in zip(course.stretches, course.stretches.dropFirst()) {
            let x = size.width * after.from
            var tie = Path()
            tie.move(to: CGPoint(x: x, y: middle(before.depth)))
            tie.addLine(to: CGPoint(x: x, y: middle(after.depth)))
            context.stroke(tie, with: .linearGradient(Gradient(colors: [before.depth.ink.color, after.depth.ink.color].map { $0.opacity(0.35) }), startPoint: CGPoint(x: x, y: middle(before.depth)), endPoint: CGPoint(x: x, y: middle(after.depth))), lineWidth: 1.5)
        }
        for stretch in course.stretches {
            let block = CGRect(x: size.width * stretch.from, y: middle(stretch.depth) - tall / 2, width: max(4, size.width * (stretch.to - stretch.from)), height: tall)
            context.fill(Path(roundedRect: block, cornerRadius: min(6, block.width / 2)), with: .color(stretch.depth.ink.color))
        }
    }
}
