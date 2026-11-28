#if DEBUG
import RealityKit
import SwiftUI

/// Every bundled exercise motion in one scene, in alphabetical order from the top left, frozen at
/// `phase` — a check that each pose reads right, one screenshot for all.
struct ExerciseMotionsGallery: View {
    var phase: Double?

    static let names = ExerciseMotionLibrary.file.motions.keys.sorted()
    private static let columns = 6
    private static let spacing: Float = 2.6

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            RealityView { content in
                content.camera = .virtual
                let motions = ExerciseMotionLibrary.file.motions
                for (index, name) in Self.names.enumerated() {
                    guard let motion = motions[name] else { continue }
                    let rig = MannequinRig(motion, dark: false)
                    rig.pose(motion, at: phase ?? motion.still ?? 0.5)
                    let row = Float(index / Self.columns), column = Float(index % Self.columns)
                    rig.root.position = [column * Self.spacing, 0, row * Self.spacing]
                    content.add(rig.root)
                }
                let rows = Float((Self.names.count + Self.columns - 1) / Self.columns)
                let center = SIMD3<Float>(Float(Self.columns - 1) * Self.spacing / 2, 0.6, (rows - 1) * Self.spacing / 2)
                let light = DirectionalLight()
                light.light.intensity = 2600
                light.look(at: center, from: center + [2, 6, 4], relativeTo: nil)
                content.add(light)
                let camera = PerspectiveCamera()
                camera.camera.fieldOfViewInDegrees = 40
                camera.look(at: center, from: center + [2, 11, 13], relativeTo: nil)
                content.add(camera)
            }
            .realityViewCameraControls(.orbit)
            Text(Self.names.joined(separator: " · "))
                .font(SharpitTypography.meta)
                .foregroundStyle(SharpitColor.slate)
        }
        .padding(SharpitSpacing.xs)
    }
}
#endif
