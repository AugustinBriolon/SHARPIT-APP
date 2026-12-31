import SwiftUI

/// One question a card (`docs/adr/0110`): its name in slate, then the answer.
struct SteelDoneCard<Content: View, Accessory: View>: View {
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
        .padding(SharpitSpacing.md)
        .sharpitSurface(.panel)
    }
}

extension SteelDoneCard where Accessory == EmptyView {
    init(title: String? = nil, @ViewBuilder content: () -> Content) {
        self.init(title: title, content: content) { EmptyView() }
    }
}

/// Cards that speak of the same thing, under its name.
struct SteelCardGroup<Content: View>: View {
    var title: String?
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: SharpitSpacing.sm) {
            if let title { Text(title).font(SteelType.font(19, weight: .semibold, relativeTo: .title2)).tracking(-0.3).accessibilityAddTraits(.isHeader) }
            content
        }
        .padding(.top, title == nil ? SharpitSpacing.sm : SharpitSpacing.lg)
    }
}

/// A share of the whole as a length, in the colour of what it speaks of.
struct SteelShareBar: View {
    let share: Double
    let color: Color
    var tall: CGFloat = 9

    /// What is left to fill, seen on a lifted card as on a white one.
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

/// A figure under its name, its unit beside it in slate.
struct SteelNamedFigure: View {
    let figure: SteelDoneFigure

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(figure.name).font(SteelType.font(14, relativeTo: .footnote)).foregroundStyle(SharpitColor.slate).lineLimit(1).minimumScaleFactor(0.8)
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(figure.value).font(SteelType.font(26, weight: .semibold, relativeTo: .title3)).tracking(-0.4)
                if let unit = figure.unit { Text(unit).font(SteelType.note).foregroundStyle(SharpitColor.slate) }
            }
            .lineLimit(1).minimumScaleFactor(0.6).monospacedDigit()
        }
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
    /// The column a page of cards stands in: cards are nearer the edges than words are.
    func steelCardColumn(_ width: SteelWidth) -> some View {
        padding(.horizontal, -SharpitSpacing.xs)
            .steelColumn(width)
            .environment(\.sharpitElevation, .sheet)
            .padding(.top, 2)
            .padding(.bottom, 32)
    }

    /// Says when a page's head has gone under the bar, which then takes its name.
    func steelHeadPasses(_ isUnder: Binding<Bool>, after depth: CGFloat = 100) -> some View {
        onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y + $0.contentInsets.top > depth } action: { _, next in
            withAnimation(SharpitMotion.gated(.easeOut(duration: 0.2))) { isUnder.wrappedValue = next }
        }
    }
}
