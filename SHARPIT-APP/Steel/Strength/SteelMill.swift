import RealityKit
import SwiftUI

/// The exercise figure turned in the same steel as the buttons: what works is tempered, its part takes
/// the heat colours.
@MainActor
enum SteelMill {
    /// What of the figure is hot.
    enum Heat: Equatable {
        /// The parts a movement works, all through the temper.
        case movement(SteelMuscles.Work)
        /// Each part at its own level, 0.4 to 1.
        case levels([SteelMuscles.Part: Double])
        /// Places on the body, each at its own level.
        case marks([SteelBodyMark])
    }

    static func palette(_ heat: Heat, dark: Bool) -> MannequinPalette {
        var palette = MannequinPalette(
            limb: steel(0.86, rough: 0.26), trunk: steel(0.74, rough: 0.34), shorts: steel(0.74, rough: 0.34),
            frame: steel(0.34, rough: 0.4), pad: steel(0.42, rough: 0.62), mat: steel(dark ? 0.3 : 0.62, rough: 0.7), load: steel(0.22, rough: 0.3)
        )
        switch heat {
        case .movement(let work):
            for part in work.target.map(SteelMuscles.parts) ?? [] { palette.parts[part.rawValue] = tempered }
        case .levels(let levels):
            for (part, level) in levels { palette.parts[part.rawValue] = hot(level) }
        case .marks: break
        }
        return palette
    }

    private static func steel(_ white: CGFloat, rough: Float) -> PhysicallyBasedMaterial {
        var steel = PhysicallyBasedMaterial()
        steel.baseColor = .init(tint: UIColor(red: white * 0.97, green: white * 0.985, blue: white, alpha: 1))
        steel.metallic = 1.0
        steel.roughness = .init(floatLiteral: rough)
        return steel
    }

    private static let temper: [(at: Double, tint: UInt32)] = [(0, 0xD9A441), (0.26, 0xD0672F), (0.5, 0xA0487E), (0.76, 0x4653C8), (1, 0x2F7FC4)]

    private static let tempered: PhysicallyBasedMaterial = poured(temper.map { (CGFloat($0.at), UIColor(steel: $0.tint)) })
    private static var levels: [Int: PhysicallyBasedMaterial] = [:]

    /// One level of heat, still alive: a short stretch of the temper, never a flat paint.
    static func hot(_ level: Double) -> PhysicallyBasedMaterial {
        let key = Int((level * 50).rounded())
        if let known = levels[key] { return known }
        let place = (level - 0.42) / 0.58
        let made = poured([(0, shade(place - 0.16)), (0.5, shade(place + 0.02)), (1, shade(place + 0.2))])
        levels[key] = made
        return made
    }

    private static func shade(_ place: Double) -> UIColor {
        let place = min(1, max(0, place))
        for (cool, warm) in zip(temper, temper.dropFirst()) where place <= warm.at {
            return UIColor(Color(steel: cool.tint).mix(with: Color(steel: warm.tint), by: (place - cool.at) / (warm.at - cool.at)))
        }
        return UIColor(steel: temper[temper.count - 1].tint)
    }

    private static func poured(_ stops: [(CGFloat, UIColor)]) -> PhysicallyBasedMaterial {
        var metal = PhysicallyBasedMaterial()
        let image = picture(64, 256) { gradient(stops, in: $0, height: 256) }
        if let image, let texture = try? TextureResource(image: image, options: .init(semantic: .color)) {
            metal.baseColor = .init(tint: .white, texture: .init(texture))
        } else {
            metal.baseColor = .init(tint: stops[stops.count / 2].1)
        }
        metal.metallic = 0.82
        metal.roughness = 0.3
        return metal
    }

    /// A workshop: soft white above, long windows, a dark floor line. All that steel needs to look like
    /// steel is something to reflect.
    static let studio: EnvironmentResource? = {
        let image = picture(1024, 512) { context in
            gradient([
                (0, UIColor(steel: 0x6A7077)), (0.36, UIColor(steel: 0x4A4F55)), (0.47, UIColor(steel: 0x24282C)),
                (0.52, UIColor(steel: 0xAEB4BA)), (0.74, UIColor(steel: 0xE4E8EB)), (1, .white),
            ], in: context, height: 512)
            for (x, width, white) in [(90, 130, 1), (430, 60, 0.95), (690, 170, 1)] as [(CGFloat, CGFloat, CGFloat)] {
                context.setFillColor(UIColor(white: white, alpha: 0.95).cgColor)
                context.fill(CGRect(x: x, y: 262, width: width, height: 190))
            }
            for (x, width) in [(270, 90), (560, 70), (900, 80)] as [(CGFloat, CGFloat)] {
                context.setFillColor(UIColor(white: 0.16, alpha: 0.75).cgColor)
                context.fill(CGRect(x: x, y: 230, width: width, height: 170))
            }
        }
        return image.flatMap { try? EnvironmentResource(equirectangular: $0) }
    }()

    private static func picture(_ width: Int, _ height: Int, _ draw: (CGContext) -> Void) -> CGImage? {
        guard let space = CGColorSpace(name: CGColorSpace.sRGB), let context = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: space,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        draw(context)
        return context.makeImage()
    }

    private static func gradient(_ stops: [(CGFloat, UIColor)], in context: CGContext, height: CGFloat) {
        guard let gradient = CGGradient(
            colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: stops.map(\.1.cgColor) as CFArray, locations: stops.map(\.0)
        ) else { return }
        context.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: 0, y: height), options: [])
    }
}

/// A figure on its own ground, lit and framed: what the live view shows and what the pictures are taken
/// of.
@MainActor
struct SteelFigureScene {
    let rig: MannequinRig
    /// Turned by the finger: the figure stands on it, its middle at the centre.
    let table = Entity()
    let lights: [Entity]
    let camera = PerspectiveCamera()

    /// `hold` is a point of the repetition, nil for the whole of it; `wide` the picture's width over its
    /// height.
    init(_ motion: ExerciseMotion, heat: SteelMill.Heat, dark: Bool, hold: Double?, wide: Double, from view: SIMD3<Float>) {
        rig = MannequinRig(motion, dark: dark, palette: SteelMill.palette(heat, dark: dark))
        rig.pose(motion, at: hold ?? 0)
        let (middle, _) = Mannequin.bounds(motion)
        rig.root.position = -middle
        table.addChild(rig.root)

        let key = DirectionalLight()
        key.light.intensity = 2_600
        key.look(at: .zero, from: [1.2, 2.6, 2], relativeTo: nil)
        if let studio = SteelMill.studio {
            let light = Entity()
            light.components.set(ImageBasedLightComponent(source: .single(studio), intensityExponent: dark ? 0.1 : 0.55))
            Self.light(table, by: light)
            lights = [key, light]
        } else {
            lights = [key]
        }
        if case .marks(let marks) = heat { for mark in marks { rig.root.addChild(mark.entity(on: motion)) } }
        let lens = SteelFigureLens(motion, still: hold, wide: Float(wide), from: view)
        camera.camera.fieldOfViewInDegrees = SteelFigureLens.angle
        camera.look(at: lens.aim, from: lens.eye, relativeTo: nil)
    }

    private static func light(_ entity: Entity, by light: Entity) {
        entity.components.set(ImageBasedLightReceiverComponent(imageBasedLight: light))
        for child in entity.children { Self.light(child, by: light) }
    }
}

/// Where the figure is looked at from, as near as the whole repetition allows: nothing leaves the frame.
nonisolated struct SteelFigureLens: Sendable {
    static let angle: Float = 31

    let middle: SIMD3<Float>
    let aim: SIMD3<Float>
    let eye: SIMD3<Float>
    private let right: SIMD3<Float>
    private let up: SIMD3<Float>
    private let toward: SIMD3<Float>

    init(_ motion: ExerciseMotion, still: Double?, wide: Float, from: SIMD3<Float>) {
        let view = simd_normalize(from), (middle, whole) = Mannequin.bounds(motion)
        let right = simd_normalize(simd_cross(SIMD3<Float>(0, 1, 0), view)), up = simd_cross(view, right)
        var low = SIMD2<Float>(repeating: 9), high = SIMD2<Float>(repeating: -9)
        func hold(_ point: SIMD3<Float>, reach: Float) {
            let seen = SIMD2(simd_dot(point - middle, right), simd_dot(point - middle, up))
            low = simd_min(low, seen - reach)
            high = simd_max(high, seen + reach)
        }
        for time in still.map({ [$0] }) ?? (0...8).map({ Double($0) / 8 }) {
            for bone in Mannequin.bones(motion, at: time) {
                hold(bone.from, reach: 0.1)
                hold(bone.to, reach: bone.segment == "neck" ? 0.32 : 0.12)
            }
        }
        // What it stands or lies on, and the shadow under it: cut by the frame, they would show its edge.
        for prop in motion.props where [.bench, .mat, .block].contains(prop.kind) {
            let at = Mannequin.vector(prop.at ?? [0, 0.42, 0]), size = Mannequin.vector(prop.size ?? [1.2, 0.06, 0.3]) / 2
            for x: Float in [-1, 1] { for z: Float in [-1, 1] { hold(at + prop.tilt.act([size.x * x, 0, size.z * z]), reach: 0.03) } }
        }
        let radius = whole - 0.3
        for step in 0..<16 {
            let angle = Float(step) * .pi / 8
            hold([middle.x + cos(angle) * radius * 0.8, 0, middle.z + sin(angle) * radius * 0.6], reach: 0.02)
        }
        let half = (high - low) / 2, centre = (high + low) / 2
        let distance = max(half.y, half.x / wide) / tan(Self.angle / 2 * .pi / 180) * 1.03 + 0.35
        (self.middle, self.right, self.up, toward) = (middle, right, up, view)
        aim = right * centre.x + up * centre.y
        eye = aim + view * distance
    }

    /// Where a point of the figure falls on the picture, once the figure is turned by `angle`.
    func place(_ point: SIMD3<Float>, turned angle: Float, in size: CGSize) -> CGPoint {
        let seen = simd_quatf(angle: angle, axis: [0, 1, 0]).act(point - middle) - eye
        let depth = -simd_dot(seen, toward), scale = Float(size.height) / 2 / tan(Self.angle / 2 * .pi / 180) / depth
        return CGPoint(x: size.width / 2 + CGFloat(simd_dot(seen, right) * scale), y: size.height / 2 - CGFloat(simd_dot(seen, up) * scale))
    }

    /// Whether a side of the figure looks at the eye.
    func faces(_ side: SIMD3<Float>, turned angle: Float) -> Bool {
        simd_dot(simd_quatf(angle: angle, axis: [0, 1, 0]).act(side), toward) > 0
    }
}
