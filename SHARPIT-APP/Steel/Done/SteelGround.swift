import MapKit
import SwiftUI

/// The real map of a session, engraved: no colour, no places, only the streets sunk in the plate. Its
/// route is laid in the same units, so both grow together.
nonisolated struct SteelGround: Sendable {
    /// The streets as a cut: opaque where the steel is dug. Nil when the map did not come: the route
    /// is milled in a bare plate.
    let cut: CGImage?
    let size: CGSize
    /// The route at every point of the session, from the plate's centre.
    let way: [CGPoint]
    /// How much larger the page shows it than the day does.
    let zoom: CGFloat

    static let daySize = CGSize(width: 354, height: 190)
    static let pageSize = CGSize(width: 354, height: 290)
    static let mapSize = CGSize(width: 354, height: 520)

    enum Use: Hashable, Sendable {
        /// The plate of a session, from the day's size to the page's.
        case plate
        /// The map opened whole.
        case map
    }
}

/// Cuts the plates, and keeps them while the app runs.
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
        guard cuts[key]?.cut == nil, route.count > 8, cutting.insert(key).inserted else { return }
        defer { cutting.remove(key) }
        guard let ground = await SteelEngraver.engrave(route, for: use) else { return }
        withAnimation(.easeOut(duration: 0.4)) { cuts[key] = ground }
    }
}

nonisolated enum SteelEngraver {
    /// The map is asked smaller than it is shown, then drawn larger before it is cut: its streets stay
    /// sharp and none carries its name.
    private static let detail: CGFloat = 1.6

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
        case .map:
            return Framing(unitsPerPoint: points(SteelGround.mapSize, 34), zoom: 1, canvas: SteelGround.mapSize)
        case .plate:
            let page = points(SteelGround.pageSize, 26)
            let day = points(SteelGround.daySize, 22)
            let zoom = min(1.8, max(1, day / page))
            // Seen from the day, the same plate shows more ground around the route.
            return Framing(unitsPerPoint: page, zoom: zoom, canvas: CGSize(
                width: SteelGround.pageSize.width * zoom + 12, height: max(SteelGround.pageSize.height, SteelGround.daySize.height * zoom) + 12
            ))
        }
    }

    @concurrent
    static func engrave(_ route: [V1ActivityCoordinate], for use: SteelGround.Use) async -> SteelGround? {
        let marks = route.map { MKMapPoint(CLLocationCoordinate2D(latitude: $0.latitude, longitude: $0.longitude)) }
        guard let first = marks.first else { return nil }
        let bounds = marks.dropFirst().reduce(MKMapRect(origin: first, size: .init())) { $0.union(MKMapRect(origin: $1, size: .init())) }
        let framing = framing(width: bounds.width, height: bounds.height, for: use)
        let (width, height) = (Double(framing.canvas.width) * framing.unitsPerPoint, Double(framing.canvas.height) * framing.unitsPerPoint)

        let options = MKMapSnapshotter.Options()
        options.mapRect = MKMapRect(x: bounds.midX - width / 2, y: bounds.midY - height / 2, width: width, height: height)
        options.size = CGSize(width: framing.canvas.width / detail, height: framing.canvas.height / detail)
        let look = MKStandardMapConfiguration(elevationStyle: .flat, emphasisStyle: .muted)
        look.pointOfInterestFilter = .excludingAll
        options.preferredConfiguration = look
        options.traitCollection = UITraitCollection {
            $0.userInterfaceStyle = .dark
            $0.displayScale = 3
        }
        let map = try? await MKMapSnapshotter(options: options).start().image.cgImage
        let xs = SteelMeasureReading.resampled(marks.map { ($0.x - bounds.midX) / framing.unitsPerPoint }, reach: reach(marks.count))
        let ys = SteelMeasureReading.resampled(marks.map { ($0.y - bounds.midY) / framing.unitsPerPoint }, reach: reach(marks.count))
        return SteelGround(cut: map.flatMap(cut), size: framing.canvas, way: zip(xs, ys).map { CGPoint(x: $0, y: $1) }, zoom: framing.zoom)
    }

    /// Calms the jitter of the GPS without cutting its corners.
    private static func reach(_ count: Int) -> Double { max(1, Double(count) / Double(SteelMeasure.points)) }

    /// Light is depth: the ground, by far the commonest tone, is left whole and what is brighter is dug.
    private static func cut(_ map: CGImage) -> CGImage? {
        let width = Int(CGFloat(map.width) * detail)
        let height = Int(CGFloat(map.height) * detail)
        var tones = [UInt8](repeating: 0, count: width * height)
        guard let grey = CGColorSpace(name: CGColorSpace.linearGray), let colour = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: &tones, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width, space: grey, bitmapInfo: 0)
        else { return nil }
        context.interpolationQuality = .high
        context.setBlendMode(.copy)
        context.draw(map, in: CGRect(x: 0, y: 0, width: width, height: height))

        var counts = [Int](repeating: 0, count: 256)
        for tone in tones { counts[Int(tone)] += 1 }
        let ground = max(1, Double(counts.indices.max { counts[$0] < counts[$1] } ?? 1))
        func light(_ tone: Int) -> Double { (Double(tone) - ground * 1.18) / (ground * 1.75) }
        let depths = (0..<256).map { UInt8(min(1, max(0, light($0))) * 255) }
        // Far brighter than any street, it is a name: neither it nor its edge is dug.
        let names = spread(tones.map { light(Int($0)) > 0.62 }, width: width, height: height, reach: Int(detail * 3))
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        for index in tones.indices where !names[index] { pixels[index * 4 + 3] = depths[Int(tones[index])] }
        guard let data = CGDataProvider(data: Data(pixels) as CFData) else { return nil }
        return CGImage(
            width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4, space: colour,
            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue), provider: data, decode: nil,
            shouldInterpolate: true, intent: .defaultIntent
        )
    }

    /// A mask grown by `reach` on every side, a row then a column at a time.
    private static func spread(_ mask: [Bool], width: Int, height: Int, reach: Int) -> [Bool] {
        func pass(_ mask: [Bool], lines: Int, length: Int, at: (Int, Int) -> Int) -> [Bool] {
            var grown = mask
            for line in 0..<lines {
                var left = 0
                for place in 0..<length {
                    if mask[at(line, place)] { left = reach + 1 }
                    if left > 0 { grown[at(line, place)] = true; left -= 1 }
                }
                left = 0
                for place in stride(from: length - 1, through: 0, by: -1) {
                    if mask[at(line, place)] { left = reach + 1 }
                    if left > 0 { grown[at(line, place)] = true; left -= 1 }
                }
            }
            return grown
        }
        guard mask.contains(true) else { return mask }
        let across = pass(mask, lines: height, length: width) { $0 * width + $1 }
        return pass(across, lines: width, length: height) { $1 * width + $0 }
    }
}
