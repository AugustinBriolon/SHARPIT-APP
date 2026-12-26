import Metal
import RealityKit
import SwiftUI
import simd

/// The body of the muscles page doing an exercise (docs/adr/0092, 0090): the poses were worked out ahead on
/// this very body (`scripts/animation`), the app reads them and folds the skin on the GPU.
@MainActor
final class MannequinSkin {
    let entity: ModelEntity
    private let mesh: LowLevelMesh
    private let body: MannequinBody
    private let motion: ExerciseMotion
    private let worn: any MTLBuffer

    init?(_ motion: ExerciseMotion, tint: UIColor, muscles: [Muscle: UIColor]) {
        guard let body = MannequinBody.current, let mesh = body.makeMesh(), let resource = try? MeshResource(from: mesh),
              let paint = Self.paint(tint, muscles) else { return nil }
        (self.body, self.mesh, self.motion) = (body, mesh, motion)
        worn = body.wearing(motion.hands ?? [.open, .open], grip: motion.grip ?? [0.02, 0.02])
        var skin = SimpleMaterial(color: .white, roughness: 1, isMetallic: false)
        skin.color = .init(tint: .white, texture: .init(paint))
        entity = ModelEntity(mesh: resource, materials: [skin])
    }

    /// Nil when the movement has no pose: nothing then moves, nothing is guessed.
    func pose(at phase: Double) -> MannequinPose? {
        guard let pose = body.pose(motion, at: phase) else { return nil }
        body.move(mesh, to: pose, wearing: worn)
        return pose
    }

    /// One column a muscle, from the bare body at the foot to its colour at the top: a point says its muscle
    /// across and how much it belongs to it upwards. One picture serves every figure painted alike.
    private static func paint(_ tint: UIColor, _ muscles: [Muscle: UIColor]) -> TextureResource? {
        let names = SteelHumanMesh.muscles, columns = names.count + 1, rows = 32
        var tops = [UIColor](repeating: tint, count: columns)
        for (muscle, color) in muscles { if let index = names.firstIndex(of: muscle.onBody) { tops[index + 1] = color } }
        let key = tops.map(\.key)
        if let known = paints[key] { return known }
        guard let space = CGColorSpace(name: CGColorSpace.sRGB), let context = CGContext(
            data: nil, width: columns, height: rows, bitsPerComponent: 8, bytesPerRow: 0, space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        for (column, top) in tops.enumerated() {
            for row in 0..<rows {
                context.setFillColor(tint.mixed(with: top, by: CGFloat(row) / CGFloat(rows - 1)).cgColor)
                context.fill(CGRect(x: column, y: row, width: 1, height: 1))
            }
        }
        let made = context.makeImage().flatMap { try? TextureResource(image: $0, options: .init(semantic: .color, mipmapsMode: .none)) }
        if paints.count > 24 { paints.removeAll() }
        paints[key] = made
        return made
    }

    private static var paints: [[SIMD3<Double>]: TextureResource] = [:]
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
        let (a, b) = (key, other.key), c = a + (b - a) * Double(share)
        return UIColor(red: c.x, green: c.y, blue: c.z, alpha: 1)
    }

    var key: SIMD3<Double> {
        var (red, green, blue, alpha) = (CGFloat.zero, CGFloat.zero, CGFloat.zero, CGFloat.zero)
        getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        return [red, green, blue]
    }
}

/// A body's points, its skeleton and what each point follows, kept on the GPU.
nonisolated final class MannequinBody: @unchecked Sendable {
    private static let man = MannequinBody(.man)
    private static let woman = MannequinBody(.woman)

    /// The athlete's own body, as Santé shows it.
    static var current: MannequinBody? { of(.current) }
    static func of(_ shape: SteelHumanShape) -> MannequinBody? { shape == .woman ? woman : man }

    let skeleton: MannequinSkeleton
    private let shape: SteelHumanShape
    private let points: SteelHumanMesh
    private let follows: any MTLBuffer
    private let folds: [Fold]
    private let around: any MTLBuffer
    private let follow, bend, light: any MTLComputePipelineState
    private let hands: MannequinHands?

    /// The skin over one joint: its points, and the shapes they take when it bends far.
    private struct Fold {
        var points, shapes, starts: any MTLBuffer
        var place: Place
    }

    /// Laid out as the shader reads it.
    private struct Place {
        var count, shapes: UInt32
        /// The first of its shapes in the pose, and the bone that folds the joint.
        var first, bone: UInt32
        /// The shoulders' weights were fitted for plain blending.
        var isPlain: UInt32
    }

    private init?(_ shape: SteelHumanShape) {
        guard let points = SteelHumanMesh.of(shape), let url = Bundle.main.url(forResource: "SteelBones", withExtension: "bin"), let data = try? Data(contentsOf: url) else { return nil }
        let head = MannequinSkeleton.Joint.allCases.count * 12, start = head * 2
        let after = start + points.count * 8
        guard data.count > after else { return nil }
        let own = shape == .man ? 0 : head
        let joints = data.withUnsafeBytes { bytes in
            MannequinSkeleton.Joint.allCases.indices.map { joint in
                SIMD3<Float>((0..<3).map { bytes.loadUnaligned(fromByteOffset: own + joint * 12 + $0 * 4, as: Float.self) })
            }
        }
        let device = points.queue.device
        guard let follows = data.withUnsafeBytes({ bytes in bytes.baseAddress.flatMap { device.makeBuffer(bytes: $0 + start, length: points.count * 8) } }),
              let library = try? device.makeLibrary(source: Self.source, options: nil),
              let (folds, around) = Self.folds(data, from: after, of: points, on: device) else { return nil }
        let steps = ["follow", "bend", "light"].compactMap { library.makeFunction(name: $0).flatMap { try? device.makeComputePipelineState(function: $0) } }
        guard steps.count == 3 else { return nil }
        (skeleton, self.shape, self.points, self.follows, self.folds, self.around) = (MannequinSkeleton(joints), shape, points, follows, folds, around)
        (follow, bend, light) = (steps[0], steps[1], steps[2])
        hands = MannequinHands(shape)
    }

    /// Both shoulders, then both hips; and, for each of their points, the two others of every face it is on:
    /// skin that stretches takes its light from where it has gone.
    private static func folds(_ data: Data, from start: Int, of body: SteelHumanMesh, on device: any MTLDevice) -> ([Fold], any MTLBuffer)? {
        let faces = UnsafeBufferPointer(start: body.faces.contents().assumingMemoryBound(to: UInt16.self), count: body.faceCount)
        var beside = [[UInt16]](repeating: [], count: body.count)
        var folds: [Fold] = [], around: [UInt16] = [], cursor = start, first: UInt32 = 0
        let bones: [MannequinSkeleton.Bone] = [.shoulderFoldL, .shoulderFoldR, .hipFoldL, .hipFoldR]
        let read: [(points: [UInt16], shapes: Data)] = bones.compactMap { _ in
            guard cursor + 4 <= data.count else { return nil }
            func number(_ at: Int) -> UInt16 { data.withUnsafeBytes { UInt16(littleEndian: $0.loadUnaligned(fromByteOffset: at, as: UInt16.self)) } }
            let count = Int(number(cursor)), shapes = Int(number(cursor + 2)), from = cursor + 4, size = count * shapes * 3
            guard from + count * 2 + size <= data.count else { return nil }
            cursor = from + count * 2 + size
            return ((0..<count).map { number(from + $0 * 2) }, data.subdata(in: from + count * 2..<cursor))
        }
        guard read.count == bones.count, read.reduce(0, { $0 + $1.shapes.count / max($1.points.count, 1) / 3 }) == MannequinSkeleton.shapes else { return nil }
        for point in read.flatMap(\.points) { beside[Int(point)] = [0] }
        for face in Swift.stride(from: 0, to: faces.count, by: 3) {
            let corners = [faces[face], faces[face + 1], faces[face + 2]]
            for turn in 0..<3 where !beside[Int(corners[turn])].isEmpty { beside[Int(corners[turn])] += [corners[(turn + 1) % 3], corners[(turn + 2) % 3]] }
        }
        for (index, part) in read.enumerated() {
            var starts: [UInt32] = [UInt32(around.count)]
            for point in part.points {
                around += beside[Int(point)].dropFirst()
                starts.append(UInt32(around.count))
            }
            let shapes = part.shapes.count / part.points.count / 3
            guard let points = device.makeBuffer(bytes: part.points, length: part.points.count * 2), let ends = device.makeBuffer(bytes: starts, length: starts.count * 4),
                  let moved = part.shapes.withUnsafeBytes({ bytes in bytes.baseAddress.flatMap { device.makeBuffer(bytes: $0, length: bytes.count) } }) else { return nil }
            folds.append(Fold(points: points, shapes: moved, starts: ends, place: Place(count: UInt32(part.points.count), shapes: UInt32(shapes), first: first, bone: UInt32(bones[index].rawValue), isPlain: index < 2 ? 1 : 0)))
            first += UInt32(shapes)
        }
        return device.makeBuffer(bytes: around, length: around.count * 2).map { (folds, $0) }
    }

    func pose(_ motion: ExerciseMotion, at phase: Double) -> MannequinPose? {
        ExerciseClips.shared?.values(motion, shape, at: phase).map { skeleton.pose($0, grip: motion.grip ?? [0.02, 0.02]) }
    }

    /// The body's points, its hands already in the shape they keep for the whole movement.
    @MainActor
    func wearing(_ kinds: [MannequinHand], grip: [Float]) -> any MTLBuffer {
        guard let hands, kinds.count == 2, grip.count == 2 else { return points.points }
        let shapes = [0, 1].map { MannequinHands.shape(kinds[$0], radius: grip[$0]) }
        if let made = worn[shapes] { return made }
        let length = points.count * SteelHumanMesh.stride
        guard let made = points.queue.device.makeBuffer(bytes: points.points.contents(), length: length, options: .storageModeShared) else { return points.points }
        for side in 0..<2 { hands.put(on: made.contents(), side: side, shape: shapes[side]) }
        worn[shapes] = made
        return made
    }

    @MainActor private var worn: [[Int]: any MTLBuffer] = [:]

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
    func move(_ mesh: LowLevelMesh, to pose: MannequinPose, wearing worn: any MTLBuffer) {
        guard let commands = points.queue.makeCommandBuffer(), let encoder = commands.makeComputeCommandEncoder() else { return }
        var count = UInt32(points.count)
        let written = mesh.replace(bufferIndex: 0, using: commands)
        func run(_ step: any MTLComputePipelineState, over count: Int) {
            encoder.setComputePipelineState(step)
            let width = step.threadExecutionWidth
            encoder.dispatchThreadgroups(MTLSize(width: (count + width - 1) / width, height: 1, depth: 1), threadsPerThreadgroup: MTLSize(width: width, height: 1, depth: 1))
        }
        encoder.setBuffer(worn, offset: 0, index: 0)
        encoder.setBuffer(follows, offset: 0, index: 1)
        encoder.setBytes(pose.moves, length: MemoryLayout<MannequinPose.Move>.stride * pose.moves.count, index: 2)
        encoder.setBuffer(written, offset: 0, index: 3)
        encoder.setBytes(&count, length: 4, index: 4)
        encoder.setBytes(pose.swell, length: 4 * pose.swell.count, index: 5)
        run(follow, over: points.count)
        encoder.setBytes(pose.shapes, length: 4 * pose.shapes.count, index: 6)
        // Every point is in its place before any takes its light from its neighbours.
        for step in [bend, light] {
            for fold in folds {
                var place = fold.place
                encoder.setBytes(&place, length: MemoryLayout<Place>.stride, index: 4)
                encoder.setBuffer(fold.points, offset: 0, index: 7)
                encoder.setBuffer(step === light ? fold.starts : fold.shapes, offset: 0, index: 8)
                encoder.setBuffer(around, offset: 0, index: 9)
                run(step, over: Int(place.count))
            }
        }
        encoder.endEncoding()
        commands.commit()
    }

    /// Dual quaternions: a joint folds without the skin thinning; over the shoulders and hips it then takes the
    /// shapes worked out ahead for the pose. The file looks along z with its left towards x; the figure looks
    /// along x with its left towards −z. A muscle at work swells a little.
    private static let source = """
    #include <metal_stdlib>
    using namespace metal;
    struct P { packed_short3 at; uchar muscle, weight; packed_char3 normal; char rest; };
    struct F { uchar4 bone, share; };
    struct M { float4 turn, move; };
    struct O { packed_float3 at; packed_float3 normal; packed_float2 paint; };
    struct Fold { uint count, shapes, first, bone, plain; };
    static float3 spin(float4 q, float3 v) { return v + 2 * cross(q.xyz, cross(q.xyz, v) + q.w * v); }
    static float3 carry(float4 turn, float4 dual, float3 p) { return spin(turn, p) + 2 * (turn.w * dual.xyz - dual.w * turn.xyz + cross(turn.xyz, dual.xyz)); }
    static float3 place(P q, float3 n, constant float *swell) {
      float3 a = float3(short3(q.at)) * 0.00003;
      return float3(a.z, a.y + 0.858, -a.x) * \(MannequinSkeleton.scale) + n * (q.weight / 255.0) * swell[q.muscle + (a.x > 0 ? 0 : 17)];
    }
    static float3 facing(P q) { float3 b = float3(char3(q.normal)) / 127; return float3(b.z, b.y, -b.x); }
    kernel void follow(uint i [[thread_position_in_grid]], const device P *points [[buffer(0)]], const device F *follows [[buffer(1)]], constant M *moves [[buffer(2)]],
                       device O *out [[buffer(3)]], constant uint &count [[buffer(4)]], constant float *swell [[buffer(5)]]) {
      if (i >= count) return;
      P q = points[i]; F f = follows[i]; float3 n = facing(q), p = place(q, n, swell);
      float4 lead = moves[f.bone[0]].turn, turn = 0, dual = 0;
      for (int k = 0; k < 4; k++) {
        constant M &m = moves[f.bone[k]]; float s = f.share[k] / 255.0 * (dot(m.turn, lead) < 0 ? -1.0 : 1.0);
        turn += s * m.turn; dual += s * m.move;
      }
      float size = length(turn); turn /= size; dual /= size;
      float3 at = carry(turn, dual, p);
      at.y = max(at.y, 0.002);
      out[i].at = at; out[i].normal = normalize(spin(turn, n)); out[i].paint = float2((q.muscle + 0.5) / 17.0, q.weight / 255.0 * 0.96 + 0.02);
    }
    kernel void bend(uint j [[thread_position_in_grid]], const device P *points [[buffer(0)]], const device F *follows [[buffer(1)]], constant M *moves [[buffer(2)]],
                     device O *out [[buffer(3)]], constant Fold &fold [[buffer(4)]], constant float *swell [[buffer(5)]], constant float *much [[buffer(6)]],
                     const device ushort *of [[buffer(7)]], const device packed_char3 *shapes [[buffer(8)]]) {
      if (j >= fold.count) return;
      uint i = of[j]; float3 at = float3(out[i].at), more = 0;
      if (fold.plain) {
        P q = points[i]; F f = follows[i]; float3 p = place(q, facing(q), swell); at = 0;
        for (int k = 0; k < 4; k++) { constant M &m = moves[f.bone[k]]; at += f.share[k] / 255.0 * carry(m.turn, m.move, p); }
      }
      for (uint k = 0; k < fold.shapes; k++) more += much[fold.first + k] * float3(char3(shapes[j * fold.shapes + k]));
      at += spin(moves[fold.bone].turn, more / 127);
      at.y = max(at.y, 0.002);
      out[i].at = at;
    }
    kernel void light(uint j [[thread_position_in_grid]], device O *out [[buffer(3)]], constant Fold &fold [[buffer(4)]],
                      const device ushort *of [[buffer(7)]], const device uint *starts [[buffer(8)]], const device ushort *around [[buffer(9)]]) {
      if (j >= fold.count) return;
      uint i = of[j]; float3 at = float3(out[i].at), n = 0;
      for (uint k = starts[j]; k < starts[j + 1]; k += 2) n += cross(float3(out[around[k]].at) - at, float3(out[around[k + 1]].at) - at);
      if (length_squared(n) > 0) out[i].normal = normalize(n);
    }
    """
}

/// The hands of a body, closed on each handle the exercises use, laid flat, round a ball, at rest or shut:
/// fingers of three joints folded until they touched (`scripts/animation/grip.py`).
nonisolated struct MannequinHands: Sendable {
    /// In the order the file writes them; a closed hand has the shape of the nearest handle.
    static let handles: [Float] = [0.015, 0.02, 0.025, 0.03]
    static let count = handles.count + 4

    static func shape(_ kind: MannequinHand, radius: Float) -> Int {
        switch kind {
        case .closed: handles.indices.min { abs(handles[$0] - radius) < abs(handles[$1] - radius) } ?? 0
        case .ball: handles.count
        case .flat: handles.count + 1
        case .open: handles.count + 2
        case .fist: handles.count + 3
        }
    }

    private let data: Data
    /// Where the left hand then the right one start in the file, and how many points each has.
    private let sides: [(start: Int, points: Int)]

    init?(_ shape: SteelHumanShape) {
        guard let url = Bundle.main.url(forResource: "SteelHands", withExtension: "bin"), let data = try? Data(contentsOf: url, options: .mappedIfSafe) else { return nil }
        var cursor = 0, found: [(Int, Int)] = []
        for _ in 0..<4 {
            guard cursor + 2 <= data.count else { return nil }
            let points = Int(data.withUnsafeBytes { UInt16(littleEndian: $0.loadUnaligned(fromByteOffset: cursor, as: UInt16.self)) })
            found.append((cursor + 2, points))
            cursor += 2 + points * 2 + Self.count * points * 9
        }
        guard cursor == data.count else { return nil }
        (self.data, sides) = (data, Array(found[shape == .man ? 0..<2 : 2..<4]))
    }

    /// The body's points a hand is made of.
    func points(side: Int) -> [Int] {
        let (start, count) = sides[side]
        return data.withUnsafeBytes { bytes in (0..<count).map { Int(UInt16(littleEndian: bytes.loadUnaligned(fromByteOffset: start + $0 * 2, as: UInt16.self))) } }
    }

    /// Writes one hand over the body's own points: three steps of place, then a normal.
    func put(on body: UnsafeMutableRawPointer, side: Int, shape: Int) {
        let (start, count) = sides[side], from = start + count * 2 + shape * count * 9
        data.withUnsafeBytes { bytes in
            guard let base = bytes.baseAddress else { return }
            for (index, point) in points(side: side).enumerated() {
                guard point < SteelHumanMesh.pointCount else { continue }
                let to = body + point * SteelHumanMesh.stride
                to.copyMemory(from: base + from + index * 6, byteCount: 6)
                (to + 8).copyMemory(from: base + from + count * 6 + index * 3, byteCount: 3)
            }
        }
    }
}

/// Asked by the licence of the scan, with what was changed, wherever the body is shown to be read.
struct BodyCredit: View {
    var body: some View {
        Text("Corps : BodyParts3D, © The Database Center for Life Science, licence CC Attribution 4.0 International, modifié.")
            .font(SharpitTypography.meta)
            .foregroundStyle(SharpitColor.slate)
            .fixedSize(horizontal: false, vertical: true)
    }
}
