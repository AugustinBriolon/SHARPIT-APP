import SwiftUI

/// The course at the head of a session's page: the streets from edge to edge under the bar, melting into the
/// page, and one button to see them whole.
struct SteelDoneHero: View {
    let recording: SteelRecording
    let ground: SteelGround?
    let morph: SteelMorph
    let blend: Double
    /// How much of the route has been run, from its start.
    let run: Double
    let expand: () -> Void

    static func height(isWide: Bool) -> CGFloat { isWide ? 540 : 400 }
    /// At this scale the tallest course still stands clear of the bar and of the page.
    nonisolated static let widest: CGFloat = 1.8
    @Environment(\.horizontalSizeClass) private var sizeClass

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            GeometryReader { proxy in
                // Past an iPhone's width the course would outgrow the head: the map stops there and melts at its sides.
                let scale = min(Self.widest, max(1, proxy.size.width / SteelGround.headSize.width)), isWide = SteelGround.headSize.width * scale < proxy.size.width
                ZStack {
                    SteelStreets(ground: ground, scale: scale, height: proxy.size.height)
                    if let ground { SteelRouteDrawing(way: ground.way, morph: morph, blend: blend, run: run, scale: scale).transition(.opacity) }
                }
                .frame(width: isWide ? SteelGround.headSize.width * scale : proxy.size.width, height: proxy.size.height)
                .clipped()
                .mask {
                    LinearGradient(stops: isWide ? [.init(color: .clear, location: 0), .init(color: .black, location: 0.16), .init(color: .black, location: 0.84), .init(color: .clear, location: 1)] : [.init(color: .black, location: 0)], startPoint: .leading, endPoint: .trailing)
                }
                .frame(width: proxy.size.width)
            }
            .contentShape(.rect)
            .onTapGesture(perform: expand)
            .accessibilityHidden(true)
            SteelExpandButton(name: String(localized: "Ouvre la carte entière"), act: expand)
                .accessibilityValue(String(localized: "Ton parcours, \(recording.detail.distanceM.map(SteelMeasureWords.kilometres) ?? "")"))
                .padding(.trailing, 24)
        }
        .frame(height: Self.height(isWide: sizeClass == .regular))
    }
}

/// The same thing larger: the whole map, or every line.
struct SteelExpandButton: View {
    let name: String
    let act: () -> Void

    var body: some View {
        Button(action: act) {
            Image(systemName: "arrow.up.left.and.arrow.down.right").font(.system(size: 14, weight: .semibold)).frame(width: 44, height: 44).contentShape(.circle).steelGlass(in: .circle)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(name)
    }
}

/// The streets, melting into the page.
private struct SteelStreets: View {
    let ground: SteelGround?
    let scale: CGFloat
    /// The head's own: on an iPad the plate is taller, and would be cut before it melts.
    let height: CGFloat
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        ZStack {
            SharpitColor.tile
            if let ground, let picture = colorScheme == .dark ? ground.dark : ground.light {
                Image(decorative: picture, scale: 1).resizable().frame(width: ground.size.width * scale, height: ground.size.height * scale).transition(.opacity)
            }
        }
        .frame(height: height).clipped()
        // The hour and the battery stay readable over the streets.
        .overlay(alignment: .top) { LinearGradient(colors: [SharpitColor.card.opacity(0.85), SharpitColor.card.opacity(0)], startPoint: .top, endPoint: .bottom).frame(height: 90) }
        .mask { LinearGradient(stops: [.init(color: .black, location: 0.72), .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom) }
    }
}
