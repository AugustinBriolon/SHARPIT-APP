import RealityKit
import SwiftUI

/// The shipped mannequin; what works, tires or hurts takes the colour of an effort.
@MainActor
enum SteelMill {
    /// What of the figure is coloured.
    enum Heat: Equatable {
        /// The parts a movement works.
        case movement(SteelMuscles.Work)
        /// Each part at its own level, 0.4 to 1.
        case levels([SteelMuscles.Part: Double])
        /// Places on the body, each at its own level.
        case marks([SteelBodyMark])
    }

    static func palette(_ heat: Heat, dark: Bool) -> MannequinPalette {
        var palette = MannequinPalette.matte(dark: dark)
        switch heat {
        case .movement(let work):
            for part in work.target.map(SteelMuscles.parts) ?? [] { palette.parts[part.rawValue] = hot(0.8) }
        case .levels(let levels):
            for (part, level) in levels { palette.parts[part.rawValue] = hot(level) }
        case .marks: break
        }
        return palette
    }

    static func hot(_ level: Double) -> SimpleMaterial {
        SimpleMaterial(color: UIColor(SteelColor.heat(max(0.68, level))), roughness: 1, isMetallic: false)
    }

    /// The same soft light from everywhere, as a `RealityView` has without being asked: a renderer of our
    /// own has none, and what the lamps miss fell to black.
    static let daylight: EnvironmentResource? = {
        guard let space = CGColorSpace(name: CGColorSpace.sRGB), let context = CGContext(
            data: nil, width: 64, height: 32, bitsPerComponent: 8, bytesPerRow: 0, space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        context.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: 64, height: 32))
        return context.makeImage().flatMap { try? EnvironmentResource(equirectangular: $0) }
    }()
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
        key.light.intensity = 1_400
        key.look(at: .zero, from: [1.2, 2.6, 2], relativeTo: nil)
        lights = [key]
        if let daylight = SteelMill.daylight {
            let light = Entity()
            light.components.set(ImageBasedLightComponent(source: .single(daylight), intensityExponent: dark ? -0.6 : 0))
            table.addChild(light)
            Self.light(table, by: light)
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
