import SwiftUI

/// One question of a session's page (`docs/adr/0113`): its name in slate, then the answer, laid straight on the page.
struct SteelSessionPart<Content: View, Accessory: View>: View {
    var title: String?
    @ViewBuilder let content: Content
    @ViewBuilder let accessory: Accessory

    var body: some View {
        VStack(alignment: .leading, spacing: SharpitSpacing.sm) {
            if title != nil || Accessory.self != EmptyView.self {
                HStack(spacing: SharpitSpacing.xs) {
                    if let title {
                        Text(title).font(SteelType.font(14, weight: .semibold, relativeTo: .subheadline)).accessibilityAddTraits(.isHeader)
                        Spacer(minLength: 0)
                    }
                    accessory.font(SteelType.note)
                }
                .foregroundStyle(SharpitColor.slate)
            }
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(.rect)
    }
}

extension SteelSessionPart where Accessory == EmptyView {
    init(title: String? = nil, @ViewBuilder content: () -> Content) {
        self.init(title: title, content: content) { EmptyView() }
    }
}

/// Parts that speak of the same thing, under its name. No box and no line: what belongs together stands closer.
struct SteelSessionSection<Content: View>: View {
    var title: String?
    var above: CGFloat = SharpitSpacing.chapter
    var between: CGFloat = SharpitSpacing.part
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: SharpitSpacing.md) {
            if let title { SteelHead(title: title) }
            VStack(alignment: .leading, spacing: between) { content }
        }
        .padding(.top, above)
    }
}

/// What a section answers, large, and what it is under it: the page's depth is in its sizes.
struct SteelLead: View {
    let value: String
    var unit: String?
    let note: String
    /// A word is long: it takes the size of a moment, not of a figure.
    var isWord = false
    /// Touched, it opens its choices.
    var opens = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(value).font(SteelType.font(isWord ? 34 : 52, weight: .semibold, relativeTo: .largeTitle)).tracking(isWord ? -0.8 : -2).monospacedDigit().contentTransition(.numericText())
                if let unit { Text(unit).font(SteelType.font(19, relativeTo: .title3)).foregroundStyle(SharpitColor.slate) }
                if opens { Image(systemName: "chevron.down").font(.system(size: 15, weight: .semibold)).foregroundStyle(SharpitColor.slate).accessibilityHidden(true) }
            }
            .lineLimit(1).minimumScaleFactor(0.5)
            Text(note).font(SteelType.note).foregroundStyle(SharpitColor.slate)
        }
        // Its own height: offered less by a long page, the figure shrank.
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
    }
}

/// A share of the whole as a length, in the colour of what it speaks of.
struct SteelShareBar: View {
    let share: Double
    let color: Color
    var tall: CGFloat = 9

    /// What is left to fill, seen on a dark page as on a white one.
    static let track = SharpitColor.slate.opacity(0.2)

    var body: some View {
        GeometryReader { proxy in
            let corner = min(tall / 2, 7)
            RoundedRectangle(cornerRadius: corner, style: .continuous).fill(Self.track)
            if share > 0 { RoundedRectangle(cornerRadius: corner, style: .continuous).fill(color).frame(width: max(tall / 2, proxy.size.width * min(1, share))) }
        }
        .frame(height: tall)
        .accessibilityHidden(true)
    }
}

/// A set, a kilometre: its name, how fast it was as a length, the figure, and what stands beside it.
struct SteelBarRow: View {
    let name: String
    let share: Double
    let color: Color
    let figure: String
    var beside: String?

    var body: some View {
        HStack(spacing: SharpitSpacing.sm) {
            Text(name).font(SteelType.note).foregroundStyle(SharpitColor.slate).frame(width: 46, alignment: .leading)
            SteelShareBar(share: share, color: color, tall: 22)
            Text(figure).font(SteelType.row).frame(width: 50, alignment: .trailing)
            if let beside { Text(beside).font(SteelType.note).foregroundStyle(SharpitColor.slate).frame(width: 32, alignment: .trailing) }
        }
        .lineLimit(1).minimumScaleFactor(0.7).monospacedDigit()
        .accessibilityElement(children: .combine)
    }
}

/// A figure over its name, its unit beside it in slate.
struct SteelNamedFigure: View {
    let figure: SteelDoneFigure
    var size: CGFloat = 19

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(figure.value).font(SteelType.font(size, weight: .semibold, relativeTo: .title3)).tracking(-0.3).monospacedDigit()
                if let unit = figure.unit { Text(unit).font(SteelType.caption).foregroundStyle(SharpitColor.slate).lineLimit(1) }
            }
            Text(figure.name).font(SteelType.caption).foregroundStyle(SharpitColor.slate)
            if let note = figure.note { Text(note).font(SteelType.caption).foregroundStyle(SharpitColor.slate) }
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

/// Side by side, and one under the other at the largest text sizes, where two words no longer share a line.
struct SteelBeside<Content: View>: View {
    var alignment = VerticalAlignment.center
    var spacing: CGFloat = SharpitSpacing.sm
    @ViewBuilder let content: Content
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: SharpitSpacing.xs)) : AnyLayout(HStackLayout(alignment: alignment, spacing: spacing))
        layout { content }
    }
}

extension View {
    /// The column a session's page stands in, and the room left at its end.
    func steelSessionColumn(_ width: SteelWidth) -> some View { steelColumn(width).padding(.top, 2).padding(.bottom, 32) }

    /// Says when a page's head has gone under the bar, which then takes its name.
    func steelHeadPasses(_ isUnder: Binding<Bool>, after depth: CGFloat = 72) -> some View {
        onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y + $0.contentInsets.top > depth } action: { _, next in
            withAnimation(SharpitMotion.gated(.easeOut(duration: 0.2))) { isUnder.wrappedValue = next }
        }
    }
}
