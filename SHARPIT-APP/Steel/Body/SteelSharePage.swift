import SwiftUI

/// What the athlete shows of their body: posters that slide under the finger, the one in front sent as a
/// picture.
struct SteelSharePage: View {
    let store: SteelBodyStore

    /// Made once the body is read: the GPU draws the figure in one of them. Empty until then.
    @State private var posters: [SteelPoster] = []
    @State private var shown: SteelPoster.ID?
    @State private var picture: Image?
    @State private var width: CGFloat = 402
    @AppStorage(SteelHumanShape.key) private var shape = SteelHumanShape.man
    @Environment(\.displayScale) private var displayScale

    private var front: SteelPoster? { posters.first { $0.id == shown } ?? posters.first }

    var body: some View {
        ScrollView {
            if posters.isEmpty {
                SteelSentence(String(localized: "Rien à montrer pour l’instant."), size: 26).padding(.top, 8).steelColumn()
            } else {
                VStack(spacing: 18) {
                    ScrollView(.horizontal) {
                        HStack(spacing: 14) {
                            ForEach(posters) { poster in
                                SteelPosterCard(poster: poster)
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
                }
            }
        }
        .steelDock {
            if let picture, let front {
                ShareLink(item: picture, preview: SharePreview(front.title, image: picture)) { Label("Partager", systemImage: "square.and.arrow.up") }.buttonStyle(.steelTempered)
            }
        }
        .steelScroll()
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .steelBar(String(localized: "Partager"))
        .steelPage()
        .task(id: store.overview != nil) { posters = made }
        .task(id: front?.id) { draw() }
    }

    private var made: [SteelPoster] {
        guard let overview = store.overview else { return [] }
        var posters = SanteShareCard.available(for: overview).map { SteelPoster($0, overview) }
        if store.hasMuscles, let muscles = store.muscles.reading?.muscles {
            let body = SteelHumanMesh.of(SteelHumanShape(store.sex, chosen: shape))?.picture(SteelHumanLook(muscles, isDark: true), turned: 0.35, size: SteelPosterCard.body, scale: 3)
            posters.insert(SteelPoster(muscles: MuscleFreshnessReadout.ranked(muscles).filter { $0.state != .calibrating }, body: body), at: min(1, posters.count))
        }
        return posters
    }

    private func draw() {
        guard let front else { return }
        let renderer = ImageRenderer(content: SteelPosterCard(poster: front).clipShape(.rect(cornerRadius: 34, style: .continuous)))
        renderer.scale = max(3, displayScale)
        picture = renderer.uiImage.map(Image.init(uiImage:))
    }
}

/// What one poster says, taken from what the server sent and nothing else.
struct SteelPoster: Identifiable {
    enum Art {
        /// So many marks lit out of so many.
        case marks(lit: Int, of: Int)
        /// Rings around the figure, for one that is no part of anything.
        case waves
        case body(UIImage?, [V1MuscleFreshnessEntry])
    }

    let id: String
    let ink: SteelInk
    let title: String
    var value = ""
    var unit = ""
    var note: String?
    var facts: [(name: String, value: String)] = []
    let art: Art

    init(_ card: SanteShareCard, _ overview: V1HealthOverview) {
        let reading = SanteShareReadout.reading(card, overview)
        (title, value, unit, note, facts) = (reading.title, reading.value, reading.unit, reading.note, reading.facts)
        switch card {
        case .summary: (id, ink, art) = ("summary", .sky, .marks(lit: overview.synthesis.inNorm, of: max(1, overview.synthesis.normed)))
        case .age: (id, ink, art) = ("age", .flame, .waves)
        case .vo2max: (id, ink, art) = ("vo2max", .moss, .waves)
        }
    }

    init(muscles: [V1MuscleFreshnessEntry], body: UIImage?) {
        (id, ink, title, art) = ("muscles", .indigo, String(localized: "Fraîcheur musculaire"), .body(body, muscles))
    }
}

/// The poster itself: ink, a glow of its own hue, one drawing, one figure. Its colours never follow the
/// phone's look: it leaves the app.
struct SteelPosterCard: View {
    let poster: SteelPoster

    static let size = CGSize(width: 316, height: 440)
    static let body = CGSize(width: 150, height: 318)

    private static let quiet = Color.white.opacity(0.66)

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 6) {
                Image(systemName: SteelKnot.symbol).font(.system(size: 17)).foregroundStyle(SharpitColor.brandMarkGradient)
                Text(verbatim: "SharpIt").font(SteelType.fixed(15, weight: .semibold))
                Spacer(minLength: 0)
                Text(Date.now.formatted(.dateTime.day().month(.abbreviated).year().locale(AppLanguage.locale))).font(SteelType.fixed(12)).foregroundStyle(Self.quiet)
            }
            switch poster.art {
            case .marks(let lit, let count): drawn { marks(lit: lit, of: count) }
            case .waves: drawn { waves }
            case .body(let picture, let muscles): figure(picture, muscles)
            }
        }
        .padding(24)
        .frame(width: Self.size.width, height: Self.size.height, alignment: .topLeading)
        .background {
            ZStack {
                Color(red: 0.055, green: 0.058, blue: 0.075)
                RadialGradient(colors: [poster.ink.color.opacity(0.62), poster.ink.color.opacity(0.12), .clear], center: .init(x: 0.5, y: 0.36), startRadius: 4, endRadius: 300)
            }
        }
        .foregroundStyle(.white)
        .environment(\.colorScheme, .dark)
        .dynamicTypeSize(.large)
    }

    /// The figure in the middle of its drawing, what it means under it.
    @ViewBuilder
    private func drawn(@ViewBuilder _ art: () -> some View) -> some View {
        ZStack {
            art()
            VStack(spacing: -4) {
                Text(poster.value).font(SteelType.fixed(76, weight: .bold)).tracking(-3).lineLimit(1).minimumScaleFactor(0.5)
                Text(poster.unit).font(SteelType.fixed(15, weight: .medium)).foregroundStyle(Self.quiet)
            }
            .frame(width: 150)
        }
        .frame(width: 214, height: 214)
        .frame(maxWidth: .infinity)
        .padding(.top, 20)
        Spacer(minLength: 10)
        Text(poster.title).font(SteelType.fixed(23, weight: .semibold)).tracking(-0.4)
        if let note = poster.note { Text(note).font(SteelType.fixed(14)).foregroundStyle(Self.quiet).fixedSize(horizontal: false, vertical: true).padding(.top, 3) }
        if !poster.facts.isEmpty {
            HStack(alignment: .top, spacing: 8) {
                ForEach(Array(poster.facts.enumerated()), id: \.offset) { _, fact in
                    VStack(alignment: .leading, spacing: 1) {
                        Text(fact.value).font(SteelType.fixed(16, weight: .semibold))
                        Text(fact.name).font(SteelType.fixed(11)).foregroundStyle(Self.quiet)
                    }
                    .lineLimit(1).minimumScaleFactor(0.7).frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(.top, 14)
        }
    }

    private func marks(lit: Int, of count: Int) -> some View {
        let part = 1 / Double(count), gap = count > 1 ? 0.028 : 0
        return ForEach(0..<count, id: \.self) { index in
            Circle().trim(from: Double(index) * part + gap / 2, to: Double(index + 1) * part - gap / 2)
                .stroke(index < lit ? AnyShapeStyle(poster.ink.color) : AnyShapeStyle(Color.white.opacity(0.16)), style: StrokeStyle(lineWidth: 14, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .padding(7)
        }
    }

    private var waves: some View {
        ForEach(0..<4, id: \.self) { index in
            Circle().stroke(poster.ink.color.opacity(1 - Double(index) * 0.27), lineWidth: 9 - CGFloat(index) * 2.2).padding(CGFloat(3 - index) * 11 - 12)
        }
    }

    @ViewBuilder
    private func figure(_ picture: UIImage?, _ muscles: [V1MuscleFreshnessEntry]) -> some View {
        HStack(alignment: .center, spacing: 14) {
            if let picture { Image(uiImage: picture).resizable().scaledToFit().frame(width: Self.body.width, height: Self.body.height) }
            VStack(alignment: .leading, spacing: 14) {
                ForEach(muscles.prefix(4)) { entry in
                    VStack(alignment: .leading, spacing: 1) {
                        Text("\(entry.freshnessPct) %").font(SteelType.fixed(22, weight: .bold)).foregroundStyle(SteelColor.line(SteelFreshness.heat(entry.freshnessPct), isDark: true))
                        Text(MuscleFreshnessReadout.name(entry)).font(SteelType.fixed(12)).foregroundStyle(Self.quiet).lineLimit(1).minimumScaleFactor(0.7)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.top, 8)
        Spacer(minLength: 0)
        Text(poster.title).font(SteelType.fixed(23, weight: .semibold)).tracking(-0.4).lineLimit(1).minimumScaleFactor(0.8)
        // The picture leaves the app: its licence asks for the name to go with it.
        Text(verbatim: "BodyParts3D, © DBCLS, CC BY 4.0").font(SteelType.fixed(9)).foregroundStyle(.white.opacity(0.45)).padding(.top, 3)
    }
}
