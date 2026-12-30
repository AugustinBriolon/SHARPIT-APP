import SwiftUI

/// The sources, a tile each: its owner's mark, its name, and a check once it is linked. A tile opens its
/// source's sheet, to link it or to let it go.
struct SteelLinkGrid: View {
    let links: SteelLinks
    /// What is asked before a source is linked (an account), else nil.
    var before: (ManagedSource) -> (() -> Void)? = { _ in nil }

    @State private var opened: ManagedSource?
    /// Three across, then two and one as the text grows.
    @ScaledMetric(relativeTo: .body) private var least: CGFloat = 98

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: least), spacing: 10)], spacing: 10) {
            ForEach(SteelLinks.order) { source in
                let state = links.tile(of: source)
                Button { if state == .off, let ask = before(source) { ask() } else { opened = source } } label: {
                    SteelLinkTile(source: source, state: state, isBusy: links.busy == source)
                }
                .buttonStyle(.plain)
                .steelGlass(in: .rect(cornerRadius: SharpitRadius.panel, style: .continuous))
                .opacity(state == .unavailable ? 0.45 : 1)
                .disabled(links.busy != nil || state == .unavailable)
                .accessibilityLabel(source.name)
                .accessibilityValue(state.word ?? String(localized: "Pas relié"))
            }
        }
        // Outside the tiles' own hold: they are held while the sheet works.
        .sheet(item: $opened, onDismiss: { links.leave() }) { SteelLinkSheet(links: links, source: $0) }
    }
}

/// What a tile says of its source.
nonisolated enum SteelLinkState: Equatable {
    case off, linked
    /// Its permission ran out, or iOS refused it.
    case stopped
    case unavailable

    /// Nothing is said of a source simply not linked: its tile is there to be touched.
    var word: String? {
        switch self {
        case .off: nil
        case .linked: String(localized: "Relié")
        case .stopped: String(localized: "À relier")
        case .unavailable: String(localized: "Indisponible")
        }
    }
}

private struct SteelLinkTile: View {
    let source: ManagedSource
    let state: SteelLinkState
    let isBusy: Bool

    var body: some View {
        VStack(spacing: 10) {
            ProviderLogo(provider: source.logo, size: 46)
                .overlay(alignment: .bottomTrailing) { badge }
                .opacity(isBusy ? 0.3 : 1)
                .overlay { if isBusy { ProgressView() } }
            VStack(spacing: 1) {
                Text(source.name).font(SteelType.font(14, weight: .medium)).tracking(-0.3)
                if let word = state.word { Text(word).font(SteelType.caption).foregroundStyle(SharpitColor.slate) }
            }
            .multilineTextAlignment(.center)
            .minimumScaleFactor(0.85)
        }
        .padding(.horizontal, 6)
        .padding(.top, SharpitSpacing.md)
        .padding(.bottom, 12)
        // From the top: a word under one name must not lift its mark above its neighbours'.
        .frame(maxWidth: .infinity, minHeight: 128, alignment: .top)
        .contentShape(.rect(cornerRadius: SharpitRadius.panel, style: .continuous))
    }

    @ViewBuilder
    private var badge: some View {
        switch state {
        case .linked: SteelLinkBadge(symbol: "checkmark", color: SharpitColor.statusGoodMark)
        case .stopped: SteelLinkBadge(symbol: "exclamationmark", color: SharpitColor.statusWatchMark)
        case .off, .unavailable: EmptyView()
        }
    }
}

/// The sign at the corner of a source's mark.
struct SteelLinkBadge: View {
    let symbol: String
    let color: Color
    var size: CGFloat = 20

    var body: some View {
        Image(systemName: symbol).font(.system(size: size * 0.46, weight: .bold)).foregroundStyle(SharpitColor.card)
            .frame(width: size, height: size)
            .background(color, in: .circle)
            .overlay { Circle().strokeBorder(SharpitColor.card, lineWidth: 2) }
            .offset(x: size / 3, y: size / 3)
    }
}
