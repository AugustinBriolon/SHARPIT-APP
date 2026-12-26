import RealityKit
import SwiftUI

// An exercise shown by a 3D mannequin the app builds from cylinders, spheres and boxes — no model
// file, no licence, nothing to host — moved by a few key poses per exercise (`exercise-motions.json`)
// and turned with a finger. See docs/spikes/exercise-animation-spike.md.

/// One exercise's movement: key poses through one repetition, each giving the pelvis position and
/// the direction of every body segment. The app eases between keys; this is all an exercise ships.
nonisolated struct ExerciseMotion: Codable, Equatable, Sendable {
    /// One repetition, in seconds.
    var duration: Double
    /// The athlete's left, in the scene (metres, y up). Default +z; a side-lying exercise turns it up.
    var lateral: [Float]?
    var props: [ExerciseProp]
    /// Where Reduce Motion holds the mannequin still: the exercise's hardest point.
    var still: Double?
    /// Keys already sampled along an eased curve (planted feet or hands, solved key by key): eased
    /// again, the motion would pause at every key, so it runs straight between them.
    var linear: Bool?
    var keys: [Key]

    nonisolated struct Key: Codable, Equatable, Sendable {
        /// When in the repetition, 0…1, rising.
        var t: Double
        /// The pelvis, in metres.
        var p: [Float]
        /// Segment → direction, for the left side. A right-side segment mirrors the left unless the
        /// key writes it with an « R » (« thighR »), as an asymmetric exercise (a lunge) does.
        /// « lift » is not a direction: its first value raises both shoulders along the trunk, in
        /// metres (a shrug), eased like the rest. « twist » neither: its first value turns the
        /// shoulders about the trunk, in radians (a torso rotation).
        var d: [String: [Float]]
    }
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
        /// roller): `at` is its offset from the ankles' middle.
        case footplate
    }

    /// The tilt as a rotation around the scene's z axis.
    var tilt: simd_quatf { simd_quatf(angle: (angle ?? 0) * .pi / 180, axis: [0, 0, 1]) }
}

/// The body every exercise shares, and the pose of one point of a repetition.
nonisolated enum Mannequin {
    /// « hand » is never drawn: written in a key, it bends the wrist, and what is held rides its end
    /// (a wrist curl); absent, the hand is the forearm's end.
    static let segments = ["torso", "neck", "upperArm", "forearm", "hand", "thigh", "shin", "foot"]
    static let length: [String: Float] = [
        "torso": 0.5, "neck": 0.1, "upperArm": 0.28, "forearm": 0.27, "thigh": 0.42, "shin": 0.42, "foot": 0.2, "hand": 0.09,
    ]
    /// Thick, toy-like limbs, all of one thickness and ending round — no hands, no feet (the
    /// athlete's call, 2026-11-28): the figure reads at thumbnail size and sits with its equipment.
    static let limbRadius: Float = 0.07
    static let limbs: Set<String> = ["upperArm", "forearm", "thigh", "shin"]
    static let shoulderHalfWidth: Float = 0.2
    static let hipHalfWidth: Float = 0.1
    static let headRadius: Float = 0.15
    /// The trunk as a block: front to back, and side to side.
    static let torsoDepth: Float = 0.22
    static let torsoWidth: Float = 0.42

    struct Bone: Equatable {
        let name: String
        let segment: String
        let from: SIMD3<Float>
        let to: SIMD3<Float>
    }

    /// Every bone of the pose at `phase`, chained from the pelvis.
    static func bones(_ motion: ExerciseMotion, at phase: Double) -> [Bone] {
        let (pelvis, directions) = pose(motion, at: phase)
        let lateral = lateralAxis(motion)
        func direction(_ segment: String, right: Bool) -> SIMD3<Float> {
            let fallback = SIMD3<Float>(0, -1, 0)
            if right, let own = directions[segment + "R"] { return safeNormalize(own, fallback) }
            let left = safeNormalize(directions[segment] ?? fallback, fallback)
            return right ? left - 2 * simd_dot(left, lateral) * lateral : left
        }
        func step(_ start: SIMD3<Float>, _ segment: String, right: Bool = false) -> SIMD3<Float> {
            start + direction(segment, right: right) * (length[segment] ?? 0)
        }
        let chest = step(pelvis, "torso")
        let lift = direction("torso", right: false) * (directions["lift"]?.x ?? 0)
        // « twist »: the shoulders turned about the trunk, in radians (a torso rotation); the hips stay.
        let across = simd_quatf(angle: directions["twist"]?.x ?? 0, axis: direction("torso", right: false)).act(lateral)
        var bones = [
            Bone(name: "torso", segment: "torso", from: pelvis, to: chest),
            Bone(name: "neck", segment: "neck", from: chest, to: step(chest, "neck")),
        ]
        for (side, right) in [("L", false), ("R", true)] {
            let sign: Float = right ? -1 : 1
            let shoulder = chest + across * sign * shoulderHalfWidth + lift
            let elbow = step(shoulder, "upperArm", right: right)
            let hip = pelvis + lateral * sign * hipHalfWidth
            let knee = step(hip, "thigh", right: right)
            let ankle = step(knee, "shin", right: right)
            let wrist = step(elbow, "forearm", right: right)
            let hand = directions["hand"] == nil && directions["handR"] == nil ? wrist : step(wrist, "hand", right: right)
            bones += [
                Bone(name: "upperArm" + side, segment: "upperArm", from: shoulder, to: elbow),
                Bone(name: "forearm" + side, segment: "forearm", from: elbow, to: wrist),
                Bone(name: "hand" + side, segment: "hand", from: wrist, to: hand),
                Bone(name: "thigh" + side, segment: "thigh", from: hip, to: knee),
                Bone(name: "shin" + side, segment: "shin", from: knee, to: ankle),
                Bone(name: "foot" + side, segment: "foot", from: ankle, to: step(ankle, "foot", right: right)),
            ]
        }
        return bones
    }

    static func lateralAxis(_ motion: ExerciseMotion) -> SIMD3<Float> {
        safeNormalize(vector(motion.lateral ?? [0, 0, 1]), SIMD3(0, 0, 1))
    }

    /// The pelvis and the directions at `phase`, eased between the two keys around it.
    static func pose(_ motion: ExerciseMotion, at phase: Double) -> (SIMD3<Float>, [String: SIMD3<Float>]) {
        let keys = motion.keys
        guard let first = keys.first else { return (.zero, [:]) }
        let clamped = min(max(phase, 0), 1)
        guard let next = keys.firstIndex(where: { $0.t >= clamped }), next > 0 else {
            return (vector(first.p), first.d.mapValues(vector))
        }
        let from = keys[next - 1], to = keys[next]
        let raw = Float((clamped - from.t) / max(to.t - from.t, .ulpOfOne))
        let eased = SIMD3<Float>(repeating: motion.linear == true ? raw : raw * raw * (3 - 2 * raw))
        var directions: [String: SIMD3<Float>] = [:]
        for name in Set(from.d.keys).union(to.d.keys) {
            let start = from.d[name].map(vector) ?? to.d[name].map(vector) ?? .zero
            let end = to.d[name].map(vector) ?? start
            // A segment turns about its joint: its direction sweeps an arc, not a chord.
            directions[name] = name == "lift" || name == "twist" ? simd_mix(start, end, eased) : arc(start, end, eased.x)
        }
        return (simd_mix(vector(from.p), vector(to.p), eased), directions)
    }

    /// The box the whole repetition stays in, props held included: what the camera frames.
    static func bounds(_ motion: ExerciseMotion) -> (center: SIMD3<Float>, radius: Float) {
        var low = SIMD3<Float>(repeating: .greatestFiniteMagnitude)
        var high = -low
        for sample in 0...12 {
            for bone in bones(motion, at: Double(sample) / 12) {
                low = simd_min(low, simd_min(bone.from, bone.to))
                high = simd_max(high, simd_max(bone.from, bone.to))
            }
        }
        for prop in motion.props where [.bench, .mat, .block].contains(prop.kind) {
            let at = vector(prop.at ?? [0, 0, 0]), half = vector(prop.size ?? [0, 0, 0]) / 2
            // Tilted, a box reaches at most its half-diagonal in the plane it turns in.
            let reach = prop.angle == nil ? half : SIMD3(simd_length(SIMD2(half.x, half.y)), simd_length(SIMD2(half.x, half.y)), half.z)
            low = simd_min(low, at - reach)
            high = simd_max(high, at + reach)
        }
        for prop in motion.props where prop.kind == .ball && prop.grip != "feet" {
            let radius = (prop.size?.first ?? 0.65) / 2, at = vector(prop.at ?? [0, radius, 0])
            low = simd_min(low, at - radius)
            high = simd_max(high, at + radius)
        }
        for prop in motion.props where prop.kind == .cable {
            let at = vector(prop.at ?? [0, 0, 0])
            low = simd_min(low, SIMD3(at.x, 0, -abs(at.z)))
            high = simd_max(high, SIMD3(at.x, at.y, abs(at.z)))
        }
        for prop in motion.props where prop.kind == .barbell && prop.grip == "landmine" {
            let pivot = vector(prop.at ?? [1.5, 0.03, 0])
            low = simd_min(low, pivot)
            high = simd_max(high, pivot)
        }
        low.y = min(low.y, 0)
        let center = (low + high) / 2
        // The head, the hands and what they hold reach past the joints.
        return (center, max(simd_length(high - low) / 2, 0.5) + 0.3)
    }

    /// Spherical interpolation between two directions; nearly opposite ones fall back to a chord.
    static func arc(_ start: SIMD3<Float>, _ end: SIMD3<Float>, _ t: Float) -> SIMD3<Float> {
        let a = safeNormalize(start, SIMD3(0, -1, 0)), b = safeNormalize(end, SIMD3(0, -1, 0))
        let cosine = min(max(simd_dot(a, b), -1), 1)
        guard cosine > -0.995, cosine < 0.9999 else { return simd_mix(a, b, SIMD3(repeating: t)) }
        let angle = acos(cosine)
        return (sin((1 - t) * angle) * a + sin(t * angle) * b) / sin(angle)
    }

    /// The axis of a dumbbell's handle held in a hand: across the forearm. Across the body for an
    /// ordinary grip, along the body for a neutral (hammer) grip — the dumbbell turns with the wrist.
    static func handleAxis(forearm: SIMD3<Float>, lateral: SIMD3<Float>, neutral: Bool) -> SIMD3<Float> {
        let f = safeNormalize(forearm, SIMD3(0, -1, 0))
        let axis = neutral ? simd_cross(lateral, f) : lateral - simd_dot(lateral, f) * f
        return safeNormalize(axis, neutral ? SIMD3(1, 0, 0) : lateral)
    }

    static func vector(_ array: [Float]) -> SIMD3<Float> {
        array.count == 3 ? SIMD3(array[0], array[1], array[2]) : .zero
    }

    private static func safeNormalize(_ v: SIMD3<Float>, _ fallback: SIMD3<Float>) -> SIMD3<Float> {
        let length = simd_length(v)
        return length > 0.0001 ? v / length : fallback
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
        }
    }

    static func motion(catalogId: String? = nil, name: String? = nil) -> ExerciseMotion? {
        key(catalogId: catalogId, name: name).flatMap { file.motions[$0] }
    }

    /// The bundled picture of a motion, still: `exercise-thumb-bench-press.heic`, and its dark twin
    /// `exercise-thumb-bench-press-dark.heic`, rendered on the dark tile (the athlete's call, 2026-12-05).
    nonisolated static func thumbName(_ key: String, dark: Bool = false) -> String {
        "exercise-thumb-\(key)" + (dark ? "-dark" : "")
    }

    /// The motion's name for an exercise: its own alias first, then its catalog id.
    static func key(catalogId: String? = nil, name: String? = nil) -> String? {
        let names = name.map(ExerciseMediaCatalog.nameCandidates) ?? []
        if let key = names.lazy.compactMap({ index.aliases?[ExerciseMediaCatalog.normalize($0)] }).first { return key }
        guard let id = ExerciseMediaCatalog.resolveCatalogId(catalogId: catalogId, name: name) else { return nil }
        return index.catalog[id]
    }
}

/// What the mannequin and its equipment are made of.
@MainActor
struct MannequinPalette {
    var limb: any RealityKit.Material
    var trunk: any RealityKit.Material
    var shorts: any RealityKit.Material
    var frame: any RealityKit.Material
    var pad: any RealityKit.Material
    var mat: any RealityKit.Material
    var load: any RealityKit.Material
    /// Parts made of something else, by bone (« thighL »), by segment (« thigh »), « torso » or « hips ».
    var parts: [String: any RealityKit.Material] = [:]

    /// Light limbs, a grey trunk, dark shorts and frames, and one accent, the brand's lime, on what is
    /// lifted.
    static func matte(dark: Bool) -> MannequinPalette {
        func tone(_ white: CGFloat) -> SimpleMaterial {
            SimpleMaterial(color: UIColor(white: white, alpha: 1), roughness: 1, isMetallic: false)
        }
        return MannequinPalette(
            limb: tone(dark ? 0.9 : 0.97), trunk: tone(dark ? 0.62 : 0.72), shorts: tone(dark ? 0.38 : 0.2),
            frame: tone(dark ? 0.32 : 0.3), pad: tone(dark ? 0.24 : 0.42), mat: tone(dark ? 0.2 : 0.84),
            load: SimpleMaterial(color: UIColor(SharpitColor.pillarRecovery), roughness: 0.9, isMetallic: false)
        )
    }
}

/// The entities of one mannequin: built once, posed every frame.
@MainActor
final class MannequinRig {
    let root = Entity()
    private var limbs: [String: ModelEntity] = [:]
    private var caps: [String: (ModelEntity, ModelEntity)] = [:]
    private let head: ModelEntity
    private let trunk: ModelEntity
    private let pelvis: ModelEntity
    private var carried: [(ExerciseProp, Entity)] = []
    private var strapAnchors: [SIMD3<Float>] = []
    private let shadow: ModelEntity

    init(_ motion: ExerciseMotion, dark: Bool, palette: MannequinPalette? = nil) {
        let palette = palette ?? .matte(dark: dark)
        let (frame, pad, mat, load) = (palette.frame, palette.pad, palette.mat, palette.load)

        func material(_ bone: Mannequin.Bone) -> any RealityKit.Material {
            palette.parts[bone.name] ?? palette.parts[bone.segment] ?? (bone.segment == "thigh" ? palette.shorts : palette.limb)
        }
        for bone in Mannequin.bones(motion, at: 0) {
            guard Mannequin.limbs.contains(bone.segment) else { continue }
            let r = Mannequin.limbRadius
            let body = ModelEntity(mesh: .generateCylinder(height: 1, radius: r), materials: [material(bone)])
            let start = ModelEntity(mesh: .generateSphere(radius: r), materials: [material(bone)])
            let end = ModelEntity(mesh: .generateSphere(radius: r), materials: [material(bone)])
            for entity in [body, start, end] { root.addChild(entity) }
            limbs[bone.name] = body
            caps[bone.name] = (start, end)
        }
        let torsoLength = Mannequin.length["torso"] ?? 0.5
        trunk = ModelEntity(
            mesh: .generateBox(size: [Mannequin.torsoDepth, torsoLength + 0.1, Mannequin.torsoWidth], cornerRadius: 0.09),
            materials: [palette.parts["torso"] ?? palette.trunk]
        )
        pelvis = ModelEntity(
            mesh: .generateBox(size: [Mannequin.torsoDepth + 0.01, 0.24, Mannequin.torsoWidth - 0.04], cornerRadius: 0.09),
            materials: [palette.parts["hips"] ?? palette.shorts]
        )
        head = ModelEntity(mesh: .generateSphere(radius: Mannequin.headRadius), materials: [palette.limb])
        // A soft dark disc under the figure: it sits on the ground without a floor being drawn.
        // Light in the dark, where a deeper disc read as a hole.
        var shade = UnlitMaterial(color: .black)
        shade.blending = .transparent(opacity: .init(floatLiteral: dark ? 0.18 : 0.1))
        shadow = ModelEntity(mesh: .generateCylinder(height: 0.002, radius: 1), materials: [shade])
        for entity in [trunk, pelvis, head, shadow] { root.addChild(entity) }

        let lateral = Mannequin.lateralAxis(motion)
        for prop in motion.props {
            switch prop.kind {
            case .bench, .mat, .block:
                let size = Mannequin.vector(prop.size ?? [1.2, 0.06, 0.3])
                let at = Mannequin.vector(prop.at ?? [0, 0.42, 0])
                let top = ModelEntity(mesh: .generateBox(size: size, cornerRadius: min(0.03, size.y / 2)), materials: [prop.kind == .mat ? mat : pad])
                top.position = at
                top.orientation = prop.tilt
                root.addChild(top)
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
                let pulleys = at.z == 0 ? [at] : [at, SIMD3(at.x, at.y, -at.z)]
                for pulley in pulleys {
                    // The column stands just behind its pulley, from the floor to above it.
                    let height = max(pulley.y, 0.3) + 0.15
                    let column = ModelEntity(mesh: .generateBox(size: [0.08, height, 0.08], cornerRadius: 0.02), materials: [frame])
                    column.position = [pulley.x + (pulley.x >= 0 ? 0.08 : -0.08), height / 2, pulley.z]
                    let wheel = ModelEntity(mesh: .generateSphere(radius: 0.045), materials: [frame])
                    wheel.position = pulley
                    root.addChild(column)
                    root.addChild(wheel)
                }
                // The cables, placed every frame: one to the middle of the hands, one per hand, or
                // one to the hand that holds it (a one-arm exercise).
                let lines = Self.cableLines(prop)
                for _ in 0..<lines {
                    carried.append((prop, ModelEntity(mesh: .generateCylinder(height: 1, radius: 0.008), materials: [frame])))
                }
                if prop.grip == "bar" {
                    let handle = ModelEntity(mesh: .generateCylinder(height: 0.5, radius: 0.018), materials: [frame])
                    handle.name = "handle"
                    handle.orientation = simd_quatf(from: [0, 1, 0], to: lateral)
                    carried.append((prop, handle))
                }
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
            case .footplate:
                let size = Mannequin.vector(prop.size ?? [0.5, 0.04, 0.6])
                let plate = ModelEntity(mesh: .generateBox(size: size, cornerRadius: min(0.02, size.y / 2)), materials: [pad])
                plate.orientation = prop.tilt
                carried.append((prop, plate))
            case .kettlebell:
                let holder = Entity()
                let bell = ModelEntity(mesh: .generateSphere(radius: 0.11), materials: [load])
                bell.position = [0, -0.1, 0]
                holder.addChild(bell)
                carried.append((prop, holder))
            case .rings:
                for _ in 0..<2 {
                    let holder = Entity()
                    // Lime is the load, what is lifted; rings are held, like a bar: the frame's grey.
                    let ring = ModelEntity(mesh: .generateCylinder(height: 0.035, radius: 0.1), materials: [frame])
                    ring.orientation = simd_quatf(angle: .pi / 2, axis: [1, 0, 0])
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
            case .pullUpBar:
                let bar = ModelEntity(mesh: .generateCylinder(height: 1.3, radius: 0.025), materials: [frame])
                bar.orientation = simd_quatf(from: [0, 1, 0], to: lateral)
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
        // Where each ring's strap hangs from: above the hand at rest.
        let strapTop = Mannequin.vector(motion.props.first { $0.kind == .rings }?.at ?? [0, 2.4, 0]).y
        strapAnchors = Mannequin.bones(motion, at: 0).filter { $0.segment == "forearm" }.map { SIMD3($0.to.x, strapTop, $0.to.z) }
        let (middle, radius) = Mannequin.bounds(motion)
        shadow.position = [middle.x, 0.001, middle.z]
        shadow.scale = [(radius - 0.3) * 0.8, 1, (radius - 0.3) * 0.6]
        pose(motion, at: 0)
    }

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

    /// A rotation taking the block's long axis (y) to `along`, its width (z) as near `across` as it goes.
    private static func basis(along: SIMD3<Float>, across: SIMD3<Float>) -> simd_quatf {
        let x = simd_cross(along, across)
        guard simd_length(x) > 0.001 else { return simd_quatf(from: [0, 1, 0], to: along) }
        let xAxis = simd_normalize(x)
        return simd_quatf(simd_float3x3(columns: (xAxis, along, simd_cross(xAxis, along))))
    }

    /// Places every part between its joints, and the carried equipment with the body.
    /// The repetition's poses, computed once each: `Mannequin.bones` builds dictionaries and arrays,
    /// which the scene's clock asked for on every frame, on the main thread, while the page scrolls.
    private var loop: [Int: [Mannequin.Bone]] = [:]
    private var shownStep: Int?

    /// The pose of a running repetition at `elapsed` seconds, sixty a second: a frame that falls on
    /// the pose already shown (every other one at 120 Hz) costs nothing, and a pose seen in an
    /// earlier repetition is read back instead of computed.
    func play(_ motion: ExerciseMotion, elapsed: TimeInterval) {
        let steps = MannequinLoop.steps(duration: motion.duration)
        let step = MannequinLoop.step(elapsed: elapsed, duration: motion.duration)
        guard step != shownStep else { return }
        shownStep = step
        let bones = loop[step] ?? Mannequin.bones(motion, at: Double(step) / Double(steps))
        loop[step] = bones
        apply(bones, motion)
    }

    func pose(_ motion: ExerciseMotion, at phase: Double) {
        shownStep = nil
        apply(Mannequin.bones(motion, at: phase), motion)
    }

    private func apply(_ bones: [Mannequin.Bone], _ motion: ExerciseMotion) {
        let lateral = Mannequin.lateralAxis(motion)
        var byName: [String: Mannequin.Bone] = [:]
        for bone in bones { byName[bone.name] = bone }
        // The shoulders' line: the lateral axis, turned when the trunk twists.
        let shoulders = (byName["upperArmL"]?.from ?? lateral) - (byName["upperArmR"]?.from ?? .zero)
        let across = simd_length(shoulders) > 0.01 ? simd_normalize(shoulders) : lateral
        let turn = simd_quatf(from: lateral, to: across)
        for bone in bones {
            let span = bone.to - bone.from
            let length = simd_length(span)
            guard length > 0 else { continue }
            let direction = span / length
            switch bone.segment {
            case "torso":
                trunk.position = bone.from + direction * (length / 2 + 0.03)
                trunk.orientation = Self.basis(along: direction, across: across)
                pelvis.position = bone.from
                pelvis.orientation = Self.basis(along: direction, across: lateral)
            case "neck":
                head.position = bone.from + direction * (Mannequin.headRadius + 0.07)
            case "foot", "hand":
                continue
            default:
                guard let limb = limbs[bone.name], let (start, end) = caps[bone.name] else { continue }
                limb.position = (bone.from + bone.to) / 2
                limb.scale = [1, length, 1]
                limb.orientation = simd_quatf(from: [0, 1, 0], to: direction)
                start.position = bone.from
                end.position = bone.to
            }
        }
        let handPoints = ["handL", "handR"].compactMap { byName[$0]?.to }

        guard handPoints.count == 2, let chest = byName["torso"]?.to, let hips = byName["torso"]?.from else { return }
        let middle = (handPoints[0] + handPoints[1]) / 2
        var perKind: [ExerciseProp.Kind: Int] = [:]
        for (prop, entity) in carried {
            let index = perKind[prop.kind, default: 0]
            perKind[prop.kind] = index + 1
            let offset = Mannequin.vector(prop.at ?? [0, 0, 0])
            switch prop.kind {
            case .barbell where prop.grip == "landmine":
                // From the pivot to just past the hands, the plate a hand's width below them.
                let pivot = Mannequin.vector(prop.at ?? [1.5, 0.03, 0])
                let held = prop.hand == "L" ? handPoints[0] : prop.hand == "R" ? handPoints[1] : middle
                let span = held - pivot
                let reach = max(simd_length(span), 0.01)
                let along = span / reach
                entity.position = pivot
                entity.orientation = simd_quatf(from: [0, 1, 0], to: along)
                if let shaft = entity.findEntity(named: "shaft") {
                    shaft.scale = [1, reach + 0.1, 1]
                    shaft.position = [0, (reach + 0.1) / 2, 0]
                }
                entity.findEntity(named: "plate")?.position = [0, reach - 0.15, 0]
            case .barbell, .pullUpBar, .wheel: entity.position = middle
            case .medicineBall: entity.position = middle + offset
            case .kettlebell: entity.position = prop.hand == "R" ? handPoints[1] : prop.hand == "L" ? handPoints[0] : middle
            case .barbellOnBack:
                // It rides the trunk: leaning forward, it stays on the shoulders instead of over the neck.
                entity.position = chest + Self.basis(along: simd_normalize(chest - hips), across: across).act(offset)
                entity.orientation = turn
            case .barbellOnHips: entity.position = hips + offset
            case .dipBars: entity.position = handPoints[min(index, 1)]
            case .dumbbells:
                let side = prop.hand == "R" ? 1 : min(index, 1)
                // Across the hand when the wrist bends, else across the forearm.
                let forearm = [side == 0 ? "handL" : "handR", side == 0 ? "forearmL" : "forearmR"]
                    .compactMap { byName[$0] }.first { simd_length($0.to - $0.from) > 0.01 }
                entity.position = handPoints[side]
                if let forearm {
                    let axis = Mannequin.handleAxis(forearm: forearm.to - forearm.from, lateral: lateral, neutral: prop.grip == "neutral")
                    entity.orientation = simd_quatf(from: [0, 1, 0], to: axis)
                }
            case .band:
                let side = prop.hand == "R" ? 1 : min(index, 1)
                // « grip: ankle »: tied at `at`, looped round the left ankle (a hip rotation).
                let ankle = byName["shinL"]?.to
                // « grip: knees »: from one thigh to the other, just above the knees.
                func aboveKnee(_ name: String) -> SIMD3<Float>? { byName[name].map { simd_mix($0.from, $0.to, SIMD3(repeating: 0.85)) } }
                let knees = prop.grip == "knees" ? aboveKnee("thighL").flatMap { l in aboveKnee("thighR").map { (l, $0) } } : nil
                let hand = knees?.1 ?? (prop.grip == "ankle" ? (ankle ?? handPoints[0]) : prop.grip == "hands" ? handPoints[1] : handPoints[side])
                // Held in both hands, tied at `at`, or stood on: under the foot on the hand's side.
                let anchor: SIMD3<Float> = knees?.0 ?? (prop.grip == "hands" ? handPoints[0] : prop.at.map(Mannequin.vector)
                    ?? (byName[side == 0 ? "shinL" : "shinR"]?.to).map { SIMD3($0.x, 0.02, $0.z) } ?? SIMD3(hand.x, 0.02, hand.z))
                let span = hand - anchor
                let length = max(simd_length(span), 0.01)
                entity.position = anchor + span / 2
                entity.scale = [1, length, 1]
                entity.orientation = simd_quatf(from: [0, 1, 0], to: span / length)
            case .rings:
                let hand = handPoints[min(index, 1)]
                entity.position = hand
                if let strap = entity.findEntity(named: "strap"), index < strapAnchors.count {
                    let up = strapAnchors[index] - hand
                    let length = max(simd_length(up), 0.01)
                    strap.position = up / 2
                    strap.scale = [1, length, 1]
                    strap.orientation = simd_quatf(from: [0, 1, 0], to: up / length)
                }
            case .cable:
                if entity.name == "handle" {
                    entity.position = middle
                    continue
                }
                let pulley = Mannequin.vector(prop.at ?? [0.6, 1.9, 0])
                let lines = Self.cableLines(prop)
                let hand = prop.hand == "R" ? handPoints[1] : prop.hand == "L" ? handPoints[0] : lines == 1 ? middle : handPoints[min(index, 1)]
                // A crossover's second pulley is the first mirrored, on the right hand's side.
                let from = index == 1 && pulley.z != 0 ? SIMD3(pulley.x, pulley.y, -pulley.z) : pulley
                let span = hand - from
                let length = max(simd_length(span), 0.01)
                entity.position = from + span / 2
                entity.scale = [1, length, 1]
                entity.orientation = simd_quatf(from: [0, 1, 0], to: span / length)
            case .footplate, .ball:
                if let left = byName["shinL"]?.to, let right = byName["shinR"]?.to {
                    entity.position = (left + right) / 2 + offset
                }
            case .bench, .mat, .block, .pole: break
            }
        }
    }
}

/// How a running repetition is cut into poses: sixty a second, whatever the screen's rate.
nonisolated enum MannequinLoop {
    static func steps(duration: Double) -> Int { max(1, Int((duration * 60).rounded())) }

    static func step(elapsed: TimeInterval, duration: Double) -> Int {
        guard duration > 0 else { return 0 }
        let phase = elapsed.truncatingRemainder(dividingBy: duration) / duration
        return min(steps(duration: duration) - 1, Int(phase * Double(steps(duration: duration))))
    }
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
            rig.pose(motion, at: stillPhase ?? 0)
            // The orbit turns around the scene's origin: the repetition's middle is moved there,
            // or a standing exercise would turn around its feet, its head out of the picture.
            let (middle, radius) = Mannequin.bounds(motion)
            rig.root.position = -middle
            content.add(rig.root)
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
            // A thumbnail is not turned: it is framed closer, and more from the side, where a
            // movement reads best small.
            let view = isInteractive
                ? simd_normalize(SIMD3<Float>(1.0, 0.75, 1.5)) * radius * 2.6
                : simd_normalize(SIMD3<Float>(0.7, 0.4, 1.6)) * radius * 2.5
            camera.look(at: .zero, from: view, relativeTo: nil)
            content.add(camera)
            guard stillPhase == nil else { return }
            // The scene's own frame clock moves the mannequin: driven from SwiftUI's timeline, the
            // figure stood still on the athlete's iPhone.
            let motion = motion
            let start = Date()
            frames = content.subscribe(to: SceneEvents.Update.self) { _ in
                guard isOnScreen, !isHeldNow else { return }
                rig.play(motion, elapsed: Date().timeIntervalSince(start))
            }
        }
        .onScrollVisibilityChange(threshold: 0.05) { isOnScreen = $0 }
        .onChange(of: isHeld, initial: true) { _, held in isHeldNow = held }
        .realityViewCameraControls(isInteractive ? .orbit : .none)
        .allowsHitTesting(isInteractive)
        // The stage: a quiet tile behind the figure, as the exercise's thumbnail has.
        .background(showsStage ? SharpitColor.tile : Color.clear)
        .id("\(colorScheme)-\(reduceMotion)-\(SharpitPower.shared.isLow)")
        .accessibilityElement()
        .accessibilityLabel(String(localized: "Démonstration de l’exercice"))
        .accessibilityHint(isInteractive ? String(localized: "Fais glisser pour tourner autour") : "")
    }
}
