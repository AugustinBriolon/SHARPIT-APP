import SwiftUI

/// What a session is drawn as, at the head of its page: its course on the map, or one of its lines. They
/// are one drawing: the route has the points of every line, so it leaves the map and unrolls into it.
struct SteelDoneHero: View {
    let recording: SteelRecording
    let ground: SteelGround?
    let morph: SteelMorph
    let blend: Double
    /// How much of the route has been run, from its start.
    let run: Double
    /// 0 on the map, 1 once unrolled.
    let unrolled: Double
    let ghost: (drawn: SteelTrace.Ghost, axis: Double)?
    /// What stands behind the line, in words.
    let ghostName: String?
    let finger: Double?
    let barHeight: CGFloat
    let move: (Double?) -> Void
    /// Nil is the course.
    let pick: (SteelMeasure.Kind?) -> Void
    /// The same thing larger: the whole map, or every line.
    let expand: () -> Void

    private static let tall: CGFloat = 150
    /// Under the line: its hours, then the choice.
    private static let foot: CGFloat = 64

    static func height(hasRoute: Bool, barHeight: CGFloat) -> CGFloat { hasRoute ? 400 : barHeight + 262 }

    private var isCourse: Bool { recording.hasRoute && unrolled == 0 }

    private func gated(_ motion: Animation) -> Animation? { SharpitMotion.gated(motion) }
    private var share: Double { min(1, 1 / max(ghost?.axis ?? 1, 0.01)) }

    var body: some View {
        ZStack(alignment: .bottom) {
            if recording.hasRoute { course }
            // Only once the thread has landed: shown sooner, the line stood there before it.
            line.opacity(unrolled).animation(gated(unrolled == 1 ? .easeOut(duration: 0.3).delay(recording.hasRoute ? 0.55 : 0) : .easeOut(duration: 0.12)), value: unrolled)
                .allowsHitTesting(!isCourse).accessibilityHidden(isCourse)
            choice
        }
        .frame(height: Self.height(hasRoute: recording.hasRoute, barHeight: barHeight), alignment: .bottom)
    }

    // MARK: - The course

    private var course: some View {
        GeometryReader { proxy in
            let scale = max(1, proxy.size.width / SteelGround.headSize.width)
            SteelStreets(ground: ground, scale: scale)
                .frame(width: proxy.size.width, height: proxy.size.height)
                .clipped()
                .opacity(1 - unrolled)
                .animation(gated(unrolled == 1 ? .easeOut(duration: 0.35) : .easeOut(duration: 0.45).delay(0.3)), value: unrolled)
            if let ground {
                SteelUnrolling(
                    way: ground.way, scale: scale, morph: morph,
                    field: CGRect(x: 24, y: proxy.size.height - Self.foot - SteelChart.hours - Self.tall, width: (proxy.size.width - 48 - SteelChart.labels) * share, height: Self.tall),
                    unrolled: unrolled, blend: blend, run: run, finger: finger
                )
                .transition(.opacity)
            }
        }
        .contentShape(.rect)
        .onTapGesture { if isCourse { expand() } }
        .allowsHitTesting(isCourse)
        .accessibilityElement()
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel(String(localized: "Ton parcours, \(recording.detail.distanceM.map(SteelMeasureWords.kilometres) ?? "")"))
        .accessibilityHint("Ouvre la carte entière")
        .accessibilityHidden(!isCourse)
    }

    // MARK: - The line

    @ViewBuilder
    private var line: some View {
        if let measure = morph.to {
            VStack(alignment: .leading, spacing: 0) {
                Text(finger.map { recording.moment(of: measure, at: $0) } ?? measure.summary ?? measure.kind.name)
                    .font(SteelType.row).monospacedDigit().minimumScaleFactor(0.75)
                if let ghostName { Text(ghostName).font(SteelType.caption).foregroundStyle(SharpitColor.slate) }
                Spacer(minLength: 0)
                SteelChart(
                    morph: morph, blend: blend, seconds: (recording.detail.duration ?? 0) * (ghost?.axis ?? 1), share: share, ghost: ghost?.drawn, finger: finger, tall: Self.tall,
                    // The route has already drawn it on its way down.
                    isTraced: !recording.hasRoute, move: move
                )
                .padding(.top, -16) // the words stand in the room the line keeps over itself
                .accessibilityElement()
                .accessibilityLabel("Ta séance minute par minute")
                .accessibilityValue(finger.map { recording.moment(of: measure, at: $0) } ?? "")
                .accessibilityAdjustableAction { move(min(1, max(0, (finger ?? 0) + ($0 == .increment ? 0.05 : -0.05)))) }
            }
            .lineLimit(1)
            .padding(.top, barHeight + 4).padding(.horizontal, 24).padding(.bottom, Self.foot)
        }
    }

    private var choice: some View {
        let kinds: [SteelMeasure.Kind?] = (recording.hasRoute ? [nil] : []) + recording.lines.map(\.kind)
        return HStack(spacing: 10) {
            if kinds.count > 1 { SteelSeats(kinds: kinds, chosen: isCourse ? nil : morph.to?.kind, pick: pick) }
            Spacer(minLength: 0)
            if isCourse || recording.lines.count > 1 {
                Button(action: expand) {
                    Image(systemName: "arrow.up.left.and.arrow.down.right").font(.system(size: 14, weight: .semibold)).frame(width: 48, height: 48).contentShape(.circle).steelGlass(in: .circle)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(isCourse ? String(localized: "Ouvre la carte entière") : String(localized: "Toutes les courbes"))
            }
        }
        .padding(.horizontal, 24)
    }
}

/// The choice of what is drawn, on one piece of glass with a dark seat, as the app's own bar: the one
/// chosen says its name.
private struct SteelSeats: View {
    let kinds: [SteelMeasure.Kind?]
    let chosen: SteelMeasure.Kind?
    let pick: (SteelMeasure.Kind?) -> Void
    @Namespace private var seat

    var body: some View {
        HStack(spacing: 0) {
            ForEach(kinds, id: \.self) { kind in
                Button { pick(kind) } label: { sign(kind, isChosen: kind == chosen) }
                    .buttonStyle(.plain)
                    .accessibilityLabel(name(kind))
                    .accessibilityAddTraits(kind == chosen ? .isSelected : [])
            }
        }
        .padding(.horizontal, 4)
        .steelGlass()
        .dynamicTypeSize(...DynamicTypeSize.xxLarge) // a bar, as the system's own
        .animation(SharpitMotion.gated(.snappy), value: chosen)
    }

    private func name(_ kind: SteelMeasure.Kind?) -> String { kind?.name ?? String(localized: "Parcours") }

    private func sign(_ kind: SteelMeasure.Kind?, isChosen: Bool) -> some View {
        HStack(spacing: 6) {
            Image(systemName: kind?.symbol ?? "map.fill").font(.system(size: 15, weight: .semibold))
            if isChosen {
                Text(name(kind)).font(SteelType.font(14, weight: .semibold, relativeTo: .subheadline)).fixedSize()
                    // One word leaves before the other comes: crossing, neither was read.
                    .transition(.asymmetric(insertion: .opacity.animation(.easeOut(duration: 0.2).delay(0.12)), removal: .opacity.animation(.linear(duration: 0.05))))
            }
        }
        .foregroundStyle(isChosen ? SharpitColor.foreground : SharpitColor.slate)
        .padding(.horizontal, isChosen ? 14 : 0)
        .frame(minWidth: 40, minHeight: 40)
        .background { if isChosen { Capsule().fill(SharpitColor.slate.opacity(0.16)).matchedGeometryEffect(id: "seat", in: seat) } }
        .frame(minHeight: 48)
        .contentShape(.rect)
    }
}

/// The streets, from edge to edge, melting into the page.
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

/// The route on its way from the map to the line, its start first, like a thread pulled out straight.
struct SteelUnrolling: View, Animatable {
    let way: [CGPoint]
    let scale: CGFloat
    let morph: SteelMorph
    /// Where the line will stand.
    let field: CGRect
    var unrolled: Double
    var blend: Double
    var run: Double
    var finger: Double?
    @Environment(\.colorScheme) private var colorScheme

    var animatableData: AnimatablePair<Double, AnimatablePair<Double, Double>> {
        get { .init(unrolled, .init(blend, run)) }
        set { (unrolled, blend, run) = (newValue.first, newValue.second.first, newValue.second.second) }
    }

    /// How far a point has come: the start leaves first, the end arrives last.
    nonisolated static func progress(of index: Int, among count: Int, at unrolled: Double) -> Double {
        let late = 0.35 * Double(index) / Double(max(1, count - 1))
        let share = min(1, max(0, (unrolled - late) / 0.65))
        return share * share * (3 - 2 * share)
    }

    var body: some View {
        Canvas { context, size in
            let isDark = colorScheme == .dark, last = max(1, way.count - 1)
            let points = way.indices.prefix(max(2, Int(run * Double(way.count)))).map { index in
                let on = CGPoint(x: size.width / 2 + way[index].x * scale, y: size.height / 2 + way[index].y * scale)
                let off = CGPoint(x: field.minX + 2 + (field.width - 4) * Double(index) / Double(last), y: field.maxY - field.height * morph.rise(index, blend))
                let share = Self.progress(of: index, among: way.count, at: unrolled)
                return CGPoint(x: on.x + (off.x - on.x) * share, y: on.y + (off.y - on.y) * share)
            }
            guard let end = points.last else { return }
            var track = Path()
            track.addLines(points)
            func pen(_ width: CGFloat) -> StrokeStyle { StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round) }
            let rest = 1 - min(1, max(0, unrolled))
            context.stroke(track, with: .color((isDark ? Color.black.opacity(0.55) : .white).opacity(rest)), style: pen(8))
            for index in points.indices.dropLast() {
                var piece = Path()
                piece.move(to: points[index])
                piece.addLine(to: points[index + 1])
                context.stroke(piece, with: .color(morph.hue(index, blend, isDark ? \.dark : \.light)), style: pen(2.7 + 1.8 * rest))
            }
            // Unrolled, the line has its own bead under the finger.
            guard rest > 0 else { return }
            context.opacity = rest
            SteelBead.draw(at: finger.map { points[min(points.count - 1, max(0, Int($0 * Double(points.count - 1))))] } ?? end, radius: 6, in: context)
        }
        .allowsHitTesting(false)
    }
}
