import Metal
import RealityKit
import SwiftUI
import simd

/// The body of the muscles page, moved by an exercise's bones (docs/adr/0089): its points follow the
/// skeleton on the GPU, so the same person stands in Santé and lifts in the session.
@MainActor
final class MannequinSkin {
    let entity: ModelEntity
    private let mesh: LowLevelMesh
    private let body: MannequinBody
    /// What is held closes the hands.
    private let grips: Bool

    init?(_ motion: ExerciseMotion, tint: UIColor, muscles: [Muscle: UIColor]) {
        guard let body = MannequinBody.current, let mesh = body.makeMesh(), let resource = try? MeshResource(from: mesh),
              let paint = Self.paint(tint, muscles) else { return nil }
        (self.body, self.mesh) = (body, mesh)
        grips = motion.props.contains { MannequinPose.held.contains($0.kind) && !["knees", "ankle", "feet"].contains($0.grip ?? "") }
        var skin = SimpleMaterial(color: .white, roughness: 1, isMetallic: false)
        skin.color = .init(tint: .white, texture: .init(paint))
        entity = ModelEntity(mesh: resource, materials: [skin])
    }

    func pose(_ bones: [String: Mannequin.Bone], across: SIMD3<Float>, lateral: SIMD3<Float>, isOver: Bool) {
        guard let pose = MannequinPose(bones, across: across, lateral: lateral, isOver: isOver, grips: grips, joints: body.joints) else { return }
        body.move(mesh, to: pose.moves)
    }

    /// One column a muscle, from the bare body at the foot to its colour at the top: a point says its muscle
    /// across and how much it belongs to it upwards.
    private static func paint(_ tint: UIColor, _ muscles: [Muscle: UIColor]) -> TextureResource? {
        let names = SteelHumanMesh.muscles, columns = names.count + 1, rows = 32
        var tops = [UIColor](repeating: tint, count: columns)
        for (muscle, color) in muscles { if let index = names.firstIndex(of: muscle.onBody) { tops[index + 1] = color } }
        guard let space = CGColorSpace(name: CGColorSpace.sRGB), let context = CGContext(
            data: nil, width: columns, height: rows, bitsPerComponent: 8, bytesPerRow: 0, space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        for (column, top) in tops.enumerated() {
            for row in 0..<rows {
                context.setFillColor(tint.mixed(with: top, by: CGFloat(row) / CGFloat(rows - 1)).cgColor)
                context.fill(CGRect(x: column, y: row, width: 1, height: 1))
            }
        }
        return context.makeImage().flatMap { try? TextureResource(image: $0, options: .init(semantic: .color, mipmapsMode: .none)) }
    }
}

extension Muscle {
    /// The two small muscles the body does not draw take the one they lie under.
    nonisolated var onBody: String {
        switch self {
        case .serratus: Muscle.pectorals.rawValue
        case .levator: Muscle.traps.rawValue
        default: rawValue
        }
    }
}

private extension UIColor {
    func mixed(with other: UIColor, by share: CGFloat) -> UIColor {
        let (a, b) = (parts, other.parts), c = a + (b - a) * Double(share)
        return UIColor(red: c.x, green: c.y, blue: c.z, alpha: 1)
    }

    private var parts: SIMD3<Double> {
        var (red, green, blue, alpha) = (CGFloat.zero, CGFloat.zero, CGFloat.zero, CGFloat.zero)
        getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        return [red, green, blue]
    }
}

/// Where the body's joints are, at rest: across to the athlete's left, up from the floor, ahead.
nonisolated struct MannequinJoints: Sendable {
    static let count = 11
    var pelvis, chest, neck, shoulder, elbow, wrist, palm, tip, hip, knee, ankle: SIMD3<Float>

    init?(_ at: [SIMD3<Float>]) {
        guard at.count == Self.count else { return nil }
        (pelvis, chest, neck, shoulder, elbow, wrist) = (at[0], at[1], at[2], at[3], at[4], at[5])
        (palm, tip, hip, knee, ankle) = (at[6], at[7], at[8], at[9], at[10])
    }
}

/// A body's points, its muscles and what each follows, kept on the GPU.
nonisolated final class MannequinBody: @unchecked Sendable {
    private static let man = MannequinBody(.man)
    private static let woman = MannequinBody(.woman)

    /// The athlete's own body, as Santé shows it.
    static var current: MannequinBody? { SteelHumanShape.current == .woman ? woman : man }

    let joints: MannequinJoints
    private let points: SteelHumanMesh
    private let follows: any MTLBuffer
    private let pipeline: any MTLComputePipelineState

    private init?(_ shape: SteelHumanShape) {
        guard let points = SteelHumanMesh.of(shape), let url = Bundle.main.url(forResource: "SteelBones", withExtension: "bin"), let data = try? Data(contentsOf: url) else { return nil }
        let head = MannequinJoints.count * 12, start = head * 2
        guard data.count == start + points.count * 8 else { return nil }
        let own = shape == .man ? 0 : head
        let at = data.withUnsafeBytes { bytes in
            (0..<MannequinJoints.count).map { joint in
                SIMD3<Float>((0..<3).map { bytes.loadUnaligned(fromByteOffset: own + joint * 12 + $0 * 4, as: Float.self) })
            }
        }
        let device = points.queue.device
        guard let joints = MannequinJoints(at),
              let follows = data.withUnsafeBytes({ bytes in bytes.baseAddress.flatMap { device.makeBuffer(bytes: $0 + start, length: bytes.count - start) } }),
              let library = try? device.makeLibrary(source: Self.source, options: nil), let move = library.makeFunction(name: "follow"),
              let pipeline = try? device.makeComputePipelineState(function: move) else { return nil }
        (self.joints, self.points, self.follows, self.pipeline) = (joints, points, follows, pipeline)
    }

    /// What the shader writes: a place, a normal, and where its colour is on the paint.
    static let stride = 32

    @MainActor
    func makeMesh() -> LowLevelMesh? {
        var descriptor = LowLevelMesh.Descriptor()
        descriptor.vertexCapacity = points.count
        descriptor.indexCapacity = points.faceCount
        descriptor.indexType = .uint16
        descriptor.vertexAttributes = [
            .init(semantic: .position, format: .float3, offset: 0), .init(semantic: .normal, format: .float3, offset: 12), .init(semantic: .uv0, format: .float2, offset: 24),
        ]
        descriptor.vertexLayouts = [.init(bufferIndex: 0, bufferStride: Self.stride)]
        guard let mesh = try? LowLevelMesh(descriptor: descriptor) else { return nil }
        mesh.withUnsafeMutableIndices { $0.copyMemory(from: UnsafeRawBufferPointer(start: points.faces.contents(), count: points.faceCount * 2)) }
        // Any pose stays in it: RealityKit leaves out what it believes is off the picture.
        mesh.parts.replaceAll([.init(indexCount: points.faceCount, topology: .triangle, bounds: .init(min: [-4, -1, -4], max: [4, 5, 4]))])
        return mesh
    }

    @MainActor
    func move(_ mesh: LowLevelMesh, to moves: [MannequinPose.Move]) {
        guard let commands = points.queue.makeCommandBuffer(), let encoder = commands.makeComputeCommandEncoder() else { return }
        encoder.setComputePipelineState(pipeline)
        encoder.setBuffer(points.points, offset: 0, index: 0)
        encoder.setBuffer(follows, offset: 0, index: 1)
        encoder.setBytes(moves, length: MemoryLayout<MannequinPose.Move>.stride * moves.count, index: 2)
        encoder.setBuffer(mesh.replace(bufferIndex: 0, using: commands), offset: 0, index: 3)
        encoder.dispatchThreadgroups(
            MTLSize(width: (points.count + pipeline.threadExecutionWidth - 1) / pipeline.threadExecutionWidth, height: 1, depth: 1),
            threadsPerThreadgroup: MTLSize(width: pipeline.threadExecutionWidth, height: 1, depth: 1)
        )
        encoder.endEncoding()
        commands.commit()
    }

    /// The figure looks along x, its left hand towards −z; the file looks along z, its left towards x. The
    /// floor holds: a sole or a knee pressed on it flattens rather than go through.
    private static let source = """
    #include <metal_stdlib>
    using namespace metal;
    struct P { packed_short3 at; uchar muscle, weight; packed_char3 normal; char rest; };
    struct F { uchar4 bone, share; };
    struct M { float4 x, y, z, at; float4 nx, ny, nz; };
    struct O { packed_float3 at; packed_float3 normal; packed_float2 paint; };
    kernel void follow(uint i [[thread_position_in_grid]], const device P *points [[buffer(0)]], const device F *follows [[buffer(1)]], constant M *moves [[buffer(2)]], device O *out [[buffer(3)]]) {
      if (i >= \(SteelHumanMesh.pointCount)) return;
      P q = points[i]; F f = follows[i];
      float3 a = float3(short3(q.at)) * 0.00003, b = float3(char3(q.normal)) / 127;
      float3 p = float3(a.z, a.y + 0.858, -a.x), n = float3(b.z, b.y, -b.x), at = 0, normal = 0;
      for (int k = 0; k < 4; k++) {
        constant M &m = moves[f.bone[k]]; float s = f.share[k] / 255.0;
        at += s * (m.x.xyz * p.x + m.y.xyz * p.y + m.z.xyz * p.z + m.at.xyz);
        normal += s * (m.nx.xyz * n.x + m.ny.xyz * n.y + m.nz.xyz * n.z);
      }
      at.y = max(at.y, 0.003);
      out[i].at = at; out[i].normal = normalize(normal); out[i].paint = float2((q.muscle + 0.5) / 17.0, q.weight / 255.0 * 0.96 + 0.02);
    }
    """
}

/// Where each part of the body goes for a pose of the exercise's bones.
///
/// A bone says where a limb points, not which way it is turned: a bent elbow or knee does, since it only
/// folds one way, and a straight limb keeps the turn of the trunk it hangs from.
nonisolated struct MannequinPose {
    /// How a part moves, laid out as the shader reads it: a stretched turn and a place, then the turn alone.
    struct Move {
        var x, y, z, at: SIMD4<Float>
        var nx, ny, nz: SIMD4<Float>

        init(_ turn: simd_float3x3, stretched: simd_float3x3? = nil, taking from: SIMD3<Float>, to: SIMD3<Float>) {
            let whole = stretched ?? turn, place = to - whole * from
            (x, y, z, at) = (SIMD4(whole.columns.0, 0), SIMD4(whole.columns.1, 0), SIMD4(whole.columns.2, 0), SIMD4(place, 0))
            (nx, ny, nz) = (SIMD4(turn.columns.0, 0), SIMD4(turn.columns.1, 0), SIMD4(turn.columns.2, 0))
        }

        var turn: simd_float3x3 { .init(nx.xyz, ny.xyz, nz.xyz) }
        func place(_ point: SIMD3<Float>) -> SIMD3<Float> { x.xyz * point.x + y.xyz * point.y + z.xyz * point.z + at.xyz }
    }

    static let held: Set<ExerciseProp.Kind> = [.barbell, .dumbbells, .kettlebell, .rings, .pullUpBar, .dipBars, .barbellOnBack, .cable, .band, .wheel, .pole]
    private static let sideways = SIMD3<Float>(0, 0, 1)

    /// In the order the file numbers its bones.
    let moves: [Move]

    init?(_ bones: [String: Mannequin.Bone], across: SIMD3<Float>, lateral: SIMD3<Float>, isOver: Bool, grips: Bool, joints: MannequinJoints) {
        guard let torso = bones["torso"], let neck = bones["neck"] else { return nil }
        let flip: Float = isOver ? -1 : 1, trunk = Self.way(torso)
        func rest(_ joint: SIMD3<Float>, _ hand: Float) -> SIMD3<Float> { [joint.z, joint.y, joint.x * hand] }
        let pelvis = rest(joints.pelvis, 0), chest = rest(joints.chest, 0), nape = rest(joints.neck, 0)
        let upright = Self.frame(chest - pelvis, Self.sideways)
        let hips = Self.move(upright, Self.frame(trunk, lateral * flip), from: (pelvis, chest), to: (torso.from, torso.to))
        let ribs = Self.move(upright, Self.frame(trunk, across * flip), from: (pelvis, chest), to: (torso.from, torso.to))
        let nod = Self.swing(trunk, Self.way(neck)) * ribs.turn
        let head = Move(nod, taking: nape, to: ribs.place(nape))

        func side(_ hand: Float) -> [Move]? {
            // Turned over, the body's left is on the rig's other side.
            let name = hand * flip > 0 ? "L" : "R"
            guard let upper = bones["upperArm" + name], let fore = bones["forearm" + name], let thigh = bones["thigh" + name], let shin = bones["shin" + name],
                  let foot = bones["foot" + name], let palmBone = bones["hand" + name] else { return nil }
            let wrist = rest(joints.wrist, hand), palm = rest(joints.palm, hand), tip = rest(joints.tip, hand), ankle = rest(joints.ankle, hand)
            let arm = Self.limb(from: (rest(joints.shoulder, hand), rest(joints.elbow, hand), palm), to: (upper, fore), trunk: ribs.turn, folds: 1)
            let leg = Self.limb(from: (rest(joints.hip, hand), rest(joints.knee, hand), ankle), to: (thigh, shin), trunk: hips.turn, folds: -1)

            var turn = arm.lower.turn
            let forearm = Self.way(fore), bends = simd_length(palmBone.to - palmBone.from) > 0.01
            // Leaning on the floor, the hand lies flat on it, the fingers ahead.
            let leans = !bends && fore.to.y < 0.14 && forearm.y < -0.35
            if bends { turn = Self.swing(forearm, Self.way(palmBone)) * turn }
            if leans {
                var ahead = SIMD3<Float>(trunk.x, 0, trunk.z)
                if simd_length(ahead) < 0.3 { ahead = ribs.turn * SIMD3(1, 0, 0) * SIMD3(1, 0, 1) }
                if simd_length(ahead) > 0.01 { turn = Self.swing(turn * simd_normalize(tip - wrist), simd_normalize(ahead)) * turn }
            }
            let handMove = Move(turn, taking: wrist, to: arm.lower.place(wrist))
            let knuckles = turn * simd_normalize(simd_cross(simd_normalize(tip - wrist), SIMD3(0, 0, -hand)))
            let closed = grips && !leans ? simd_float3x3(simd_quatf(angle: 1.9, axis: knuckles)) * turn : turn
            let fingers = Move(closed, taking: palm, to: handMove.place(palm))

            // The sole lies along the foot, square to the shin's own turn.
            let ahead = Self.way(foot), level = simd_cross(simd_cross(ahead, leg.turned), ahead)
            let sole = Self.frame(ahead, simd_length(level) > 0.05 ? level : Self.sideways) * Self.frame(SIMD3(1, 0, 0), Self.sideways).transpose
            return [arm.upper, arm.lower, handMove, fingers, leg.upper, leg.lower, Move(sole, taking: ankle, to: shin.to)]
        }
        // The file's left is towards −z once it looks along x.
        guard let left = side(-1), let right = side(1) else { return nil }
        moves = [hips, ribs, head] + left + right
    }

    private static func limb(
        from rest: (SIMD3<Float>, SIMD3<Float>, SIMD3<Float>), to bones: (Mannequin.Bone, Mannequin.Bone), trunk: simd_float3x3, folds: Float
    ) -> (upper: Move, lower: Move, turned: SIMD3<Float>) {
        let upper = way(bones.0), lower = way(bones.1)
        let straight = swing(simd_normalize(trunk * simd_normalize(rest.1 - rest.0)), upper) * trunk * sideways
        let hinge = simd_cross(upper, lower) * folds, bent = simd_length(hinge)
        let share = simd_smoothstep(0.12, 0.57, bent)
        var across = straight
        if bent > 0.001 {
            across = simd_mix(straight, hinge / bent, SIMD3(repeating: share))
            if simd_length(across) < 0.2 { across = hinge / bent }
        }
        let below = swing(upper, lower) * simd_normalize(across - simd_dot(across, upper) * upper)
        return (
            move(frame(rest.1 - rest.0, sideways), frame(upper, across), from: (rest.0, rest.1), to: (bones.0.from, bones.0.to)),
            move(frame(rest.2 - rest.1, sideways), frame(lower, below), from: (rest.1, rest.2), to: (bones.1.from, bones.1.to)),
            below
        )
    }

    /// From one frame to another, stretched along the bone to the length the exercise was written for.
    private static func move(
        _ rest: simd_float3x3, _ frame: simd_float3x3, from: (SIMD3<Float>, SIMD3<Float>), to: (SIMD3<Float>, SIMD3<Float>)
    ) -> Move {
        let stretch = simd_length(to.1 - to.0) / simd_length(from.1 - from.0)
        return Move(frame * rest.transpose, stretched: frame * simd_float3x3(diagonal: [1, stretch, 1]) * rest.transpose, taking: from.0, to: to.0)
    }

    private static func way(_ bone: Mannequin.Bone) -> SIMD3<Float> {
        let span = bone.to - bone.from, length = simd_length(span)
        return length > 0.0001 ? span / length : [0, -1, 0]
    }

    /// Along `y`, as near across `z` as it goes.
    private static func frame(_ y: SIMD3<Float>, _ z: SIMD3<Float>) -> simd_float3x3 {
        let y = simd_normalize(y)
        var x = simd_cross(y, z)
        if simd_length(x) < 0.001 { x = simd_cross(y, SIMD3(0.3, 0.2, 0.9)) }
        x = simd_normalize(x)
        return simd_float3x3(x, y, simd_cross(x, y))
    }

    private static func swing(_ from: SIMD3<Float>, _ to: SIMD3<Float>) -> simd_float3x3 { simd_float3x3(simd_quatf(from: from, to: to)) }
}

private nonisolated extension SIMD4<Float> {
    var xyz: SIMD3<Float> { [x, y, z] }
}
