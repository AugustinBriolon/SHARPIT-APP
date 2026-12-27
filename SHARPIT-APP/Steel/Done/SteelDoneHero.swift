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

    static let height: CGFloat = 400

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            GeometryReader { proxy in
                let scale = max(1, proxy.size.width / SteelGround.headSize.width)
                ZStack {
                    SteelStreets(ground: ground, scale: scale)
                    if let ground { SteelRouteDrawing(way: ground.way, morph: morph, blend: blend, run: run, scale: scale).transition(.opacity) }
                }
                .frame(width: proxy.size.width, height: proxy.size.height)
                .clipped()
            }
            .contentShape(.rect)
            .onTapGesture(perform: expand)
            .accessibilityHidden(true)
            SteelExpandButton(name: String(localized: "Ouvre la carte entière"), act: expand)
                .accessibilityValue(String(localized: "Ton parcours, \(recording.detail.distanceM.map(SteelMeasureWords.kilometres) ?? "")"))
                .padding(.trailing, 24)
        }
        .frame(height: Self.height)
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
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        ZStack {
            SharpitColor.tile
            if let ground, let picture = colorScheme == .dark ? ground.dark : ground.light {
                Image(decorative: picture, scale: 1).resizable().frame(width: ground.size.width * scale, height: ground.size.height * scale).transition(.opacity)
            }
        }
        // The hour and the battery stay readable over the streets.
        .overlay(alignment: .top) { LinearGradient(colors: [SharpitColor.card.opacity(0.85), SharpitColor.card.opacity(0)], startPoint: .top, endPoint: .bottom).frame(height: 90) }
        .mask { LinearGradient(stops: [.init(color: .black, location: 0.72), .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom) }
    }
}
