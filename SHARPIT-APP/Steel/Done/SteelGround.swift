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

    // shortcut: kept in memory only, so each launch asks MapKit once more; write them to disk if the plate is seen arriving too often.
    private var cuts: [Key: SteelGround] = [:]
    @ObservationIgnored private var cutting: Set<Key> = []

    func ground(of id: String, for use: SteelGround.Use) -> SteelGround? { cuts[Key(id: id, use: use)] }

    func cut(_ id: String, route: [V1ActivityCoordinate], for use: SteelGround.Use) async {
        let key = Key(id: id, use: use)
        guard cuts[key]?.light == nil, route.count > 8, cutting.insert(key).inserted else { return }
        defer { cutting.remove(key) }
        guard let ground = await SteelEngraver.engrave(route, for: use) else { return }
        withAnimation(.easeOut(duration: 0.4)) { cuts[key] = ground }
    }
}

nonisolated enum SteelEngraver {
    /// How a route sits on the plate: map units to a point, and the plate that holds both sizes.
    struct Framing: Equatable {
        var unitsPerPoint: Double
        var zoom: CGFloat
        var canvas: CGSize
    }

    static func framing(width: Double, height: Double, for use: SteelGround.Use) -> Framing {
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
                width: SteelGround.pageSize.width * zoom + 12, height: max(SteelGround.pageSize.height, SteelGround.daySize.height * zoom) + 12
            ))
        case .head:
            // Clear of the bar above and of the page below.
            let head = SteelGround.headSize
            return Framing(unitsPerPoint: max(width / Double(head.width - 150), height / Double(head.height - 215), 0.5), zoom: 1, canvas: head)
        }
    }

    @concurrent
    static func engrave(_ route: [V1ActivityCoordinate], for use: SteelGround.Use) async -> SteelGround? {
        let marks = route.map { MKMapPoint(CLLocationCoordinate2D(latitude: $0.latitude, longitude: $0.longitude)) }
        guard let first = marks.first else { return nil }
        let bounds = marks.dropFirst().reduce(MKMapRect(origin: first, size: .init())) { $0.union(MKMapRect(origin: $1, size: .init())) }
        let framing = framing(width: bounds.width, height: bounds.height, for: use)
        let (width, height) = (Double(framing.canvas.width) * framing.unitsPerPoint, Double(framing.canvas.height) * framing.unitsPerPoint)

        let area = MKMapRect(x: bounds.midX - width / 2, y: bounds.midY - height / 2, width: width, height: height)
        async let light = picture(of: area, size: framing.canvas, .light)
        async let dark = picture(of: area, size: framing.canvas, .dark)
        let xs = SteelMeasureReading.resampled(marks.map { ($0.x - bounds.midX) / framing.unitsPerPoint }, reach: reach(marks.count))
        let ys = SteelMeasureReading.resampled(marks.map { ($0.y - bounds.midY) / framing.unitsPerPoint }, reach: reach(marks.count))
        return await SteelGround(light: light, dark: dark, size: framing.canvas, way: zip(xs, ys).map { CGPoint(x: $0, y: $1) }, zoom: framing.zoom)
    }

    /// Calms the jitter of the GPS without cutting its corners.
    private static func reach(_ count: Int) -> Double { max(1, Double(count) / Double(SteelMeasure.points)) }

    private static func picture(of area: MKMapRect, size: CGSize, _ style: UIUserInterfaceStyle) async -> CGImage? {
        let options = MKMapSnapshotter.Options()
        options.mapRect = area
        options.size = size
        let look = MKStandardMapConfiguration(elevationStyle: .flat, emphasisStyle: .muted)
        look.pointOfInterestFilter = .excludingAll
        options.preferredConfiguration = look
        options.traitCollection = UITraitCollection {
            $0.userInterfaceStyle = style
            $0.displayScale = 3
        }
        return try? await MKMapSnapshotter(options: options).start().image.cgImage
    }
}
