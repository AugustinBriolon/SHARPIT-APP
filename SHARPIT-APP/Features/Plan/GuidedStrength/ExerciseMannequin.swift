import RealityKit
import SwiftUI

// An exercise shown by the body of the muscles page (docs/adr/0092, 0090), with equipment the app builds
// from cylinders, spheres and boxes, and turned with a finger.

/// One exercise's movement: where its loop of poses is (`exercise-clips.bin`) and what is drawn with it.
/// The poses are worked out by `scripts/animation`, which holds each of them to the body's own limits.
nonisolated struct ExerciseMotion: Codable, Equatable, Sendable {
    /// One repetition, in seconds.
    var duration: Double
    var props: [ExerciseProp]
    /// Where Reduce Motion holds the body still: the exercise's hardest point.
    var still: Double?
    /// The loop's first frame and how many it has; the woman's follows the man's.
    var at: Int?
    var frames: Int?
    /// How the left and the right hand are held, and the radius of what they hold.
    var hands: [MannequinHand]?
    var grip: [Float]?
    /// The furthest points the body and its equipment reach over the whole repetition: what a picture frames.
    var hull: [[Float]]?
}

/// Equipment drawn with the mannequin: fixed (`at`, `size` in metres) or carried (follows the hands,
/// the chest or the pelvis, `at` then being an offset).
nonisolated struct ExerciseProp: Codable, Equatable, Sendable {
    var kind: Kind
    var at: [Float]?
    var size: [Float]?
    /// « neutral »: dumbbells held handles forward, beside the legs, instead of across the body.
    /// « bar » on a cable: one handle across both hands instead of one per hand.
    var grip: String?
    /// « L » or « R »: held in that hand only (a one-arm row), the other hand free.
    var hand: String?
    /// A bench, mat or block tilted around the athlete's side-to-side axis, in degrees: positive
    /// raises its front (+x) end.
    var angle: Float?

    enum Kind: String, Codable, Sendable {
        case bench, mat
        /// A pad or seat of a machine: a box with no legs.
        case block
        case barbell, dumbbells, kettlebell, rings, pullUpBar, dipBars
        case barbellOnBack, barbellOnHips
        /// A pulley at `at` on its column, its cable running to the hands. A pulley off the middle
        /// (`at` with a side offset) stands twice, mirrored: one cable per hand, a crossover.
        case cable
        /// A gym ball (fixed, `at` its centre, `size[0]` its diameter) or a medicine ball held in the
        /// hands (carried, lime: it is the load).
        case ball, medicineBall
        /// An ab wheel rolled under the hands.
        case wheel
        /// A vertical pole or rope from the floor up to `size[1]` (a flag, a climb).
        case pole
        /// An elastic band stretched from under the feet (or from `at`, where it is tied) to the hands;
        /// « grip: hands »: held in both hands, one strand from one to the other (a pull-apart);
        /// « grip: knees »: a loop round both thighs just above the knees (a banded squat or bridge).
        /// A `barbell` with « grip: landmine » has one end in a pivot on the floor at `at`, the other
        /// end, loaded, in the hands.
        case band
        /// A machine's pad or platform that moves with the feet (a leg press's plate, a leg curl's
        /// roller): `at` is its offset from the ankles' middle; « grip: shin »: along the shins, turning with them.
        case footplate
        /// A rope turning from both hands, under the feet and over the head, once a repetition.
        case skippingRope
        /// A press machine's two arms: from a pivot at `at`, mirrored, to a handle in each hand.
        case levers
        /// A sledgehammer, both hands along its shaft.
        case hammer
    }

    /// The tilt as a rotation around the scene's z axis.
    var tilt: simd_quatf { simd_quatf(angle: (angle ?? 0) * .pi / 180, axis: [0, 0, 1]) }
}

nonisolated enum Mannequin {
    static func vector(_ array: [Float]) -> SIMD3<Float> {
        array.count == 3 ? SIMD3(array[0], array[1], array[2]) : .zero
    }

    /// The box the whole repetition stays in, its equipment included: what the camera frames.
    static func bounds(_ motion: ExerciseMotion) -> (center: SIMD3<Float>, radius: Float) {
        let points = reach(motion)
        let low = points.reduce(SIMD3(repeating: .greatestFiniteMagnitude), simd_min), high = points.reduce(-SIMD3(repeating: .greatestFiniteMagnitude), simd_max)
        return ((low + high) / 2, max(simd_length(high - low) / 2, 0.5))
    }

    /// Where a still camera looks, and from where, for the whole repetition to fill a square and nothing to be cut.
    static func framing(_ motion: ExerciseMotion, from direction: SIMD3<Float>, fieldOfView degrees: Float, turned angle: Float = 0) -> (target: SIMD3<Float>, from: SIMD3<Float>) {
        let back = simd_normalize(direction), right = simd_normalize(simd_cross([0, 1, 0], back)), up = simd_cross(back, right)
        let middle = bounds(motion).center, turn = simd_quatf(angle: angle, axis: [0, 1, 0])
        let points = angle == 0 ? reach(motion) : reach(motion).map { middle + turn.act($0 - middle) }, slope = tan(degrees * .pi / 360)
        func half(_ axis: SIMD3<Float>) -> Float {
            let along = points.map { simd_dot($0, axis) }
            return ((along.min() ?? 0) + (along.max() ?? 0)) / 2
        }
        var target = right * half(right)
        target += up * half(up)
        target += back * half(back)
        var away: Float = 1.6
        for point in points {
            let offset = point - target, aside = max(abs(simd_dot(offset, right)), abs(simd_dot(offset, up)))
            away = max(away, (aside / slope + simd_dot(offset, back)) * 1.05)
        }
        return (target, target + back * away)
    }

    static func reach(_ motion: ExerciseMotion) -> [SIMD3<Float>] {
        let points = (motion.hull ?? []).map(vector)
        return points.isEmpty ? [[-0.5, 0, -0.5], [0.5, 1.9, 0.5]] : points
    }

    /// Where a kettlebell hangs from the hand that holds it: below it, and on the back of a raised forearm.
    /// In both hands it only tips over above the head.
    static func bell(_ pose: MannequinPose, isRight: Bool, isShared: Bool) -> SIMD3<Float> {
        let grip = pose.grips[isRight ? 1 : 0], hand = pose.joint(isRight ? .handR : .handL)
        let forearm = simd_normalize(hand - pose.joint(isRight ? .foreArmR : .foreArmL)), above = isShared ? simd_smoothstep(0, 0.12, hand.y - pose.joint(.head).y) : 1
        let share = simd_smoothstep(0, 1, (forearm.y - 0.1) / 0.6) * above
        let hangs = simd_normalize(SIMD3<Float>(0, -1, 0) * (1 - share) + (grip.back * 0.95 - forearm * 0.35) * share)
        return grip.at + hangs * (0.12 + 0.035 * share)
    }
}

/// The exercise motions bundled with the app, found by the exercise's catalog id or name.
///
/// Two files, read apart (the performance pass, 2026-11-28): `exercise-catalog.json` says which
/// motion draws an exercise — all a list needs for its picture, a few kilobytes read at once — and
/// `exercise-motions.json` holds the poses, decoded when a demonstration is first shown or, before
/// that, off the main thread (`warmUp`). Decoded on the first picture, the poses made the first
/// list stutter.
enum ExerciseMotionLibrary {
    nonisolated struct File: Decodable, Sendable {
        let motions: [String: ExerciseMotion]
    }

    nonisolated struct Index: Decodable, Sendable {
        /// Catalog id → motion name; one motion serves every variant drawn the same way.
        let catalog: [String: String]
        /// Folded name → motion name, for exercises the catalog's own aliases do not spell
        /// (« développé militaire »).
        var aliases: [String: String]? = nil
        /// Motion name → the catalog exercise it stands for (drawn with the same equipment), so a name
        /// found by a motion's alias opens the sheet of what its picture shows.
        var exercises: [String: String]? = nil
    }

    nonisolated private static func decoded<T: Decodable>(_ type: T.Type, resource: String) -> T? {
        let url = Bundle.main.url(forResource: resource, withExtension: "json")
            ?? Bundle.allBundles.lazy.compactMap { $0.url(forResource: resource, withExtension: "json") }.first
        guard let url, let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }

    nonisolated static let file: File = decoded(File.self, resource: "exercise-motions") ?? File(motions: [:])
    nonisolated static let index: Index = decoded(Index.self, resource: "exercise-catalog") ?? Index(catalog: [:], aliases: nil)

    /// Reads the poses and the texts before anything asks for them, off the main thread: called
    /// once the first screen is up, so the first exercise list or sheet finds them ready.
    nonisolated static func warmUp() {
        Task.detached(priority: .utility) {
            _ = index
            _ = file
            _ = ExerciseHowToLibrary.file
            // The body and its shader: over half a second, once.
            _ = MannequinBody.current
            _ = ExerciseClips.shared
        }
    }

    static func motion(catalogId: String? = nil, name: String? = nil) -> ExerciseMotion? {
        key(catalogId: catalogId, name: name).flatMap { file.motions[$0] }
    }

    /// The bundled picture of a motion, still: `exercise-thumb-bench-press.heic`, and its dark twin
    /// `exercise-thumb-bench-press-dark.heic`, rendered on the dark tile (the athlete's call, 2026-12-05);
    /// « exercise-thumb-woman-… » with the woman's body, as Santé shows it.
    nonisolated static func thumbName(_ key: String, dark: Bool = false, shape: SteelHumanShape = .current) -> String {
        "exercise-thumb-" + (shape == .woman ? "woman-" : "") + key + (dark ? "-dark" : "")
    }

    /// The motion a name spells. A bracket is believed only if it is done with the gear the name says:
    /// « Tirage horizontal aux anneaux (Rowing) aux anneaux » opened the barbell row (docs/adr/0114).
    static func aliased(_ name: String) -> String? {
        let stated = ExerciseGear.stated(in: ExerciseMediaCatalog.normalize(name))
        return ExerciseMediaCatalog.nameCandidates(name).enumerated().lazy.compactMap { position, candidate in
            index.aliases?[ExerciseMediaCatalog.normalize(candidate)].flatMap { motion in
                guard position > 0, let stated, let id = index.exercises?[motion] else { return motion }
                return stated.fits(id) ? motion : nil
            }
        }.first
    }

    /// The motion's name for an exercise: its own alias first, then its catalog id.
    static func key(catalogId: String? = nil, name: String? = nil) -> String? {
        if let key = name.flatMap(aliased) { return key }
        guard let id = ExerciseMediaCatalog.resolveCatalogId(catalogId: catalogId, name: name) else { return nil }
        return index.catalog[id]
    }
}

/// What the mannequin and its equipment are made of.
@MainActor
struct MannequinPalette {
    var body: UIColor
    /// The muscles in a colour of their own.
    var muscles: [Muscle: UIColor] = [:]
    var frame: any RealityKit.Material
    var pad: any RealityKit.Material
    var mat: any RealityKit.Material
    var load: any RealityKit.Material

    /// The bare body of the muscles page, dark frames, and one accent, the brand's lime, on what is lifted.
    static func matte(dark: Bool) -> MannequinPalette {
        func tone(_ white: CGFloat) -> SimpleMaterial {
            SimpleMaterial(color: UIColor(white: white, alpha: 1), roughness: 1, isMetallic: false)
        }
        return MannequinPalette(
            // Its own lamps are stronger than those of the muscles page: a little darker, it comes out the same.
            body: UIColor(red: dark ? 0.36 : 0.76, green: dark ? 0.37 : 0.765, blue: dark ? 0.42 : 0.79, alpha: 1),
            frame: tone(dark ? 0.32 : 0.3), pad: tone(dark ? 0.24 : 0.42), mat: tone(dark ? 0.2 : 0.84),
            load: SimpleMaterial(color: UIColor(SharpitColor.pillarRecovery), roughness: 0.9, isMetallic: false)
        )
    }
}

/// The entities of one mannequin: built once, posed every frame.
@MainActor
final class MannequinRig {
    let root = Entity()
    /// Nil without a GPU: the equipment then moves alone.
    private let skin: MannequinSkin?
    private var carried: [(ExerciseProp, Entity)] = []
    /// What stands higher than the body's middle: seen through when it comes in front of it.
    private var standing: [Entity] = []
    private let middle: SIMD3<Float>
    /// How near it is seen just now.
    var zoom = SteelHumanZoom()
    private let shadow: ModelEntity

    init(_ motion: ExerciseMotion, dark: Bool, palette: MannequinPalette? = nil) {
        let palette = palette ?? .matte(dark: dark)
        let (frame, pad, mat, load) = (palette.frame, palette.pad, palette.mat, palette.load)
        middle = Mannequin.bounds(motion).center

        skin = MannequinSkin(motion, tint: palette.body, muscles: palette.muscles)
        if let skin { root.addChild(skin.entity) }
        // A soft dark disc under the figure: it sits on the ground without a floor being drawn.
        // Light in the dark, where a deeper disc read as a hole.
        var shade = UnlitMaterial(color: .black)
        shade.blending = .transparent(opacity: .init(floatLiteral: dark ? 0.18 : 0.1))
        shadow = ModelEntity(mesh: .generateCylinder(height: 0.002, radius: 1), materials: [shade])
        root.addChild(shadow)

        let lateral = SIMD3<Float>(0, 0, 1)
        for prop in motion.props {
            switch prop.kind {
            case .bench, .mat, .block:
                let size = Mannequin.vector(prop.size ?? [1.2, 0.06, 0.3])
                let at = Mannequin.vector(prop.at ?? [0, 0.42, 0])
                let top = ModelEntity(mesh: .generateBox(size: size, cornerRadius: min(0.03, size.y / 2)), materials: [prop.kind == .mat ? mat : pad])
                top.position = at
                top.orientation = prop.tilt
                root.addChild(top)
                if size.y > 1.2 { standing.append(top) }
                guard prop.kind == .bench else { continue }
                // A leg under each end, down from the underside wherever the tilt puts it.
                for dx in [-size.x / 2 + 0.08, size.x / 2 - 0.08] {
                    let foot = at + prop.tilt.act(SIMD3(dx, -size.y / 2, 0))
                    guard foot.y > 0.05 else { continue }
                    let leg = ModelEntity(mesh: .generateBox(size: [0.05, foot.y, 0.05], cornerRadius: 0.015), materials: [frame])
                    leg.position = [foot.x, foot.y / 2, at.z]
                    let footBar = ModelEntity(mesh: .generateBox(size: [0.05, 0.04, min(size.z, 0.5) + 0.12], cornerRadius: 0.015), materials: [frame])
                    footBar.position = [foot.x, 0.02, at.z]
                    root.addChild(leg)
                    root.addChild(footBar)
                }
            case .cable:
                let at = Mannequin.vector(prop.at ?? [0.6, 1.9, 0])
                // One handle for both hands runs to one pulley, off to a side or not.
                let pulleys = at.z == 0 || prop.grip == "bar" ? [at] : [at, SIMD3(at.x, at.y, -at.z)]
                for pulley in pulleys {
                    // The column stands just behind its pulley, from the floor to above it.
                    let height = max(pulley.y, 0.3) + 0.15
                    let column = ModelEntity(mesh: .generateBox(size: [0.08, height, 0.08], cornerRadius: 0.02), materials: [frame])
                    // A machine reaches over its seat: `size` is how far its column stands from the pulley.
                    let away = prop.size?.first ?? 0.08
                    column.position = [pulley.x + (pulley.x >= 0 ? away : -away), height / 2, pulley.z]
                    if away > 0.1 {
                        let beam = ModelEntity(mesh: .generateBox(size: [away + 0.08, 0.06, 0.06], cornerRadius: 0.02), materials: [frame])
                        beam.position = [(pulley.x + column.position.x) / 2, pulley.y + 0.06, pulley.z]
                        root.addChild(beam)
                    }
                    let wheel = ModelEntity(mesh: .generateSphere(radius: 0.045), materials: [frame])
                    wheel.position = pulley
                    root.addChild(column)
                    if height > 1.2 { standing.append(column) }
                    root.addChild(wheel)
                }
                // The cables, placed every frame: one to the middle of the hands, one per hand, or
                // one to the hand that holds it (a one-arm exercise).
                let lines = Self.cableLines(prop)
                for _ in 0..<lines {
                    carried.append((prop, ModelEntity(mesh: .generateCylinder(height: 1, radius: 0.008), materials: [frame])))
                }
                // A bar as wide as the hands hold it, or a handle in each.
                addHandles(prop, prop.grip == "bar" ? 1 : lines, height: prop.grip == "bar" ? 1 : 0.13, radius: 0.02, frame)
            case .barbell where prop.grip == "landmine":
                carried.append((prop, Self.landmine(frame: frame, load: load)))
                let base = ModelEntity(mesh: .generateBox(size: [0.14, 0.06, 0.14], cornerRadius: 0.015), materials: [frame])
                base.position = Mannequin.vector(prop.at ?? [1.5, 0.03, 0])
                root.addChild(base)
            case .barbell, .barbellOnBack, .barbellOnHips:
                carried.append((prop, Self.barbell(along: lateral, frame: frame, load: load)))
            case .dumbbells:
                // Built along y, turned every frame across the forearm that holds it.
                for _ in 0..<(prop.hand == nil ? 2 : 1) {
                    carried.append((prop, Self.dumbbell(along: [0, 1, 0], frame: frame, load: load)))
                }
            case .band:
                // Lime: the band is the load. One strand to each hand, placed every frame.
                // A rope (« grip: rope », battling ropes) is held, not lifted: the frame's grey, thicker.
                let rope = prop.grip == "rope"
                for _ in 0..<Self.bandStrands(prop) {
                    // A loop round the knees is wide and flat: thicker, so it reads at a thumbnail's size.
                    let radius: Float = rope ? 0.02 : prop.grip == "knees" ? 0.03 : 0.012
                    carried.append((prop, ModelEntity(mesh: .generateCylinder(height: 1, radius: radius), materials: [rope ? frame : load])))
                }
                if !["knees", "ankle", "hands"].contains(prop.grip ?? "") { addHandles(prop, Self.bandStrands(prop), height: 0.11, radius: 0.015, frame) }
            case .footplate:
                let size = Mannequin.vector(prop.size ?? [0.5, 0.04, 0.6])
                let plate = ModelEntity(mesh: .generateBox(size: size, cornerRadius: prop.grip == "shin" ? size.y / 2 - 0.002 : min(0.02, size.y / 2)), materials: [pad])
                plate.orientation = prop.tilt
                carried.append((prop, plate))
            case .kettlebell:
                let holder = Entity()
                // Along z its handle, wide enough for the hands on it, down its bell.
                let half: Float = prop.hand == nil ? 0.1 : 0.055
                let bell = ModelEntity(mesh: .generateSphere(radius: 0.1), materials: [load])
                bell.name = "bell"
                let bar = ModelEntity(mesh: .generateCylinder(height: half * 2, radius: 0.015), materials: [load])
                bar.orientation = simd_quatf(from: [0, 1, 0], to: [0, 0, 1])
                holder.addChild(bell)
                holder.addChild(bar)
                for side: Float in [-half, half] {
                    let horn = ModelEntity(mesh: .generateCylinder(height: 0.075, radius: 0.013), materials: [load])
                    horn.position = [0, -0.035, side]
                    holder.addChild(horn)
                }
                carried.append((prop, holder))
            case .rings:
                for _ in 0..<2 {
                    let holder = Entity()
                    // Lime is the load, what is lifted; rings are held, like a bar: the frame's grey.
                    let ring = ModelEntity(mesh: Self.ring, materials: [frame])
                    ring.name = "ring"
                    let strap = ModelEntity(mesh: .generateBox(size: [0.035, 1, 0.008]), materials: [frame])
                    strap.name = "strap"
                    holder.addChild(ring)
                    holder.addChild(strap)
                    carried.append((prop, holder))
                }
            case .ball:
                let diameter = prop.size?.first ?? 0.65
                let ball = ModelEntity(mesh: .generateSphere(radius: diameter / 2), materials: [pad])
                // « grip: feet »: the ball rolls under the feet (a pull-in), `at` its offset from them.
                if prop.grip == "feet" {
                    carried.append((prop, ball))
                } else {
                    ball.position = Mannequin.vector(prop.at ?? [0, diameter / 2, 0])
                    root.addChild(ball)
                }
            case .medicineBall:
                carried.append((prop, ModelEntity(mesh: .generateSphere(radius: 0.12), materials: [load])))
            case .wheel:
                let holder = Entity()
                let wheel = ModelEntity(mesh: .generateCylinder(height: 0.07, radius: 0.1), materials: [frame])
                wheel.orientation = simd_quatf(from: [0, 1, 0], to: lateral)
                let axle = ModelEntity(mesh: .generateCylinder(height: 0.36, radius: 0.015), materials: [frame])
                axle.orientation = wheel.orientation
                holder.addChild(wheel)
                holder.addChild(axle)
                carried.append((prop, holder))
            case .pole:
                let at = Mannequin.vector(prop.at ?? [0, 0, 0])
                let height = prop.size.map { $0.count > 1 ? $0[1] : 2.4 } ?? 2.4
                let pole = ModelEntity(mesh: .generateCylinder(height: height, radius: 0.03), materials: [frame])
                pole.position = [at.x, height / 2, at.z]
                root.addChild(pole)
            case .skippingRope:
                for _ in 0..<Self.ropeParts { carried.append((prop, ModelEntity(mesh: .generateCylinder(height: 1, radius: 0.007), materials: [frame]))) }
                addHandles(prop, 2, height: 0.14, radius: 0.015, frame)
            case .levers:
                for _ in 0..<2 {
                    let arm = ModelEntity(mesh: .generateCylinder(height: 1, radius: 0.022), materials: [frame])
                    arm.name = "arm"
                    carried.append((prop, arm))
                }
                addHandles(prop, 2, height: 0.165, radius: 0.02, frame)
                for side: Float in [-1, 1] {
                    let pivot = ModelEntity(mesh: .generateSphere(radius: 0.04), materials: [frame])
                    pivot.position = Mannequin.vector(prop.at ?? [-0.35, 1.3, 0.45]) * [1, 1, side]
                    root.addChild(pivot)
                }
            case .hammer:
                let holder = Entity()
                let shaft = ModelEntity(mesh: .generateCylinder(height: 0.72, radius: 0.02), materials: [frame])
                shaft.position = [0, 0.18, 0]
                let head = ModelEntity(mesh: .generateBox(size: [0.22, 0.11, 0.11], cornerRadius: 0.012), materials: [load])
                head.position = [0, 0.54, 0]
                holder.addChild(shaft)
                holder.addChild(head)
                carried.append((prop, holder))
            case .pullUpBar:
                let bar = ModelEntity(mesh: .generateCylinder(height: 1.3, radius: 0.025), materials: [frame])
                carried.append((prop, bar))
            case .dipBars:
                for _ in 0..<2 {
                    let bar = ModelEntity(mesh: .generateCylinder(height: 0.8, radius: 0.03), materials: [frame])
                    bar.orientation = simd_quatf(from: [0, 1, 0], to: [1, 0, 0])
                    carried.append((prop, bar))
                }
            }
        }
        for (_, entity) in carried { root.addChild(entity) }
        let radius = Mannequin.bounds(motion).radius
        shadow.position = [middle.x, 0.001, middle.z]
        shadow.scale = [radius * 0.72, 1, radius * 0.54]
        pose(at: 0)
    }

    private func addHandles(_ prop: ExerciseProp, _ count: Int, height: Float, radius: Float, _ frame: any RealityKit.Material) {
        for _ in 0..<count {
            let handle = ModelEntity(mesh: .generateCylinder(height: height, radius: radius), materials: [frame])
            handle.name = "handle"
            carried.append((prop, handle))
        }
    }

    /// A post or a wall between the eye and the body lets it be seen, the scene turned by `angle` under the eye.
    func clearView(from side: SIMD3<Float>, turned angle: Float) {
        let eye = SIMD2(side.x * cos(angle) - side.z * sin(angle), side.x * sin(angle) + side.z * cos(angle))
        for entity in standing {
            let away = SIMD2(entity.position.x - middle.x, entity.position.z - middle.z), length = simd_length(away)
            guard length > 0.05 else { continue }
            let ahead = simd_dot(away / length, simd_normalize(eye)), shown = 1 - 0.86 * simd_smoothstep(0.55, 0.85, ahead)
            if abs((entity.components[OpacityComponent.self]?.opacity ?? 1) - shown) > 0.01 { entity.components.set(OpacityComponent(opacity: shown)) }
        }
    }

    private static let ropeParts = 22

    /// One strand between the hands, to the ankle, round the knees or to the one hand holding it,
    /// else one to each hand.
    nonisolated static func bandStrands(_ prop: ExerciseProp) -> Int {
        prop.hand == nil && !["hands", "ankle", "knees"].contains(prop.grip ?? "") ? 2 : 1
    }

    /// One cable to a bar or to the one hand holding it, else one to each hand.
    nonisolated static func cableLines(_ prop: ExerciseProp) -> Int {
        prop.grip == "bar" || prop.hand != nil ? 1 : 2
    }

    private static func barbell(along lateral: SIMD3<Float>, frame: any RealityKit.Material, load: any RealityKit.Material) -> Entity {
        let holder = Entity()
        let across = simd_quatf(from: [0, 1, 0], to: lateral)
        let shaft = ModelEntity(mesh: .generateCylinder(height: 1.7, radius: 0.02), materials: [frame])
        shaft.orientation = across
        holder.addChild(shaft)
        for side: Float in [-0.66, 0.66] {
            let plate = ModelEntity(mesh: .generateCylinder(height: 0.1, radius: 0.2), materials: [load])
            plate.orientation = across
            plate.position = lateral * side
            holder.addChild(plate)
        }
        return holder
    }

    /// A bar built along y from its pivot (the holder's origin), a plate on the end the hands hold;
    /// placed and stretched every frame.
    private static func landmine(frame: any RealityKit.Material, load: any RealityKit.Material) -> Entity {
        let holder = Entity()
        let shaft = ModelEntity(mesh: .generateCylinder(height: 1, radius: 0.02), materials: [frame])
        shaft.name = "shaft"
        let plate = ModelEntity(mesh: .generateCylinder(height: 0.1, radius: 0.2), materials: [load])
        plate.name = "plate"
        holder.addChild(shaft)
        holder.addChild(plate)
        return holder
    }

    private static func dumbbell(along lateral: SIMD3<Float>, frame: any RealityKit.Material, load: any RealityKit.Material) -> Entity {
        let holder = Entity()
        let across = simd_quatf(from: [0, 1, 0], to: lateral)
        let handle = ModelEntity(mesh: .generateCylinder(height: 0.26, radius: 0.02), materials: [frame])
        handle.orientation = across
        holder.addChild(handle)
        for side: Float in [-0.12, 0.12] {
            let weight = ModelEntity(mesh: .generateCylinder(height: 0.09, radius: 0.085), materials: [load])
            weight.orientation = across
            weight.position = lateral * side
            holder.addChild(weight)
        }
        return holder
    }

    /// The pose at a point of the repetition: the body folded, what it holds put in its hands.
    func pose(at phase: Double) {
        guard let pose = skin?.pose(at: phase) else { return }
        let left = pose.grips[0], right = pose.grips[1], middle = (left.at + right.at) / 2
        let apart = right.at - left.at, across = simd_length(apart) > 0.05 ? simd_normalize(apart) : SIMD3<Float>(0, 0, 1)
        var perKind: [String: Int] = [:]
        for (prop, entity) in carried {
            let one = prop.kind.rawValue + entity.name, index = perKind[one, default: 0]
            perKind[one] = index + 1
            // The motions name their sides as they were first drawn: their « L » is the body's right hand.
            let isRight = prop.hand == nil ? index > 0 : prop.hand == "L"
            hold(prop, entity, index: index, in: pose, hand: isRight ? right : left, isRight: isRight, middle: middle, across: across, phase: phase)
        }
    }

    private func hold(
        _ prop: ExerciseProp, _ entity: Entity, index: Int, in pose: MannequinPose, hand: MannequinPose.Grip, isRight: Bool, middle: SIMD3<Float>, across: SIMD3<Float>, phase: Double
    ) {
        let offset = Mannequin.vector(prop.at ?? [0, 0, 0]), up = SIMD3<Float>(0, 1, 0), sideways = SIMD3<Float>(0, 0, 1)
        // A machine's handle goes on past the hand, to the arm that carries it.
        let out = hand.axis * (hand.axis.z * (isRight ? 1 : -1) > 0 ? 1 : -1)
        if entity.name == "handle" {
            let isShared = prop.kind == .cable && prop.grip == "bar"
            entity.position = isShared ? middle : prop.kind == .levers ? hand.at + out * 0.0175 : hand.at
            entity.orientation = simd_quatf(from: up, to: isShared ? across : hand.axis)
            if isShared { entity.scale = [1, simd_length(pose.grips[1].at - pose.grips[0].at) + 0.18, 1] }
            return
        }
        switch prop.kind {
        case .levers: Self.stretch(entity, from: offset * [1, 1, isRight ? 1 : -1], to: hand.at + out * 0.1)
        case .hammer:
            // The left hand is the nearer to its head.
            entity.position = middle
            entity.orientation = Self.basis(along: -across, across: sideways)
        case .barbell where prop.grip == "landmine":
            // From the pivot to just past the hands, the plate a hand's width below them.
            let pivot = Mannequin.vector(prop.at ?? [1.5, 0.03, 0]), span = (prop.hand == nil ? middle : hand.at) - pivot
            let reach = max(simd_length(span), 0.01)
            entity.position = pivot
            entity.orientation = simd_quatf(from: up, to: span / reach)
            if let shaft = entity.findEntity(named: "shaft") {
                shaft.scale = [1, reach + 0.1, 1]
                shaft.position = [0, (reach + 0.1) / 2, 0]
            }
            entity.findEntity(named: "plate")?.position = [0, reach - 0.15, 0]
        case .barbell, .wheel:
            entity.position = middle
            entity.orientation = simd_quatf(from: sideways, to: across)
        case .pullUpBar:
            entity.position = middle
            entity.orientation = simd_quatf(from: up, to: across)
        case .medicineBall: entity.position = middle
        case .kettlebell:
            let bell = prop.hand == nil ? (Mannequin.bell(pose, isRight: false, isShared: true) + Mannequin.bell(pose, isRight: true, isShared: true)) / 2 : Mannequin.bell(pose, isRight: isRight, isShared: false)
            let handle = prop.hand == nil ? middle : hand.at, along = prop.hand == nil ? across : hand.axis, down = simd_normalize(bell - handle)
            entity.position = handle
            entity.orientation = Self.basis(along: -down, across: along)
            entity.findEntity(named: "bell")?.position = [0, -simd_length(bell - handle), 0]
        case .barbellOnBack:
            // It turns with the shoulders it rests on, behind the neck or on the front of them.
            let isInFront = offset.x > 0, neck = pose.rest(.neck), shoulder = pose.rest(.upperArmR)
            let rest = SIMD3<Float>(neck.x + (isInFront ? 0.13 : -0.125), shoulder.y + (isInFront ? 0.03 : 0.045), 0)
            entity.position = pose.ride(.chest, rest - pose.rest(.chest))
            entity.orientation = pose.turn(.chest)
        case .barbellOnHips:
            entity.position = pose.ride(.hips, [0.17, 0.03, 0])
            entity.orientation = pose.turn(.hips)
        case .dipBars: entity.position = hand.at
        case .skippingRope:
            // Over the head as the feet land, down in front, under them at the top of the hop.
            let turn = Float(phase - phase.rounded(.down)) * 2 * .pi, low = middle.y - 0.03
            let isDown = simd_smoothstep(-1, 1, -cos(turn))
            // The hands are ahead of the body: the rope comes back under the feet.
            let out = SIMD3<Float>(sin(turn), cos(turn), 0) * (0.85 + (low - 0.85) * isDown) - SIMD3(middle.x * isDown, 0, 0)
            func point(_ share: Float) -> SIMD3<Float> {
                let bow = pow(sin(share * .pi), 0.55)
                return pose.grips[0].at * (1 - share) + pose.grips[1].at * share + out * bow
            }
            let part = Float(index) / Float(Self.ropeParts), next = Float(index + 1) / Float(Self.ropeParts)
            Self.stretch(entity, from: point(part), to: point(next))
        case .dumbbells:
            entity.position = hand.at
            entity.orientation = simd_quatf(from: up, to: hand.axis)
        case .band:
            let foot = pose.joint(isRight ? .footR : .footL)
            func aboveKnee(_ thigh: MannequinSkeleton.Bone, _ knee: MannequinSkeleton.Bone) -> SIMD3<Float> { simd_mix(pose.joint(thigh), pose.joint(knee), SIMD3(repeating: 0.85)) }
            let ends: (SIMD3<Float>, SIMD3<Float>) = switch prop.grip {
            // From one thigh to the other, just above the knees; from hand to hand; tied, and round the ankle.
            case "knees": (aboveKnee(.thighL, .shinL), aboveKnee(.thighR, .shinR))
            case "hands": (pose.grips[0].at, pose.grips[1].at)
            case "ankle": (offset, pose.joint(.footR))
            // Tied at `at`, or stood on.
            default: (prop.at == nil ? SIMD3(foot.x + 0.06, 0.02, foot.z) : offset, hand.at)
            }
            Self.stretch(entity, from: ends.0, to: ends.1)
        case .rings:
            entity.position = hand.at
            entity.findEntity(named: "ring")?.orientation = Self.basis(along: up, across: hand.axis)
            if let strap = entity.findEntity(named: "strap") {
                let length = max((prop.at?[1] ?? 2.4) - hand.at.y - 0.17, 0.05)
                strap.position = [0, 0.17 + length / 2, 0]
                strap.scale = [1, length, 1]
            }
        case .cable:
            let lines = Self.cableLines(prop), isShared = prop.grip == "bar"
            // A crossover's second pulley is the first mirrored, on the other hand's side.
            let from = !isShared && offset.z != 0 && lines == 2 ? SIMD3(offset.x, offset.y, abs(offset.z) * (isRight ? 1 : -1)) : offset
            Self.stretch(entity, from: from, to: isShared ? middle : hand.at)
        case .footplate where prop.grip == "shin":
            // A machine's roller lies on the shins and turns with them.
            entity.orientation = pose.turn(.shinL)
            entity.position = (pose.joint(.footL) + pose.joint(.footR)) / 2 + entity.orientation.act(offset)
        case .footplate, .ball: entity.position = (pose.joint(.footL) + pose.joint(.footR)) / 2 + offset
        case .bench, .mat, .block, .pole: break
        }
    }

    /// A gymnast's ring standing on the hand: in the plane of the handle and of the strap, the hand at its foot.
    private static let ring: MeshResource = {
        let around = 40, about = 10, wide: Float = 0.1, thick: Float = 0.015
        var places: [SIMD3<Float>] = [], normals: [SIMD3<Float>] = [], faces: [UInt32] = []
        for i in 0..<around {
            let turn = Float(i) / Float(around) * 2 * .pi, out = SIMD3<Float>(0, cos(turn), sin(turn))
            for j in 0..<about {
                let roll = Float(j) / Float(about) * 2 * .pi, normal = out * cos(roll) + SIMD3(1, 0, 0) * sin(roll)
                places.append([0, wide, 0] + out * wide + normal * thick)
                normals.append(normal)
                let (a, b) = (UInt32(i * about + j), UInt32((i + 1) % around * about + j)), (c, d) = (UInt32(i * about + (j + 1) % about), UInt32((i + 1) % around * about + (j + 1) % about))
                faces += [a, c, b, b, c, d]
            }
        }
        var mesh = MeshDescriptor(name: "ring")
        (mesh.positions, mesh.normals, mesh.primitives) = (.init(places), .init(normals), .triangles(faces))
        return (try? .generate(from: [mesh])) ?? .generateCylinder(height: thick, radius: wide)
    }()

    private static func stretch(_ entity: Entity, from: SIMD3<Float>, to: SIMD3<Float>) {
        let span = to - from, length = max(simd_length(span), 0.01)
        entity.position = from + span / 2
        entity.scale = [1, length, 1]
        entity.orientation = simd_quatf(from: [0, 1, 0], to: span / length)
    }

    /// Its y along `along`, its z as near `across` as it goes.
    private static func basis(along: SIMD3<Float>, across: SIMD3<Float>) -> simd_quatf {
        let x = simd_cross(along, across)
        guard simd_length(x) > 0.001 else { return simd_quatf(from: [0, 1, 0], to: along) }
        let side = simd_normalize(x)
        return simd_quatf(simd_float3x3(columns: (side, along, simd_cross(side, along))))
    }
}

/// How the scene on screen is looked at, for a finger to ask it.
private final class MannequinStage {
    var look: (@MainActor (Float) -> Void)?
}

/// The mannequin doing the exercise on its own small stage; a finger turns the camera around it.
/// Under Reduce Motion it holds the exercise's hardest point, still.
struct ExerciseMannequinView: View {
    let motion: ExerciseMotion
    /// A fixed point of the repetition instead of the movement: a thumbnail, a screenshot.
    var frozenPhase: Double? = nil
    /// Whether a finger turns the camera. Off for a thumbnail, which is part of its row.
    var isInteractive = true
    /// The quiet tile behind the figure. Off where the figure stands on the sheet's own wash.
    var showsStage = true
    /// Held by its page (a sheet scrolled over it): the figure keeps its pose, nothing is computed.
    var isHeld = false

    @State private var stage = MannequinStage()
    @State private var turntable = SteelTurntable()
    @State private var zoom = SteelHumanZoom()
    /// Where a pinch started from.
    @State private var pinched: SteelHumanZoom?
    @State private var size = CGSize.zero
    @State private var frames: EventSubscription?
    /// `isHeld` mirrored into state: the frame callback reads state, not the struct it was built from.
    @State private var isHeldNow = false
    /// Scrolled out of sight, the figure holds its pose: nothing is computed for a scene nobody sees.
    @State private var isOnScreen = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme

    /// The point shown when nothing moves: asked for, or the hardest one under Reduce Motion.
    private var stillPhase: Double? {
        // Low Power Mode too: the figure holds its hardest point, nothing is computed per frame.
        frozenPhase ?? (reduceMotion || SharpitPower.shared.isLow ? motion.still ?? 0.5 : nil)
    }

    var body: some View {
        RealityView { content in
            content.camera = .virtual
            let rig = MannequinRig(motion, dark: colorScheme == .dark)
            rig.pose(at: stillPhase ?? 0)
            // It turns around the repetition's middle, not around its feet.
            let middle = Mannequin.bounds(motion).center, table = Entity()
            rig.root.position = -middle
            table.addChild(rig.root)
            content.add(table)
            let key = DirectionalLight()
            key.light.intensity = 2200
            key.look(at: .zero, from: [1.2, 2.6, 2.0], relativeTo: nil)
            content.add(key)
            let fill = DirectionalLight()
            fill.light.intensity = 1400
            fill.look(at: .zero, from: [-1.8, 1.0, -1.2], relativeTo: nil)
            content.add(fill)
            let camera = PerspectiveCamera()
            camera.camera.fieldOfViewInDegrees = 40
            // A thumbnail is seen more from the side, where a movement reads best small.
            let side: SIMD3<Float> = isInteractive ? [1, 0.5, 1.5] : [0.7, 0.4, 1.6]
            let turntable = turntable, isStill = stillPhase != nil
            @MainActor func look(turned angle: Float) {
                // Framed again as it turns: wide from the front, long from the side, never cut.
                let (target, from) = Mannequin.framing(motion, from: side, fieldOfView: 40, turned: angle)
                // A pinch narrows the eye's field round what is between the fingers: it never enters the body.
                let back = simd_normalize(from - target), right = simd_normalize(simd_cross([0, 1, 0], back)), up = simd_cross(back, right)
                let slope = tan(Float.pi / 9) / Float(zoom.scale), reach = simd_distance(from, target) * slope, wide = Float(size.width / max(size.height, 1))
                let aside = right * (Float(zoom.shift.x) * reach * wide) + up * (Float(zoom.shift.y) * reach)
                camera.camera.fieldOfViewInDegrees = 2 * atan(slope) * 180 / .pi
                camera.look(at: target - middle - aside, from: from - middle - aside, relativeTo: nil)
                table.orientation = simd_quatf(angle: angle, axis: [0, 1, 0])
                rig.clearView(from: side, turned: angle)
            }
            look(turned: 0)
            content.add(camera)
            stage.look = look
            guard !isStill else { return }
            // The scene's own frame clock moves the mannequin: driven from SwiftUI's timeline, the
            // figure stood still on the athlete's iPhone.
            let start = Date()
            frames = content.subscribe(to: SceneEvents.Update.self) { event in
                guard isOnScreen else { return }
                let turned = turntable.advance(by: event.deltaTime)
                if turned != nil || rig.zoom != zoom {
                    rig.zoom = zoom
                    look(turned: turntable.angle)
                }
                guard !isHeldNow else { return }
                rig.pose(at: Date().timeIntervalSince(start) / motion.duration)
            }
        }
        .onScrollVisibilityChange(threshold: 0.05) { isOnScreen = $0 }
        .onChange(of: isHeld, initial: true) { _, held in isHeldNow = held }
        .realityViewCameraControls(.none)
        .onGeometryChange(for: CGSize.self) { $0.size } action: { size = $0 }
        .contentShape(.rect)
        // Across only: a finger going down is reading the page.
        .simultaneousGesture(DragGesture(minimumDistance: 10).onChanged { touch in
            turntable.pull(touch)
            turnStill()
        }.onEnded(turntable.release))
        .simultaneousGesture(MagnifyGesture().onChanged { pinch in
            let from = pinched ?? zoom
            pinched = from
            zoom = from.pinched(by: pinch.magnification, at: pinch.startAnchor)
            turnStill()
        }.onEnded { _ in pinched = nil })
        .allowsHitTesting(isInteractive)
        // The stage: a quiet tile behind the figure, as the exercise's thumbnail has.
        .background(showsStage ? SharpitColor.tile : Color.clear)
        .id("\(colorScheme)-\(reduceMotion)-\(SharpitPower.shared.isLow)")
        .accessibilityElement()
        .accessibilityLabel(String(localized: "Démonstration de l’exercice"))
        .accessibilityHint(isInteractive ? String(localized: "Fais glisser pour tourner autour") : "")
    }

    /// A still scene has no clock of its own: it is looked at again as the finger goes, and stops with it.
    private func turnStill() {
        if stillPhase != nil { stage.look?(turntable.angle) }
    }
}
