import SwiftUI
import simd

// The sore places on the athlete's body (`docs/adr/0130`): pinned on it whole, or close up on one.

/// How a place is lit: a posture in blue, a pain that is quiet in green, one that is felt in the colour of its strength.
nonisolated enum SteelZoneLight: Equatable {
    case trait, calm, felt(Int)

    /// Past this depth, in metres, a place is on the far side of the body.
    static let behind: Float = -0.055

    init(_ zone: V1SensitiveZone) {
        self = zone.isTrait ? .trait : (zone.severity ?? 0) > 0 ? .felt(zone.severity ?? 0) : .calm
    }

    @MainActor var color: Color {
        switch self {
        case .trait: SteelInk.posture.color
        case .calm: SteelZoneString.calm
        case .felt(let severity): SteelColor.heat(SteelBodyMark.level(ofPain: severity + 3))
        }
    }

    @MainActor var sky: SteelInk {
        switch self {
        case .trait: .posture
        case .calm: .hike
        case .felt(let severity): severity < 4 ? .flame : .rose
        }
    }

    @MainActor func marks(_ part: String?, _ side: String, isDark: Bool) -> [SteelHumanMark] {
        var (red, green, blue): (CGFloat, CGFloat, CGFloat) = (0, 0, 0)
        UIColor(color).resolvedColor(with: UITraitCollection(userInterfaceStyle: isDark ? .dark : .light)).getRed(&red, green: &green, blue: &blue, alpha: nil)
        return SteelBodySpot.marks(part: part, side: side, level: 0).map { SteelHumanMark(point: $0.spot.point, reach: $0.spot.reach, tint: [Float(red), Float(green), Float(blue)]) }
    }
}

/// The body whole, each open place pinned to its name. A name opens its place; the body itself, touched anywhere, says
/// where it hurts.
struct SteelPinnedBody: View {
    let zones: [V1SensitiveZone]
    let offered: [String]
    let shape: SteelHumanShape
    let choose: (V1SensitiveZone) -> Void
    /// A place touched on the body; nil when asked without touching it.
    let touched: (SteelBodySpot?) -> Void

    @State private var turntable = SteelTurntable(facing: SteelPinnedBody.front)
    @State private var size = CGSize.zero
    @Environment(\.colorScheme) private var colorScheme

    private static let front: Float = 0.3

    var body: some View {
        let mesh = SteelHumanMesh.of(shape), isDark = colorScheme == .dark
        SteelHumanSurface(mesh: mesh, look: look(isDark), turntable: turntable)
            .contentShape(.rect)
            .simultaneousGesture(DragGesture(minimumDistance: 12).onChanged(turntable.pull).onEnded(turntable.release))
            .simultaneousGesture(SpatialTapGesture().onEnded { touch in
                guard let mesh, let point = mesh.point(at: touch.location, in: size, turned: turntable.angle),
                      let spot = SteelBodySpot.nearest(to: mesh.place(point), among: SteelBodySpot.all(offered: offered), on: mesh) else { return }
                touched(spot)
            })
            .accessibilityElement()
            .accessibilityLabel("Ton corps")
            .accessibilityAction(named: "J’ai mal quelque part") { touched(nil) }
            .overlay { if let mesh, size.width > 0 { SteelPins(pins: Self.pins(zones, on: mesh, in: size), size: size, turntable: turntable, choose: choose) } }
            .onGeometryChange(for: CGSize.self) { $0.size } action: { size = $0 }
    }

    private func look(_ isDark: Bool) -> SteelHumanLook {
        var look = SteelHumanLook(isDark: isDark)
        // The pains last: where two meet, the one felt is seen.
        look.marks = zones.sorted { $0.isTrait && !$1.isTrait }.flatMap { SteelZoneLight($0).marks($0.bodyPart, $0.side, isDark: isDark) }
        return look
    }

    struct Pin: Identifiable {
        let zone: V1SensitiveZone
        let places: [SIMD3<Float>]
        let isLeft: Bool
        /// The middle of its name, down the page.
        let y: CGFloat
        var id: String { zone.id }
        var isBehind: Bool { places.allSatisfy { $0.z < SteelZoneLight.behind } }
    }

    nonisolated static let gap: CGFloat = 54
    private static let most = 4

    /// Each name on the side its place is seen on from the front, one on both sides where there is less; then pushed apart.
    static func pins(_ zones: [V1SensitiveZone], on mesh: SteelHumanMesh, in size: CGSize) -> [Pin] {
        let placed = zones.compactMap { zone -> (zone: V1SensitiveZone, places: [SIMD3<Float>])? in
            let places = SteelBodySpot.marks(part: zone.bodyPart, side: zone.side, level: 0).map { $0.spot.place(on: mesh) }
            return places.isEmpty ? nil : (zone, places)
        }
        .sorted { $0.places[0].y > $1.places[0].y }
        var sides: [Bool: [(zone: V1SensitiveZone, places: [SIMD3<Float>], y: CGFloat)]] = [true: [], false: []]
        for one in placed {
            let isOneSided = one.places.count == 1 && abs(one.places[0].x) > 0.03
            // The body's own left is on the right of who looks at it.
            let fewer = (sides[true]?.count ?? 0) <= (sides[false]?.count ?? 0), isLeft = isOneSided ? one.places[0].x < 0 : fewer
            let y = SteelHumanMesh.seen(one.places[0], in: size, turned: front).at.y
            guard (sides[isLeft]?.count ?? 0) < most else { continue }
            sides[isLeft]?.append((one.zone, one.places, y))
        }
        return sides.flatMap { isLeft, ones in
            zip(ones, spread(ones.map(\.y), in: size.height)).map { one, y in Pin(zone: one.zone, places: one.places, isLeft: isLeft, y: y) }
        }
    }

    /// Names one above the other never touch, and all stay beside the body.
    nonisolated static func spread(_ wanted: [CGFloat], in height: CGFloat) -> [CGFloat] {
        var placed = wanted
        for index in placed.indices.dropFirst() { placed[index] = max(placed[index], placed[index - 1] + gap) }
        for index in placed.indices.reversed() {
            let lowest = index + 1 < placed.count ? placed[index + 1] - gap : height - gap / 2
            placed[index] = min(placed[index], lowest)
        }
        return placed
    }
}

/// The names beside the body, each at the end of its thread.
private struct SteelPins: View {
    let pins: [SteelPinnedBody.Pin]
    let size: CGSize
    let turntable: SteelTurntable
    let choose: (V1SensitiveZone) -> Void
    /// How wide each name is drawn: its thread starts there.
    @State private var widths: [String: CGFloat] = [:]

    private static let wide: CGFloat = 104

    var body: some View {
        ZStack(alignment: .topLeading) {
            SteelThreads(pins: pins, size: size, widths: widths.mapValues { $0 + 6 }, turntable: turntable)
            ForEach(pins) { pin in
                Button { choose(pin.zone) } label: {
                    VStack(alignment: pin.isLeft ? .leading : .trailing, spacing: 1) {
                        Text(pin.zone.title).font(SteelType.fixed(14, weight: .semibold)).lineLimit(2)
                        Text([pin.isBehind ? String(localized: "derrière") : nil, SteelZoneWords.state(pin.zone)].compactMap(\.self).joined(separator: ", ")).font(SteelType.fixed(12)).foregroundStyle(SharpitColor.slate).lineLimit(1)
                    }
                    .multilineTextAlignment(pin.isLeft ? .leading : .trailing)
                    .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { widths[pin.id] = $0 }
                    .frame(width: Self.wide, height: SteelPinnedBody.gap, alignment: pin.isLeft ? .leading : .trailing).contentShape(.rect)
                }
                .buttonStyle(.plain)
                .position(x: pin.isLeft ? Self.wide / 2 : size.width - Self.wide / 2, y: pin.y)
            }
        }
    }
}

/// The threads follow the body as it turns: they alone are drawn again.
private struct SteelThreads: View {
    let pins: [SteelPinnedBody.Pin]
    let size: CGSize
    /// How far from the edge each one starts.
    let widths: [String: CGFloat]
    let turntable: SteelTurntable
    @State private var angle: Float?

    var body: some View {
        let angle = angle ?? turntable.angle
        Canvas { context, _ in
            for pin in pins { thread(pin, angle, context) }
        }
        .allowsHitTesting(false).accessibilityHidden(true)
        .onAppear { turntable.onTurn = { self.angle = $0 } }
        .onDisappear { turntable.onTurn = nil }
    }

    /// From the name to its place; dashed to one on the far side.
    private func thread(_ pin: SteelPinnedBody.Pin, _ angle: Float, _ context: GraphicsContext) {
        let seen = pin.places.map { SteelHumanMesh.seen($0, in: size, turned: angle) }
        guard let start = widths[pin.id], let nearest = seen.min(by: { pin.isLeft ? $0.at.x < $1.at.x : $0.at.x > $1.at.x }) else { return }
        let isBehind = nearest.near < SteelZoneLight.behind, color = SteelZoneLight(pin.zone).color
        let from = CGPoint(x: pin.isLeft ? start : size.width - start, y: pin.y)
        context.stroke(Path { path in
            path.move(to: from)
            path.addLine(to: nearest.at)
        }, with: .color(color), style: StrokeStyle(lineWidth: 1.5, lineCap: .round, dash: isBehind ? [2, 4] : []))
        let head = Path(ellipseIn: CGRect(x: nearest.at.x - 5, y: nearest.at.y - 5, width: 10, height: 10))
        if !isBehind { context.fill(head, with: .color(.white)) }
        context.stroke(head, with: .color(color), lineWidth: 2.5)
    }
}

/// One place close up, from the side it is seen on. A finger still turns the body.
struct SteelZoneClose: View {
    let part: String?
    let side: String
    let light: SteelZoneLight
    let shape: SteelHumanShape
    var height: CGFloat = 320
    @State private var turntable = SteelTurntable()
    @State private var size = CGSize.zero
    @State private var isTurned = false
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let mesh = SteelHumanMesh.of(shape), isDark = colorScheme == .dark, marks = light.marks(part, side, isDark: isDark), places = mesh.map { mesh in marks.map { mesh.place($0.point) } } ?? []
        let isBehind = !places.isEmpty && places.allSatisfy { $0.z < SteelZoneLight.behind }, facing: Float = isBehind ? .pi : 0.2
        // A pair is seen whole, one alone closer.
        let zoom = SteelHumanMesh.zoom(on: places, by: places.count > 1 ? 2.6 : 3, in: size, turned: facing)
        SteelHumanSurface(mesh: mesh, look: look(marks, zoom, isDark), turntable: turntable)
            .frame(height: height)
            .contentShape(.rect)
            .simultaneousGesture(DragGesture(minimumDistance: 12).onChanged(turntable.pull).onEnded(turntable.release))
            .onGeometryChange(for: CGSize.self) { $0.size } action: { size = $0 }
            .onChange(of: facing, initial: true) { _, side in
                // Found already turned the first time, turned under the eye after.
                if isTurned { turntable.face(side) } else { turntable = SteelTurntable(facing: side) }
                isTurned = true
            }
            .mask { LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.1), .init(color: .black, location: 0.84), .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom) }
            .padding(.horizontal, -24)
            .accessibilityHidden(true)
    }

    private func look(_ marks: [SteelHumanMark], _ zoom: SteelHumanZoom, _ isDark: Bool) -> SteelHumanLook {
        var look = SteelHumanLook(isDark: isDark)
        (look.marks, look.zoom) = (marks, zoom)
        return look
    }
}

/// One place in a small round picture, at the head of its row.
struct SteelZoneCoin: View {
    let zone: V1SensitiveZone
    let shape: SteelHumanShape
    @State private var picture: UIImage?
    @Environment(\.colorScheme) private var colorScheme

    private static let size = CGSize(width: 62, height: 62)

    var body: some View {
        ZStack {
            if let picture { Image(uiImage: picture).resizable() }
            Circle().strokeBorder(SteelZoneLight(zone).color, lineWidth: 2)
        }
        .frame(width: Self.size.width, height: Self.size.height).clipShape(.circle)
        .accessibilityHidden(true)
        .onChange(of: colorScheme, initial: true) { _, scheme in picture = drawn(isDark: scheme == .dark) }
    }

    private func drawn(isDark: Bool) -> UIImage? {
        guard let mesh = SteelHumanMesh.of(shape) else { return nil }
        // One side is enough to know the place.
        let marks = SteelZoneLight(zone).marks(zone.bodyPart, zone.side, isDark: isDark), places = marks.prefix(1).map { mesh.place($0.point) }
        let facing: Float = (places.first?.z ?? 0) < SteelZoneLight.behind ? .pi : 0.2
        var look = SteelHumanLook(isDark: isDark)
        (look.marks, look.zoom) = (marks, SteelHumanMesh.zoom(on: places, by: 5, in: Self.size, turned: facing))
        return mesh.picture(look, turned: facing, size: Self.size, scale: 3)
    }
}
