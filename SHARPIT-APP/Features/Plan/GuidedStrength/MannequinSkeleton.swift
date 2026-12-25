import Foundation
import simd

/// The poses of every exercise, worked out ahead for the man's and the woman's body: a loop of frames each,
/// played with no corner between them.
nonisolated final class ExerciseClips: Sendable {
    static let shared = ExerciseClips()

    private let data: Data
    /// Where the hips are, five turns (hips, both shoulders, both legs), then every other joint.
    static let joints = 3 + 5 * 4 + MannequinSkeleton.Bend.count
    /// The joints, then how much of each shape the skin of the shoulders and hips takes.
    static let width = joints + MannequinSkeleton.shapes

    private init?() {
        guard let url = Bundle.main.url(forResource: "exercise-clips", withExtension: "bin"), let data = try? Data(contentsOf: url, options: .mappedIfSafe) else { return nil }
        self.data = data
    }

    /// The pose at a point of the repetition, 0…1, along a curve through the four frames around it.
    func values(_ motion: ExerciseMotion, _ shape: SteelHumanShape, at phase: Double) -> [Float]? {
        guard let at = motion.at, let frames = motion.frames, frames > 3 else { return nil }
        let start = (at + (shape == .woman ? frames : 0)) * Self.width * 2
        guard start + frames * Self.width * 2 <= data.count else { return nil }
        let place = (phase - phase.rounded(.down)) * Double(frames), index = min(Int(place), frames - 1), t = Float(place - Double(index))
        let share: SIMD4<Float> = [((2 - t) * t - 1) * t, (3 * t - 5) * t * t + 2, ((4 - 3 * t) * t + 1) * t, (t - 1) * t * t] / 2
        return data.withUnsafeBytes { bytes in
            let rows = [frames - 1, 0, 1, 2].map { start + (index + $0) % frames * Self.width * 2 }
            return (0..<Self.width).map { column in
                var value: Float = 0
                for row in 0..<4 { value += share[row] * Float(Int16(littleEndian: bytes.loadUnaligned(fromByteOffset: rows[row] + column * 2, as: Int16.self))) }
                return value / (3..<23 ~= column ? 32_767 : 8_000)
            }
        }
    }
}

/// How a hand is held for the whole of a movement.
nonisolated enum MannequinHand: String, Codable, Sendable { case closed, open, flat }

/// The bones of a body and how a pose turns them. The figure looks along x, y is up, z is its right.
///
/// The same arithmetic as `scripts/animation` (`fk`, `allbones`), which checked every pose with it: a change
/// here is a change there (`MannequinSkeletonTests` holds the two together).
nonisolated struct MannequinSkeleton: Sendable {
    /// From the size of the file to that of the exercises' equipment.
    static let scale: Float = 1.06
    /// The shapes the skin takes over a joint that bends far: sixteen a shoulder, five a hip.
    static let shapes = 42

    enum Joint: Int, CaseIterable, Sendable {
        case pelvis, spine, chest, neck, head, clavicle, shoulder, elbow, wrist, knuckle, finger, thumb, hip, knee, ankle, ball, toe, fingerTip, crown
    }

    /// The joints one figure turns: the trunk's nine, then ten a side.
    enum Bend {
        static let count = 29
        static func side(_ right: Bool, _ index: Int) -> Int { 9 + (right ? 10 : 0) + index }
    }

    /// In the order the weights number them.
    enum Bone: Int, CaseIterable, Sendable {
        case hips, spine, chest, neck, head
        case clavicleL, upperArmL, foreArmL, handL, fingersL, fingerTipsL, thumbL, thighL, shinL, footL, toesL
        case clavicleR, upperArmR, foreArmR, handR, fingersR, fingerTipsR, thumbR, thighR, shinR, footR, toesR
        // What shares a turn along a limb, or folds a joint half-way.
        case upperArmTopL, foreArmTopL, foreArmMiddleL, thighTopL, shoulderFoldL, elbowFoldL, hipFoldL, kneeFoldL, ankleFoldL
        case upperArmTopR, foreArmTopR, foreArmMiddleR, thighTopR, shoulderFoldR, elbowFoldR, hipFoldR, kneeFoldR, ankleFoldR
    }

    private struct Side: Sendable {
        var sign: Float
        var arm, forearm, thigh, hinge, palm, palmOut, along: SIMD3<Float>
    }

    private let joints: [SIMD3<Float>]
    private let left: Side
    private let right: Side

    init(_ joints: [SIMD3<Float>]) {
        self.joints = joints
        func side(_ sign: Float) -> Side {
            func at(_ joint: Joint) -> SIMD3<Float> { joints[joint.rawValue] * [1, 1, -sign] }
            let arm = simd_normalize(at(.elbow) - at(.shoulder)), across = SIMD3<Float>(0, 0, 1)
            let wrist = at(.wrist), along = simd_normalize(at(.knuckle) - wrist)
            // Worked out on the left and mirrored: the palm of a hanging arm looks ahead.
            let straight = simd_normalize(joints[Joint.knuckle.rawValue] - joints[Joint.wrist.rawValue])
            var out = simd_normalize(simd_cross(straight, across))
            if out.x < 0 { out = -out }
            return Side(
                sign: sign, arm: arm, forearm: simd_normalize(wrist - at(.elbow)), thigh: simd_normalize(at(.knee) - at(.hip)),
                hinge: simd_normalize(across - simd_dot(across, arm) * arm), palm: wrist + (at(.knuckle) - wrist) * 0.8, palmOut: out * [1, 1, -sign], along: along
            )
        }
        (left, right) = (side(-1), side(1))
    }

    /// `values` as the clip gives them, one hand kind and one handle radius a side.
    func pose(_ values: [Float], hands: [MannequinHand], grip: [Float]) -> MannequinPose {
        func turn(_ index: Int) -> simd_float3x3 {
            let at = 3 + index * 4
            return simd_float3x3(simd_normalize(simd_quatf(ix: values[at + 1], iy: values[at + 2], iz: values[at + 3], r: values[at])))
        }
        func bend(_ index: Int) -> Float { values[23 + index] }
        /// Forward about −z, to the side about x, round about y.
        func trunk(_ first: Int, _ share: Float = 1) -> simd_float3x3 { Self.turned(by: SIMD3(-bend(first + 1), bend(first + 2), -bend(first)) * share) }

        var turns = [simd_float3x3](repeating: matrix_identity_float3x3, count: Bone.allCases.count)
        var places = [SIMD3<Float>](repeating: .zero, count: Bone.allCases.count), pivots = places
        func joint(_ joint: Joint) -> SIMD3<Float> { joints[joint.rawValue] * [1, 1, 0] }
        for (bone, at) in [(Bone.hips, Joint.pelvis), (.spine, .spine), (.chest, .chest), (.neck, .neck), (.head, .head)] { pivots[bone.rawValue] = joint(at) }
        func hang(_ bone: Bone, on parent: Bone, _ turn: simd_float3x3) {
            turns[bone.rawValue] = turns[parent.rawValue] * turn
            places[bone.rawValue] = places[parent.rawValue] + turns[parent.rawValue] * (pivots[bone.rawValue] - pivots[parent.rawValue])
        }
        turns[0] = turn(0)
        places[0] = [values[0], values[1], values[2]]
        hang(.spine, on: .hips, trunk(0))
        hang(.chest, on: .spine, trunk(3))
        hang(.neck, on: .chest, trunk(6, 0.5))
        hang(.head, on: .neck, trunk(6, 0.5))

        var held: [MannequinPose.Grip] = []
        var swell = [Float](repeating: 0, count: 34)
        for (index, limb) in [left, right].enumerated() {
            let isRight = index == 1, m = limb.sign, x = SIMD3<Float>(1, 0, 0), z = SIMD3<Float>(0, 0, 1)
            func bone(_ left: Bone) -> Bone { Bone(rawValue: left.rawValue + (isRight ? (left.rawValue < 27 ? 11 : 9) : 0)) ?? left }
            func at(_ joint: Joint) -> SIMD3<Float> { joints[joint.rawValue] * [1, 1, -m] }
            func side(_ index: Int) -> Float { bend(Bend.side(isRight, index)) }
            let (lift, reach, elbow, roll, wrist, tilt, knee, ankle, edge, toe) = (side(0), side(1), side(2), side(3), side(4), side(5), side(6), side(7), side(8), side(9))
            for (name, place) in [
                (Bone.clavicleL, Joint.clavicle), (.upperArmL, .shoulder), (.foreArmL, .elbow), (.handL, .wrist), (.fingersL, .knuckle), (.fingerTipsL, .finger), (.thumbL, .thumb),
                (.thighL, .hip), (.shinL, .knee), (.footL, .ankle), (.toesL, .ball), (.upperArmTopL, .shoulder), (.foreArmTopL, .elbow), (.foreArmMiddleL, .elbow), (.thighTopL, .hip),
                (.shoulderFoldL, .shoulder), (.elbowFoldL, .elbow), (.hipFoldL, .hip), (.kneeFoldL, .knee), (.ankleFoldL, .ankle),
            ] { pivots[bone(name).rawValue] = at(place) }
            func put(_ name: Bone, turn: simd_float3x3, at other: Bone) {
                turns[bone(name).rawValue] = turn
                places[bone(name).rawValue] = places[bone(other).rawValue]
            }
            func turned(_ name: Bone) -> simd_float3x3 { turns[bone(name).rawValue] }

            hang(bone(.clavicleL), on: .chest, Self.turned(by: [-m * lift, m * reach, 0]))
            // The arm turns with the chest and hangs from the collarbone.
            let shoulder = turn(isRight ? 2 : 1), hip = turn(isRight ? 4 : 3), chest = turns[Bone.chest.rawValue]
            hang(bone(.upperArmL), on: bone(.clavicleL), matrix_identity_float3x3)
            turns[bone(.upperArmL).rawValue] = chest * shoulder
            hang(bone(.foreArmL), on: bone(.upperArmL), Self.turned(by: limb.hinge * elbow))
            let forearm = turned(.foreArmL), rolls = -m * limb.forearm
            hang(bone(.handL), on: bone(.foreArmL), Self.turned(by: rolls * roll) * Self.turned(by: z * wrist) * Self.turned(by: limb.palmOut * (-m * tilt)))
            hang(bone(.thighL), on: .hips, hip)
            hang(bone(.shinL), on: bone(.thighL), Self.turned(by: -z * knee))
            hang(bone(.footL), on: bone(.shinL), Self.turned(by: z * ankle) * Self.turned(by: x * (m * edge)))
            hang(bone(.toesL), on: bone(.footL), Self.turned(by: z * toe))

            // A turn along a limb is shared out, or the skin wrings at the joint.
            put(.upperArmTopL, turn: chest * shoulder * Self.turned(by: limb.arm * (-0.65 * Self.twist(shoulder, about: limb.arm))), at: .upperArmL)
            put(.thighTopL, turn: turns[0] * hip * Self.turned(by: limb.thigh * (-0.6 * Self.twist(hip, about: limb.thigh))), at: .thighL)
            put(.foreArmTopL, turn: forearm * Self.turned(by: rolls * (roll * 0.08)), at: .foreArmL)
            put(.foreArmMiddleL, turn: forearm * Self.turned(by: rolls * (roll * 0.45)), at: .foreArmL)
            put(.foreArmL, turn: forearm * Self.turned(by: rolls * (roll * 0.85)), at: .foreArmL)
            func fold(_ name: Bone, _ parent: simd_float3x3, _ child: Bone) { put(name, turn: parent * Self.half(parent.transpose * turned(child)), at: child) }
            fold(.shoulderFoldL, turned(.clavicleL), .upperArmTopL)
            fold(.elbowFoldL, turned(.upperArmL), .foreArmTopL)
            fold(.hipFoldL, turns[0], .thighTopL)
            fold(.kneeFoldL, turned(.thighL), .shinL)
            fold(.ankleFoldL, turned(.shinL), .footL)

            let joint = places[bone(.upperArmL).rawValue], arm = simd_normalize(places[bone(.foreArmL).rawValue] - joint), collar = turned(.clavicleL)
            let raised = acos(simd_clamp(simd_dot(collar * limb.arm, arm), -1, 1))

            let (first, second, thumb): (Float, Float, SIMD3<Float>) = switch hands[index] {
            case .closed: (82, 88, [34, -30, 10])
            case .open: (5, 8, .zero)
            case .flat: (-24, -4, .zero)
            }
            let degree = Float.pi / 180
            hang(bone(.fingersL), on: bone(.handL), Self.turned(by: z * (first * degree)))
            hang(bone(.fingerTipsL), on: bone(.fingersL), Self.turned(by: z * (second * degree)))
            hang(bone(.thumbL), on: bone(.handL), Self.turned(by: z * (thumb.x * degree)) * Self.turned(by: limb.along * (m * thumb.y * degree)) * Self.turned(by: limb.palmOut * (m * thumb.z * degree)))

            let hand = turned(.handL)
            held.append(.init(at: places[bone(.handL).rawValue] + hand * (limb.palm + limb.palmOut * (0.016 + grip[index]) - at(.wrist)), axis: hand * z, back: -(hand * limb.palmOut)))
            // The file numbers the athlete's left first.
            func swells(_ muscle: String, _ much: Float) { if let index = SteelHumanMesh.muscles.firstIndex(of: muscle) { swell[index + 1 + (isRight ? 17 : 0)] = much } }
            swells("biceps", 0.009 * simd_smoothstep(0.5, 2.3, elbow))
            swells("triceps", 0.005 * (1 - simd_smoothstep(0, 0.7, elbow)))
            swells("calves", 0.006 * simd_smoothstep(0.1, 0.8, -ankle))
            swells("quads", 0.004 * (1 - simd_smoothstep(0, 0.6, knee)))
            swells("delts", 0.005 * simd_smoothstep(0.6, 1.8, raised))
        }
        let moves = turns.indices.map { MannequinPose.Move(turns[$0], places[$0] - turns[$0] * pivots[$0]) }
        return MannequinPose(moves: moves, swell: swell, shapes: Array(values.dropFirst(ExerciseClips.joints)), grips: held, turns: turns, places: places, pivots: pivots)
    }

    /// A turn about `axis` by its length, in radians.
    static func turned(by axis: SIMD3<Float>) -> simd_float3x3 {
        let angle = simd_length(axis)
        return angle < 0.000001 ? matrix_identity_float3x3 : simd_float3x3(simd_quatf(angle: angle, axis: axis / angle))
    }

    /// How much of a turn is about the limb itself.
    private static func twist(_ turn: simd_float3x3, about axis: SIMD3<Float>) -> Float {
        let q = simd_quatf(turn), angle = 2 * atan2(simd_dot(q.imag, axis), q.real)
        return angle - 2 * .pi * ((angle + .pi) / (2 * .pi)).rounded(.down)
    }

    private static func half(_ turn: simd_float3x3) -> simd_float3x3 {
        var q = simd_quatf(turn)
        if q.real < 0 { q = simd_quatf(vector: -q.vector) }
        let angle = 2 * acos(min(1, q.real)), length = simd_length(q.imag)
        return length < 0.000001 ? matrix_identity_float3x3 : turned(by: q.imag / length * (angle / 2))
    }
}

/// Where every part of the body is, and what its hands hold.
nonisolated struct MannequinPose: Sendable {
    /// A turn and a move as a dual quaternion, laid out as the shader reads it.
    struct Move: Sendable {
        var turn, move: SIMD4<Float>

        init(_ turn: simd_float3x3, _ place: SIMD3<Float>) {
            let q = simd_quatf(turn)
            (self.turn, move) = (q.vector, (simd_quatf(real: 0, imag: place) * q).vector / 2)
        }

        func place(_ point: SIMD3<Float>) -> SIMD3<Float> {
            let q = simd_quatf(vector: turn)
            return q.act(point) + 2 * (simd_quatf(vector: move) * q.conjugate).imag
        }
    }

    struct Grip: Sendable {
        /// The middle of the handle, and along it.
        var at, axis: SIMD3<Float>
        /// Away from the back of the hand.
        var back: SIMD3<Float>
    }

    let moves: [Move]
    /// How much each muscle swells, in metres: the seventeen of the left, then the right.
    let swell: [Float]
    /// How much of each shape the skin takes: the left shoulder's, the right's, then the hips'.
    let shapes: [Float]
    /// The left hand's, then the right's.
    let grips: [Grip]
    fileprivate let turns: [simd_float3x3]
    fileprivate let places: [SIMD3<Float>]
    fileprivate let pivots: [SIMD3<Float>]

    fileprivate init(moves: [Move], swell: [Float], shapes: [Float], grips: [Grip], turns: [simd_float3x3], places: [SIMD3<Float>], pivots: [SIMD3<Float>]) {
        (self.moves, self.swell, self.shapes, self.grips, self.turns, self.places, self.pivots) = (moves, swell, shapes, grips, turns, places, pivots)
    }

    func joint(_ bone: MannequinSkeleton.Bone) -> SIMD3<Float> { places[bone.rawValue] }
    /// Where something set on a bone at rest has gone, `offset` from the bone's own joint.
    func ride(_ bone: MannequinSkeleton.Bone, _ offset: SIMD3<Float>) -> SIMD3<Float> { places[bone.rawValue] + turns[bone.rawValue] * offset }
    func turn(_ bone: MannequinSkeleton.Bone) -> simd_quatf { simd_quatf(turns[bone.rawValue]) }
    func rest(_ bone: MannequinSkeleton.Bone) -> SIMD3<Float> { pivots[bone.rawValue] }
}
