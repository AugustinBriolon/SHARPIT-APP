import RealityKit
import SwiftUI

/// The body doing an exercise, the muscle it works in the colour of an effort.
@MainActor
enum SteelMill {
    static func palette(_ work: SteelMuscles.Work, dark: Bool) -> MannequinPalette {
        var palette = MannequinPalette.matte(dark: dark)
        for muscle in work.others { palette.muscles[muscle] = UIColor(SteelColor.heat(0.6)) }
        if let target = work.target { palette.muscles[target] = UIColor(SteelColor.heat(0.88)) }
        return palette
    }

    /// The same soft light from everywhere, as a `RealityView` has without being asked: a renderer of our
    /// own has none, and what the lamps miss fell to black.
    static var daylight: EnvironmentResource? {
        if made == nil { made = sky.flatMap { try? EnvironmentResource(equirectangular: $0) } }
        return made
    }

    private static var made: EnvironmentResource?

    /// Wakes RealityKit on the page whose exercises may be opened, once it has come in: the first figure of a
    /// launch holds the screen for a quarter of a second (`docs/adr/0102`), and only strength pays for it.
    static func warm() async {
        try? await Task.sleep(for: .milliseconds(600))
        guard !Task.isCancelled, made == nil, let sky, let light = try? await EnvironmentResource(equirectangular: sky) else { return }
        made = light
        _ = try? RealityRenderer()
        try? await Task.sleep(for: .milliseconds(100))
        let file = await Task.detached(priority: .utility) { ExerciseMotionLibrary.file }.value
        guard let motion = file.motions.first else { return }
        _ = SteelFigureScene(motion.value, work: SteelMuscles.work(ofMotion: motion.key), dark: false, hold: 0, wide: 1, from: [0.8, 0.45, 1.6])
    }

    private static var sky: CGImage? {
        guard let space = CGColorSpace(name: CGColorSpace.sRGB), let context = CGContext(
            data: nil, width: 64, height: 32, bitsPerComponent: 8, bytesPerRow: 0, space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        context.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: 64, height: 32))
        return context.makeImage()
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
    init(_ motion: ExerciseMotion, work: SteelMuscles.Work, dark: Bool, hold: Double?, wide: Double, from view: SIMD3<Float>) {
        rig = MannequinRig(motion, dark: dark, palette: SteelMill.palette(work, dark: dark))
        rig.pose(at: hold ?? 0)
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

    let aim: SIMD3<Float>
    let eye: SIMD3<Float>

    init(_ motion: ExerciseMotion, still: Double?, wide: Float, from: SIMD3<Float>) {
        let view = simd_normalize(from), (middle, whole) = Mannequin.bounds(motion)
        let right = simd_normalize(simd_cross(SIMD3<Float>(0, 1, 0), view)), up = simd_cross(view, right)
        var low = SIMD2<Float>(repeating: 9), high = SIMD2<Float>(repeating: -9)
        func hold(_ point: SIMD3<Float>, reach: Float) {
            let seen = SIMD2(simd_dot(point - middle, right), simd_dot(point - middle, up))
            low = simd_min(low, seen - reach)
            high = simd_max(high, seen + reach)
        }
        for point in Mannequin.reach(motion) { hold(point, reach: 0.02) }
        // The shadow under it: cut by the frame, it would show its edge.
        for step in 0..<16 {
            let angle = Float(step) * .pi / 8
            hold([middle.x + cos(angle) * whole * 0.72, 0, middle.z + sin(angle) * whole * 0.54], reach: 0.02)
        }
        let half = (high - low) / 2, centre = (high + low) / 2
        let distance = max(half.y, half.x / wide) / tan(Self.angle / 2 * .pi / 180) * 1.03 + 0.35
        aim = right * centre.x + up * centre.y
        eye = aim + view * distance
    }
}
