import SwiftUI
import UniformTypeIdentifiers

/// What the athlete shows of a session: posters that slide under the finger, the one in front sent as a
/// picture.
struct SteelDoneSharePage: View {
    let recording: SteelRecording
    @State private var shown: SteelDonePoster.Look.ID?

    var body: some View {
        let looks = SteelDonePoster.looks(of: recording, ground: ground)
        SteelPosterStrip(looks, shown: $shown, name: recording.detail.said.name, note: { $0 == .bare ? String(localized: "Sans fond, à poser sur ta photo") : nil }) { SteelDonePoster(recording: recording, ground: ground, look: $0) }
            .steelBar(String(localized: "Partager"))
            .steelPage()
            .task { if recording.hasRoute { await SteelGrounds.shared.cut(recording.detail.id, route: recording.route, for: .head) } }
    }

    private var ground: SteelGround? { SteelGrounds.shared.ground(of: recording.detail.id, for: .head) }
}

/// A session on a poster. Its colours never follow the phone's look: it leaves the app.
struct SteelDonePoster: View {
    enum Look: String, Identifiable, CaseIterable {
        /// The course on its map, on ink with its sport's glow, or alone with nothing behind it.
        case map, ink, bare
        var id: String { rawValue }
    }

    let recording: SteelRecording
    let ground: SteelGround?
    let look: Look

    private static let quiet = Color.white.opacity(0.7)

    /// The map only once it is there: without it, it would be a second poster on ink.
    static func looks(of recording: SteelRecording, ground: SteelGround?) -> [Look] {
        ground?.dark == nil || !recording.hasRoute ? [.ink, .bare] : Look.allCases
    }

    var body: some View {
        let detail = recording.detail, size = SteelPosterCard.size
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 6) {
                Image(systemName: SteelKnot.symbol).font(.system(size: 17)).foregroundStyle(SharpitColor.brandMarkGradient)
                Text(verbatim: "SharpIt").font(SteelType.fixed(15, weight: .semibold))
                Spacer(minLength: 0)
                Text(detail.date.formatted(.dateTime.day().month(.abbreviated).year().locale(AppLanguage.locale))).font(SteelType.fixed(12)).foregroundStyle(Self.quiet)
            }
            Group { if look == .map { Color.clear } else { drawing } }.frame(maxWidth: .infinity).frame(height: 190)
            Spacer(minLength: 8)
            HStack(spacing: 8) {
                Image(systemName: detail.face.symbol).font(.system(size: 17, weight: .medium)).foregroundStyle(detail.face.ink.color)
                Text(detail.said.name).font(SteelType.fixed(23, weight: .semibold)).tracking(-0.4).lineLimit(1).minimumScaleFactor(0.7)
            }
            if let city = V1ActivityWeather(rawValue: detail.weather).city { Text(city).font(SteelType.fixed(13)).foregroundStyle(Self.quiet).padding(.top, 2) }
            facts.padding(.top, 14)
            // Apple's map leaves the app with its name, and so do Garmin's figures.
            let credits = [detail.credit, look == .map ? "Apple Plans" : nil].compactMap(\.self)
            if !credits.isEmpty { Text(verbatim: credits.joined(separator: ", ")).font(SteelType.fixed(9)).foregroundStyle(.white.opacity(0.55)).padding(.top, 6) }
        }
        .shadow(color: .black.opacity(look == .bare ? 0.35 : 0), radius: 3, y: 1)
        .padding(24)
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .background { ground(of: size) }
        .foregroundStyle(.white)
        .environment(\.colorScheme, .dark)
        .dynamicTypeSize(.large)
    }

    private var facts: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8, alignment: .topLeading), count: 3), alignment: .leading, spacing: 10) {
            ForEach(Self.facts(of: recording), id: \.name) { fact in
                VStack(alignment: .leading, spacing: 0) {
                    Text(fact.value).font(SteelType.fixed(19, weight: .bold)).tracking(-0.4)
                    Text(fact.name).font(SteelType.fixed(11)).foregroundStyle(Self.quiet)
                }
                .lineLimit(1).minimumScaleFactor(0.7)
            }
        }
    }

    /// The first six figures of its page.
    static func facts(of recording: SteelRecording) -> [(value: String, name: String)] { Array(SteelDoneFacts.all(of: recording).prefix(6)) }

    @ViewBuilder
    private var drawing: some View {
        if let ground, recording.hasRoute {
            SteelRouteDrawing(way: ground.way, morph: morph, blend: 1, run: 1, scale: 0.86)
        } else if let line = recording.measure(recording.opening) {
            SteelRanLine(measure: line.alone, ink: recording.detail.face.ink).frame(height: 110)
        } else {
            Image(systemName: recording.detail.face.symbol).font(.system(size: 104, weight: .medium)).foregroundStyle(recording.detail.face.ink.color)
        }
    }

    private var morph: SteelMorph { SteelMorph(from: nil, to: recording.measure(recording.opening)) }

    @ViewBuilder
    private func ground(of size: CGSize) -> some View {
        switch look {
        case .map:
            ZStack {
                Color.black
                if let ground, let picture = ground.dark {
                    ZStack {
                        Image(decorative: picture, scale: 1).resizable().frame(width: ground.size.width, height: ground.size.height)
                        SteelRouteDrawing(way: ground.way, morph: morph, blend: 1, run: 1, scale: 1).frame(width: ground.size.width, height: ground.size.height)
                    }
                    .scaleEffect(0.9)
                    .offset(y: -62)
                }
                LinearGradient(stops: [.init(color: .black.opacity(0.55), location: 0), .init(color: .clear, location: 0.2), .init(color: .clear, location: 0.42), .init(color: .black.opacity(0.94), location: 0.63)], startPoint: .top, endPoint: .bottom)
            }
            .frame(width: size.width, height: size.height)
            .clipped()
        case .ink:
            ZStack {
                Color(red: 0.055, green: 0.058, blue: 0.075)
                RadialGradient(colors: [recording.detail.face.ink.color.opacity(0.5), recording.detail.face.ink.color.opacity(0.1), .clear], center: .init(x: 0.5, y: 0.34), startRadius: 4, endRadius: 300)
            }
        case .bare: Color.clear
        }
    }
}

/// Posters side by side, the one in front made into a picture and sent.
struct SteelPosterStrip<Poster: Identifiable, Card: View>: View {
    private let posters: [Poster]
    @Binding private var shown: Poster.ID?
    private let name: String
    private let note: (Poster) -> String?
    private let card: (Poster) -> Card
    @State private var picture: SteelPicture?
    @State private var width: CGFloat = 402
    @Environment(\.displayScale) private var displayScale

    init(_ posters: [Poster], shown: Binding<Poster.ID?>, name: String, note: @escaping (Poster) -> String? = { _ in nil }, @ViewBuilder card: @escaping (Poster) -> Card) {
        (self.posters, _shown, self.name, self.note, self.card) = (posters, shown, name, note, card)
    }

    private var front: Poster? { posters.first { $0.id == shown } ?? posters.first }

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                ScrollView(.horizontal) {
                    HStack(spacing: 14) {
                        ForEach(posters) { poster in
                            card(poster)
                                // What a see-through poster will be laid on.
                                .background(Color(white: 0.36))
                                .clipShape(.rect(cornerRadius: 34, style: .continuous))
                                .scrollTransition(.interactive, axis: .horizontal) { card, phase in
                                    card.scaleEffect(1 - 0.09 * abs(phase.value)).opacity(1 - 0.35 * abs(phase.value)).rotation3DEffect(.degrees(phase.value * -10), axis: (0, 1, 0), perspective: 0.5)
                                }
                                .shadow(color: .black.opacity(0.22), radius: 16, y: 10)
                                .accessibilityElement(children: .combine)
                        }
                    }
                    .scrollTargetLayout()
                    .padding(.vertical, 26)
                }
                .scrollTargetBehavior(.viewAligned)
                .scrollPosition(id: $shown)
                .safeAreaPadding(.horizontal, max(20, (width - SteelPosterCard.size.width) / 2))
                .scrollIndicators(.hidden)
                .scrollClipDisabled()
                HStack(spacing: 7) {
                    ForEach(posters) { poster in
                        Capsule().fill(poster.id == front?.id ? SharpitColor.foreground : SharpitColor.divider).frame(width: poster.id == front?.id ? 20 : 7, height: 7)
                    }
                }
                .animation(SharpitMotion.gated(.snappy), value: front?.id)
                .accessibilityHidden(true)
                Text(front.flatMap(note) ?? " ").font(SteelType.note).foregroundStyle(SharpitColor.slate)
            }
        }
        .steelDock {
            if let picture { ShareLink(item: picture, preview: SharePreview(name, image: Image(uiImage: picture.image))) { Label("Partager", systemImage: "square.and.arrow.up") }.buttonStyle(.steelTempered) }
        }
        .steelScroll()
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .task(id: front?.id) { draw() }
    }

    private func draw() {
        guard let front else { return }
        let renderer = ImageRenderer(content: card(front).clipShape(.rect(cornerRadius: 34, style: .continuous)))
        renderer.scale = max(3, displayScale)
        picture = renderer.uiImage.map(SteelPicture.init)
    }
}

/// A poster sent as a PNG: what has nothing behind it stays so.
struct SteelPicture: Transferable {
    let image: UIImage

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .png) { await $0.png() }
    }

    func png() -> Data { image.pngData() ?? Data() }
}
