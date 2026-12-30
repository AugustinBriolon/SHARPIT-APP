import SwiftUI

/// One question a card (`docs/adr/0109`): its sign and its name in slate, then the answer.
struct SteelDoneCard<Content: View, Accessory: View>: View {
    var title: String?
    var symbol: String?
    @ViewBuilder let content: Content
    @ViewBuilder let accessory: Accessory

    var body: some View {
        VStack(alignment: .leading, spacing: SharpitSpacing.sm) {
            if let title {
                HStack(spacing: SharpitSpacing.xs) {
                    if let symbol { Image(systemName: symbol).font(.system(size: 14, weight: .medium)).frame(width: 20).accessibilityHidden(true) }
                    Text(title).font(SteelType.note).accessibilityAddTraits(.isHeader)
                    Spacer(minLength: 0)
                    accessory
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
    init(title: String? = nil, symbol: String? = nil, @ViewBuilder content: () -> Content) {
        self.init(title: title, symbol: symbol, content: content) { EmptyView() }
    }
}

/// Cards that speak of the same thing, under its name.
struct SteelCardGroup<Content: View>: View {
    var title: String?
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: SharpitSpacing.sm) {
            if let title { Text(title).font(SteelType.font(22, weight: .semibold, relativeTo: .title2)).tracking(-0.3).accessibilityAddTraits(.isHeader) }
            content
        }
        .padding(.top, title == nil ? SharpitSpacing.sm : SharpitSpacing.xl)
    }
}

/// A share of the whole as a length, in the colour of what it speaks of.
struct SteelShareBar: View {
    let share: Double
    let color: Color

    var body: some View {
        GeometryReader { proxy in
            Capsule().fill(SharpitColor.divider)
            if share > 0 { Capsule().fill(color).frame(width: max(8, proxy.size.width * min(1, share))) }
        }
        .frame(height: 8)
        .accessibilityHidden(true)
    }
}

/// A figure under its name, its unit beside it in slate.
struct SteelNamedFigure: View {
    let figure: SteelDoneFigure
    var size: CGFloat = 23

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(figure.name).font(SteelType.note).foregroundStyle(SharpitColor.slate).lineLimit(1).minimumScaleFactor(0.8)
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(figure.value).font(SteelType.font(size, weight: .semibold, relativeTo: .title3)).tracking(-0.4)
                if let unit = figure.unit { Text(unit).font(SteelType.note).foregroundStyle(SharpitColor.slate) }
            }
            .lineLimit(1).minimumScaleFactor(0.7).monospacedDigit()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}
