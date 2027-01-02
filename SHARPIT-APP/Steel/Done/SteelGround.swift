import MapKit
import SwiftUI

/// The real map of a session, as Apple draws it, muted. Its route is laid in the same units, so both
/// grow together.
nonisolated struct SteelGround: Sendable {
    /// Nil when the map did not come: the route is drawn on a bare tile.
    let light: CGImage?
    let dark: CGImage?
    let size: CGSize
    /// The route at every point of the session, from the plate's centre.
    let way: [CGPoint]
    /// How much larger the page shows it than the day does.
    let zoom: CGFloat

    static let daySize = CGSize(width: 354, height: 190)
    static let pageSize = CGSize(width: 354, height: 290)
    /// The widest the plate is ever laid: past the picture it showed two bare bands, on an iPad first.
    static func widest(isPad: Bool) -> CGFloat { isPad ? 640 : 440 }
    /// Under the bar and behind the name of its page: the route keeps to the middle.
    static let headSize = CGSize(width: 440, height: 400)

    enum Use: Hashable, Sendable {
        /// The plate of a session, from the day's size to the page's.
        case plate
        /// The head of a session's page, and its posters.
        case head
    }
}

/// Asks for the maps, and keeps them while the app runs.
@Observable
final class SteelGrounds {
    static let shared = SteelGrounds()

    private struct Key: Hashable {
        var id: String
        var use: SteelGround.Use
    }

    private var cuts: [Key: SteelGround] = [:]
    @ObservationIgnored private var cutting: Set<Key> = []

    func ground(of id: String, for use: SteelGround.Use) -> SteelGround? { cuts[Key(id: id, use: use)] }

    func cut(_ id: String, route: [V1ActivityCoordinate], for use: SteelGround.Use) async {
        let key = Key(id: id, use: use)
        guard cuts[key]?.light == nil, route.count > 8, cutting.insert(key).inserted else { return }
        defer { cutting.remove(key) }
        // The course stands at once, the streets come under it.
        if cuts[key] == nil { cuts[key] = await SteelEngraver.lay(route, for: use) }
        guard let ground = await SteelEngraver.engrave(route, of: id, for: use) else { return }
        withAnimation(.easeOut(duration: 0.4)) { cuts[key] = ground }
    }

    /// Draws a map ahead and leaves it on the disk: in memory, a week of them would weigh a hundred megabytes.
    func keep(_ id: String, route: [V1ActivityCoordinate], for use: SteelGround.Use) async {
        let key = Key(id: id, use: use)
        guard cuts[key]?.light == nil, route.count > 8, !cutting.contains(key) else { return }
        await SteelEngraver.keep(route, of: id, for: use)
    }
}

nonisolated enum SteelEngraver {
    /// How a route sits on the plate: map units to a point, and the plate that holds both sizes.
    struct Framing: Equatable {
        var unitsPerPoint: Double
        var zoom: CGFloat
        var canvas: CGSize
    }

    static func framing(width: Double, height: Double, for use: SteelGround.Use, isPad: Bool = false) -> Framing {
        func points(_ size: CGSize, _ inset: CGFloat) -> Double {
            max(width / Double(size.width - inset * 2), height / Double(size.height - inset * 2), 0.5)
        }
        switch use {
        case .plate:
            let page = points(SteelGround.pageSize, 26)
            let day = points(SteelGround.daySize, 22)
            let zoom = min(1.8, max(1, day / page))
            // Seen from the day, the same plate shows more ground around the route.
            return Framing(unitsPerPoint: page, zoom: zoom, canvas: CGSize(
                width: SteelGround.widest(isPad: isPad) * zoom + 12, height: max(SteelGround.pageSize.height, SteelGround.daySize.height * zoom) + 12
            ))
        case .head:
            // Clear of the bar above and of the page below.
            let head = SteelGround.headSize
            return Framing(unitsPerPoint: max(width / Double(head.width - 150), height / Double(head.height - 215), 0.5), zoom: 1, canvas: head)
        }
    }

    /// The course alone, before its streets.
    @concurrent
    static func lay(_ route: [V1ActivityCoordinate], for use: SteelGround.Use) async -> SteelGround? {
        let marks = marks(of: route)
        guard let (bounds, _, framing) = await area(of: marks, for: use) else { return nil }
        let xs = SteelMeasureReading.resampled(marks.map { ($0.x - bounds.midX) / framing.unitsPerPoint }, reach: reach(marks.count))
        let ys = SteelMeasureReading.resampled(marks.map { ($0.y - bounds.midY) / framing.unitsPerPoint }, reach: reach(marks.count))
        return SteelGround(light: nil, dark: nil, size: framing.canvas, way: zip(xs, ys).map { CGPoint(x: $0, y: $1) }, zoom: framing.zoom)
    }

    @concurrent
    static func engrave(_ route: [V1ActivityCoordinate], of id: String, for use: SteelGround.Use) async -> SteelGround? {
        guard let bare = await lay(route, for: use), let (_, area, framing) = await area(of: marks(of: route), for: use) else { return nil }
        async let light = picture(of: area, size: framing.canvas, .light, use, session: id)
        async let dark = picture(of: area, size: framing.canvas, .dark, use, session: id)
        return await SteelGround(light: light, dark: dark, size: bare.size, way: bare.way, zoom: bare.zoom)
    }

    @concurrent
    static func keep(_ route: [V1ActivityCoordinate], of id: String, for use: SteelGround.Use) async {
        guard let (_, area, framing) = await area(of: marks(of: route), for: use) else { return }
        for style in [UIUserInterfaceStyle.light, .dark] where !SteelGroundShelf.has(name(id, area, style)) {
            _ = await picture(of: area, size: framing.canvas, style, use, session: id)
        }
    }

    private static func marks(of route: [V1ActivityCoordinate]) -> [MKMapPoint] {
        route.map { MKMapPoint(CLLocationCoordinate2D(latitude: $0.latitude, longitude: $0.longitude)) }
    }

    private static func area(of marks: [MKMapPoint], for use: SteelGround.Use) async -> (bounds: MKMapRect, area: MKMapRect, framing: Framing)? {
        guard let first = marks.first else { return nil }
        let bounds = marks.dropFirst().reduce(MKMapRect(origin: first, size: .init())) { $0.union(MKMapRect(origin: $1, size: .init())) }
        let framing = framing(width: bounds.width, height: bounds.height, for: use, isPad: await UIDevice.current.userInterfaceIdiom == .pad)
        let (width, height) = (Double(framing.canvas.width) * framing.unitsPerPoint, Double(framing.canvas.height) * framing.unitsPerPoint)
        return (bounds, MKMapRect(x: bounds.midX - width / 2, y: bounds.midY - height / 2, width: width, height: height), framing)
    }

    /// A course drawn again, or framed another way, is another map.
    static func name(_ id: String, _ area: MKMapRect, _ style: UIUserInterfaceStyle) -> String {
        "\(id)-\(Int(area.midX))-\(Int(area.midY))-\(Int(area.width))-\(style == .dark ? "dark" : "light")"
    }

    /// Calms the jitter of the GPS without cutting its corners.
    private static func reach(_ count: Int) -> Double { max(1, Double(count) / Double(SteelMeasure.points)) }

    private static func picture(of area: MKMapRect, size: CGSize, _ style: UIUserInterfaceStyle, _ use: SteelGround.Use, session id: String) async -> CGImage? {
        let name = name(id, area, style)
        if let kept = SteelGroundShelf.read(name) { return kept }
        let options = MKMapSnapshotter.Options()
        options.mapRect = area
        // MapKit draws nothing at a scale the screen does not have: twice on an iPad and on some iPhones. The plate is then
        // drawn larger, which gives back the detail; an iPad also shows the head larger.
        let (screen, isPad, traits) = await MainActor.run {
            let screen = UIScreen.main.scale
            return (screen, UIDevice.current.userInterfaceIdiom == .pad, UITraitCollection {
                $0.userInterfaceStyle = style
                $0.displayScale = screen
            })
        }
        let grown = !isPad ? max(1, 3 / screen) : use == .head ? SteelDoneHero.widest : 1
        options.size = CGSize(width: size.width * grown, height: size.height * grown)
        let look = MKStandardMapConfiguration(elevationStyle: .flat, emphasisStyle: .muted)
        look.pointOfInterestFilter = .excludingAll
        options.preferredConfiguration = look
        options.traitCollection = traits
        guard let drawn = try? await MKMapSnapshotter(options: options).start().image.cgImage else { return nil }
        SteelGroundShelf.write(drawn, name)
        return drawn
    }
}

/// The maps already drawn, beside the sessions they belong to: they leave with them at sign-out.
nonisolated enum SteelGroundShelf {
    static func has(_ name: String) -> Bool { ActivityDiskCache.shared.has(.map, id: name) }

    /// Decoded here, off the main thread, not at the first drawing.
    static func read(_ name: String) -> CGImage? {
        ActivityDiskCache.shared.read(.map, id: name).flatMap { UIImage(data: $0.data)?.preparingForDisplay()?.cgImage }
    }

    static func write(_ picture: CGImage, _ name: String) {
        guard let data = UIImage(cgImage: picture).heicData() else { return }
        ActivityDiskCache.shared.write(data, .map, id: name)
    }
}
