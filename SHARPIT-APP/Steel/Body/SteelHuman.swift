import Metal
import QuartzCore
import SwiftUI
import UIKit
import simd

/// A real body in three dimensions, each muscle on the colour of its freshness: a finger across it turns
/// it round, two bring it closer, a touch says which muscle is under it.
///
/// Both shapes come from BodyParts3D's skin (© The Database Center for Life Science, CC Attribution 4.0):
/// `scripts/steel-human.py` makes it a plain mannequin, cuts it into the catalog's muscles, and draws the
/// woman out of it, the only body published being a man's.
struct SteelHuman: View {
    let muscles: [V1MuscleFreshnessEntry]
    let shape: SteelHumanShape
    var turntable: SteelTurntable
    /// The one muscle in full colour, the others stepping back.
    var chosen: String?
    var canZoom = false
    let touched: (String?) -> Void

    @State private var size = CGSize.zero
    @State private var zoom = SteelHumanZoom()
    @State private var pinched: SteelHumanZoom?
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        SteelHumanSurface(mesh: SteelHumanMesh.of(shape), look: look, turntable: turntable)
            .contentShape(.rect)
            // Across only: a finger going down is reading the page.
            .simultaneousGesture(DragGesture(minimumDistance: 10).onChanged(turntable.pull).onEnded(turntable.release))
            .simultaneousGesture(MagnifyGesture().onChanged { pinch in
                let from = pinched ?? zoom
                pinched = from
                zoom = from.pinched(by: pinch.magnification, at: pinch.startAnchor)
            }.onEnded { _ in pinched = nil }, including: canZoom ? .all : .none)
            .simultaneousGesture(SpatialTapGesture().onEnded { touch in
                touched(SteelHumanMesh.of(shape)?.muscle(at: touch.location, in: size, turned: turntable.angle, zoom: zoom))
            })
            .onGeometryChange(for: CGSize.self) { $0.size } action: { size = $0 }
            .accessibilityElement()
            .accessibilityLabel("Ton corps, muscle par muscle")
            .accessibilityHint("Fais glisser pour tourner autour")
    }

    private var look: SteelHumanLook { SteelHumanLook(muscles, chosen: chosen, isDark: colorScheme == .dark, zoom: zoom) }
}

nonisolated enum SteelHumanShape: String, Sendable, CaseIterable {
    case man = "SteelMan", woman = "SteelWoman"

    /// The athlete's own; one who is neither chooses (`SteelBodyPage`).
    init(_ sex: AthleteSex?, chosen: SteelHumanShape) {
        self = switch sex {
        case .female: .woman
        case .male: .man
        case .other, nil: chosen
        }
    }

    static let key = "sharpit.steelHuman"

    /// The one kept for the athlete, for what is drawn outside Santé.
    static var current: SteelHumanShape { UserDefaults.standard.string(forKey: key).flatMap(SteelHumanShape.init(rawValue:)) ?? .man }

    /// The athlete's own body, for the pages that do not read the profile. Only written when it changes,
    /// and never while a store is made: a write redraws the root view, which makes the stores again, and
    /// the app span at launch until iOS killed it (2026-12-24).
    static func keep(_ sex: AthleteSex?, in defaults: UserDefaults = .standard) {
        guard sex == .female || sex == .male else { return }
        let own = SteelHumanShape(sex, chosen: .man).rawValue
        if defaults.string(forKey: key) != own { defaults.set(own, forKey: key) }
    }
}

/// A muscle's freshness as a colour: green once recovered, yellow, orange, then red for one that is spent.
nonisolated enum SteelFreshness {
    static func heat(_ percent: Int) -> Double { 0.52 + 0.42 * min(1, Double(100 - percent) / 65) }
}

/// How close the body is seen, and what part of it.
nonisolated struct SteelHumanZoom: Equatable, Sendable {
    var scale: Double = 1
    /// Where the picture's middle went, in halves of the frame.
    var shift = SIMD2<Double>(0, 0)

    /// The point between the two fingers stays under them.
    func pinched(by magnification: Double, at anchor: UnitPoint) -> SteelHumanZoom {
        let next = min(3.2, max(1, scale * magnification)), change = next / scale
        let point = SIMD2(anchor.x * 2 - 1, 1 - anchor.y * 2)
        let moved = point - (point - shift) * change, room = next - 1
        return SteelHumanZoom(scale: next, shift: simd_clamp(moved, SIMD2(repeating: -room), SIMD2(repeating: room)))
    }
}

/// A place on the body in a colour of its own, whatever muscle is under it.
nonisolated struct SteelHumanMark: Equatable, Sendable {
    /// The body's point at its middle: the same on the man and on the woman.
    var point: Int
    /// In metres.
    var reach: Float
    var tint: SIMD3<Float>
}

nonisolated struct SteelHumanLook: Equatable, Sendable {
    /// The bare body's colour, then one a muscle.
    var tints: [SIMD4<Float>] = []
    var marks: [SteelHumanMark] = []
    var zoom = SteelHumanZoom()
}

nonisolated extension SteelHumanLook {
    static func bare(isDark: Bool) -> SIMD4<Float> { isDark ? [0.40, 0.41, 0.46, 1] : [0.86, 0.865, 0.89, 1] }

    /// The bare body, some of its muscles or its places in colour, each at its level.
    init(muscles: [Muscle: Double] = [:], marks: [SteelHumanMark] = [], isDark: Bool) {
        let bare = Self.bare(isDark: isDark), levels = Dictionary(muscles.map { ($0.key.onBody, $0.value) }, uniquingKeysWith: max)
        tints = [bare] + SteelHumanMesh.muscles.map { name in levels[name].map { SteelColor.rgb($0, isDark: isDark) } ?? bare }
        self.marks = marks
    }

    init(_ muscles: [V1MuscleFreshnessEntry], chosen: String? = nil, isDark: Bool, zoom: SteelHumanZoom = .init()) {
        let body = Self.bare(isDark: isDark)
        let read = Dictionary(muscles.filter { $0.state != .calibrating }.map { ($0.muscle, $0.freshnessPct) }, uniquingKeysWith: { $1 })
        tints = [body] + SteelHumanMesh.muscles.map { name in
            guard let percent = read[name] else { return body }
            let tint = SteelColor.rgb(SteelFreshness.heat(percent), isDark: isDark)
            return chosen == nil || chosen == name ? tint : simd_mix(body, tint, SIMD4(repeating: 0.25))
        }
        self.zoom = zoom
    }
}

/// The body's shape, read once and kept on the GPU. Never written after it is made, so read from anywhere.
nonisolated final class SteelHumanMesh: @unchecked Sendable {
    private static let man = SteelHumanMesh(.man)
    private static let woman = SteelHumanMesh(.woman)

    static func of(_ shape: SteelHumanShape) -> SteelHumanMesh? { shape == .man ? man : woman }

    /// Made ahead and away from the screen: its shader is compiled then, not at the touch that opens Santé.
    static func warm() {
        Task.detached(priority: .utility) { _ = MannequinBody.current }
    }

    /// The catalog's names, in the order the file numbers them from 1.
    nonisolated static let muscles = [
        "abs", "pectorals", "biceps", "glutes", "delts", "triceps", "lats", "calves", "quads", "forearms", "hamstrings", "spine", "traps",
        "adductors", "abductors", "upper back",
    ]

    /// Both bodies have the same points.
    nonisolated static let pointCount = 55_007

    /// A vertex of the file: twelve bytes, laid out as the shader reads them.
    nonisolated static let stride = 12
    /// From the file's steps to metres.
    nonisolated static let step: Float = 0.00003

    let points: any MTLBuffer
    let faces: any MTLBuffer
    let count: Int
    let faceCount: Int
    let pipeline: any MTLRenderPipelineState
    let depth: any MTLDepthStencilState
    let queue: any MTLCommandQueue

    /// Nil without a GPU or without its file: the page then shows its list alone.
    private init?(_ shape: SteelHumanShape) {
        guard let forge = SteelForge.shared, let url = Bundle.main.url(forResource: shape.rawValue, withExtension: "bin"), let data = try? Data(contentsOf: url, options: .alwaysMapped), data.count > 8 else { return nil }
        let head = data.withUnsafeBytes { ($0.loadUnaligned(as: UInt32.self), $0.loadUnaligned(fromByteOffset: 4, as: UInt32.self)) }
        (count, faceCount) = (Int(head.0), Int(head.1))
        let length = count * Self.stride
        guard count == Self.pointCount, data.count == 8 + length + faceCount * 2 else { return nil }
        let made = data.withUnsafeBytes { bytes -> (any MTLBuffer, any MTLBuffer)? in
            guard let base = bytes.baseAddress, let points = forge.device.makeBuffer(bytes: base + 8, length: length),
                  let faces = forge.device.makeBuffer(bytes: base + 8 + length, length: bytes.count - 8 - length) else { return nil }
            return (points, faces)
        }
        let descriptor = MTLRenderPipelineDescriptor(), depth = MTLDepthStencilDescriptor()
        guard let made, let library = try? forge.device.makeLibrary(source: Self.source, options: nil) else { return nil }
        descriptor.vertexFunction = library.makeFunction(name: "humanV")
        descriptor.fragmentFunction = library.makeFunction(name: "humanF")
        descriptor.colorAttachments[0].pixelFormat = .bgra8Unorm
        descriptor.depthAttachmentPixelFormat = .depth32Float
        descriptor.rasterSampleCount = 4
        (depth.depthCompareFunction, depth.isDepthWriteEnabled) = (.less, true)
        guard let pipeline = try? forge.device.makeRenderPipelineState(descriptor: descriptor), let state = forge.device.makeDepthStencilState(descriptor: depth) else { return nil }
        (points, faces, self.pipeline, self.depth, queue) = (made.0, made.1, pipeline, state, forge.queue)
    }

    struct Uniforms {
        var turn: SIMD2<Float>
        var scale: SIMD2<Float>
        var shift: SIMD2<Float>
        var marks: Float = 0
        var padding: Float = 0
    }

    /// The whole body fits, turned any way.
    nonisolated static func uniforms(turned angle: Float, zoom: SteelHumanZoom, size: CGSize) -> Uniforms {
        let wide = Float(size.width / max(1, size.height)), fit = min(1.06, wide * 2.62) * Float(zoom.scale)
        return Uniforms(turn: [cos(angle), sin(angle)], scale: [fit / max(0.01, wide), fit], shift: SIMD2<Float>(zoom.shift))
    }

    /// The muscle seen at a point of the picture.
    func muscle(at touch: CGPoint, in size: CGSize, turned angle: Float, zoom: SteelHumanZoom) -> String? {
        guard let index = point(at: touch, in: size, turned: angle, zoom: zoom) else { return nil }
        let at = UnsafeRawPointer(points.contents()) + index * Self.stride, muscle = at.load(fromByteOffset: 6, as: UInt8.self)
        return muscle == 0 || at.load(fromByteOffset: 7, as: UInt8.self) <= 60 ? nil : Self.muscles[Int(muscle) - 1]
    }

    /// Where a point of the body is, in metres: across to its left, up from its middle, ahead.
    func place(_ index: Int) -> SIMD3<Float> {
        let at = UnsafeRawPointer(points.contents()) + index * Self.stride
        return SIMD3<Float>(Float(at.load(as: Int16.self)), Float(at.load(fromByteOffset: 2, as: Int16.self)), Float(at.load(fromByteOffset: 4, as: Int16.self))) * Self.step
    }

    /// Where a place of the body is seen in the picture, and how near the eye it is: under nothing, it is on the far side.
    nonisolated static func seen(_ place: SIMD3<Float>, in size: CGSize, turned angle: Float, zoom: SteelHumanZoom = .init()) -> (at: CGPoint, near: Float) {
        let uniforms = uniforms(turned: angle, zoom: zoom, size: size), near = place.z * uniforms.turn.x - place.x * uniforms.turn.y
        let across = place.x * uniforms.turn.x + place.z * uniforms.turn.y
        let at = SIMD2(across, place.y) * uniforms.scale / (1 - near / eye) + uniforms.shift
        return (CGPoint(x: Double(at.x + 1) / 2 * size.width, y: Double(1 - at.y) / 2 * size.height), near)
    }

    /// Closer, with these places in the middle.
    nonisolated static func zoom(on places: [SIMD3<Float>], by scale: Double, in size: CGSize, turned angle: Float) -> SteelHumanZoom {
        guard !places.isEmpty, size.width > 0, size.height > 0 else { return .init() }
        var zoom = SteelHumanZoom(scale: scale)
        let middle = seen(places.reduce(.zero, +) / Float(places.count), in: size, turned: angle, zoom: zoom).at
        zoom.shift = [-(middle.x / size.width * 2 - 1), -(1 - middle.y / size.height * 2)]
        return zoom
    }

    /// The body's point seen at a point of the picture: the nearest to the eye among those under the finger.
    func point(at touch: CGPoint, in size: CGSize, turned angle: Float, zoom: SteelHumanZoom = .init()) -> Int? {
        let uniforms = Self.uniforms(turned: angle, zoom: zoom, size: size)
        let aim = SIMD2<Float>(Float(touch.x / size.width) * 2 - 1, 1 - Float(touch.y / size.height) * 2), half = SIMD2<Float>(Float(size.width), Float(size.height)) / 2
        var best: (near: Float, index: Int?) = (-.infinity, nil)
        for index in 0..<count {
            let p = place(index)
            let near = p.z * uniforms.turn.x - p.x * uniforms.turn.y
            guard near > best.near else { continue }
            let across = p.x * uniforms.turn.x + p.z * uniforms.turn.y, w = 1 - near / Self.eye
            let place = SIMD2(across, p.y) * uniforms.scale / w + uniforms.shift
            guard simd_length((place - aim) * half) < 9 else { continue }
            best = (near, index)
        }
        return best.index
    }

    /// What a frame is drawn on before its edges are smoothed; it never leaves the GPU.
    static func texture(_ format: MTLPixelFormat, _ size: CGSize) -> (any MTLTexture)? {
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: format, width: Int(size.width), height: Int(size.height), mipmapped: false)
        (descriptor.textureType, descriptor.sampleCount, descriptor.usage) = (.type2DMultisample, 4, .renderTarget)
        #if targetEnvironment(simulator)
        descriptor.storageMode = .private
        #else
        descriptor.storageMode = .memoryless
        #endif
        return SteelForge.shared?.device.makeTexture(descriptor: descriptor)
    }

    func draw(_ look: SteelHumanLook, turned angle: Float, size: CGSize, on target: (color: any MTLTexture, shown: any MTLTexture, depth: any MTLTexture), in commands: any MTLCommandBuffer) {
        guard look.tints.count == Self.muscles.count + 1 else { return }
        let pass = MTLRenderPassDescriptor()
        (pass.colorAttachments[0].texture, pass.colorAttachments[0].resolveTexture) = (target.color, target.shown)
        (pass.colorAttachments[0].loadAction, pass.colorAttachments[0].storeAction) = (.clear, .multisampleResolve)
        pass.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
        (pass.depthAttachment.texture, pass.depthAttachment.loadAction, pass.depthAttachment.storeAction, pass.depthAttachment.clearDepth) = (target.depth, .clear, .dontCare, 1)
        guard let encoder = commands.makeRenderCommandEncoder(descriptor: pass) else { return }
        var uniforms = Self.uniforms(turned: angle, zoom: look.zoom, size: size)
        // Its place and how far it goes, then its colour. A buffer is never empty.
        let marks = look.marks.prefix(24).flatMap { [SIMD4(place($0.point), $0.reach), SIMD4($0.tint, 1)] } + [.zero]
        uniforms.marks = Float(marks.count / 2)
        encoder.setFragmentBytes(marks, length: MemoryLayout<SIMD4<Float>>.stride * marks.count, index: 0)
        encoder.setFragmentBytes(&uniforms, length: MemoryLayout<Uniforms>.stride, index: 1)
        encoder.setRenderPipelineState(pipeline)
        encoder.setDepthStencilState(depth)
        encoder.setVertexBuffer(points, offset: 0, index: 0)
        encoder.setVertexBytes(&uniforms, length: MemoryLayout<Uniforms>.stride, index: 1)
        encoder.setVertexBytes(look.tints, length: MemoryLayout<SIMD4<Float>>.stride * look.tints.count, index: 2)
        encoder.drawIndexedPrimitives(type: .triangle, indexCount: faceCount, indexType: .uint16, indexBuffer: faces, indexBufferOffset: 0)
        encoder.endEncoding()
    }

    /// The body as a picture, for what leaves the app: a layer of the GPU does not show in one.
    func picture(_ look: SteelHumanLook, turned angle: Float, size: CGSize, scale: CGFloat) -> UIImage? {
        let pixels = CGSize(width: size.width * scale, height: size.height * scale), width = Int(pixels.width), height = Int(pixels.height)
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: width, height: height, mipmapped: false)
        (descriptor.usage, descriptor.storageMode) = (.renderTarget, .shared)
        guard let shown = queue.device.makeTexture(descriptor: descriptor), let color = Self.texture(.bgra8Unorm, pixels), let depth = Self.texture(.depth32Float, pixels), let commands = queue.makeCommandBuffer() else { return nil }
        draw(look, turned: angle, size: size, on: (color, shown, depth), in: commands)
        commands.commit()
        commands.waitUntilCompleted()
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        shown.getBytes(&bytes, bytesPerRow: width * 4, from: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0)
        let layout = CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedFirst.rawValue).union(.byteOrder32Little)
        return bytes.withUnsafeMutableBytes { raw in
            CGContext(data: raw.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: layout.rawValue)?.makeImage()
        }.map { UIImage(cgImage: $0, scale: scale, orientation: .up) }
    }

    /// How far the eye stands, in metres.
    nonisolated static let eye: Float = 5

    private static let source = """
    #include <metal_stdlib>
    using namespace metal;
    struct P { packed_short3 at; uchar muscle, weight; packed_char3 normal; char rest; };
    struct U { float2 turn, scale, shift; float marks, padding; };
    struct V { float4 at [[position]]; float3 normal; float3 tint; float3 place; float weight; };
    static float3 spin(float3 p, float2 t) { return float3(p.x * t.x + p.z * t.y, p.y, p.z * t.x - p.x * t.y); }
    vertex V humanV(uint i [[vertex_id]], const device P *points [[buffer(0)]], constant U &u [[buffer(1)]], constant float4 *tints [[buffer(2)]]) {
      P q = points[i]; float3 a = float3(short3(q.at)) * 0.00003, p = spin(a, u.turn); float w = 1 - p.z / 5.0; V o; o.place = a;
      o.at = float4(p.xy * u.scale + u.shift * w, (0.5 - p.z * 0.45) * w, w);
      o.normal = spin(float3(char3(q.normal)) / 127, u.turn); o.weight = q.weight / 255.0;
      o.tint = mix(tints[0].rgb, tints[q.muscle].rgb, o.weight); return o; }
    // A studio's light: one lamp high on the left, one weak on the right, and the edge catching the room.
    fragment float4 humanF(V in [[stage_in]], constant float4 *marks [[buffer(0)]], constant U &u [[buffer(1)]]) {
      float3 tint = in.tint;
      for (int k = 0; k < int(u.marks); k++) { float4 m = marks[k * 2]; tint = mix(tint, marks[k * 2 + 1].rgb, 1 - smoothstep(m.w * 0.62, m.w, distance(in.place, m.xyz))); }
      float3 n = normalize(in.normal); float key = saturate(dot(n, normalize(float3(-0.45, 0.62, 0.72)))), fill = saturate(dot(n, normalize(float3(0.8, 0.05, 0.45))));
      float3 h = normalize(float3(-0.45, 0.62, 0.72) + float3(0, 0, 1)); float shine = pow(saturate(dot(n, h)), 26.0) * 0.16, rim = pow(1 - saturate(n.z), 3.0) * 0.22;
      return float4(saturate(tint * (0.46 + 0.56 * key + 0.17 * fill) + shine + rim * (0.35 + 0.65 * tint)), 1); }
    """
}

struct SteelHumanSurface: UIViewRepresentable {
    let mesh: SteelHumanMesh?
    let look: SteelHumanLook
    let turntable: SteelTurntable

    func makeUIView(context _: Context) -> SteelHumanLayerView { SteelHumanLayerView() }

    func updateUIView(_ view: SteelHumanLayerView, context _: Context) {
        view.turntable = turntable
        view.mesh = mesh
        view.look = look
    }

    static func dismantleUIView(_ view: SteelHumanLayerView, coordinator _: ()) { view.stop() }
}

/// Drawn when it turned or changed, never otherwise.
final class SteelHumanLayerView: UIView {
    override class var layerClass: AnyClass { CAMetalLayer.self }

    var turntable: SteelTurntable? { didSet { turntable?.onTouch = { [weak self] in self?.wake() } } }
    var mesh: SteelHumanMesh? { didSet { if mesh !== oldValue { wake(isStale: true) } } }
    var look = SteelHumanLook() { didSet { if look != oldValue { wake(isStale: true) } } }

    private var link: CADisplayLink?
    private var last: CFTimeInterval = 0
    private var isStale = true
    /// Frames since anything moved: the clock stops after a few, or it wakes the phone 120 times a second for nothing.
    private var idle = 0
    private var color: (any MTLTexture)?
    private var depth: (any MTLTexture)?
    private var metalLayer: CAMetalLayer? { layer as? CAMetalLayer }

    override init(frame: CGRect) {
        super.init(frame: frame)
        (isOpaque, isUserInteractionEnabled, backgroundColor) = (false, false, .clear)
        metalLayer?.device = SteelForge.shared?.device
        metalLayer?.pixelFormat = .bgra8Unorm
        metalLayer?.isOpaque = false
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) { nil }

    override func layoutSubviews() {
        super.layoutSubviews()
        let scale = traitCollection.displayScale, size = CGSize(width: bounds.width * scale, height: bounds.height * scale)
        guard let metalLayer, metalLayer.drawableSize != size, size.width >= 1, size.height >= 1 else { return }
        metalLayer.contentsScale = scale
        metalLayer.drawableSize = size
        color = SteelHumanMesh.texture(.bgra8Unorm, size)
        depth = SteelHumanMesh.texture(.depth32Float, size)
        wake(isStale: true)
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        window == nil ? stop() : start()
    }

    private func start() {
        guard link == nil else { return }
        (last, isStale) = (0, true)
        let link = CADisplayLink(target: SteelHumanTick(self), selector: #selector(SteelHumanTick.tick))
        link.preferredFrameRateRange = CAFrameRateRange(minimum: 30, maximum: 120, preferred: 120)
        link.add(to: .main, forMode: .common)
        self.link = link
    }

    private func wake(isStale: Bool = false) {
        if isStale { self.isStale = true }
        idle = 0
        guard let link, link.isPaused else { return }
        last = 0
        link.isPaused = false
    }

    func stop() {
        link?.invalidate()
        link = nil
    }

    fileprivate func step(at time: CFTimeInterval) {
        let passed = last == 0 ? 1 / 60 : min(0.1, time - last)
        last = time
        if let angle = turntable?.advance(by: passed) {
            isStale = true
            turntable?.onTurn?(angle)
        }
        guard isStale else {
            idle += 1
            if idle > 10, turntable?.isHeld != true { link?.isPaused = true }
            return
        }
        idle = 0
        draw()
    }

    private func draw() {
        guard let mesh, let color, let depth, let drawable = metalLayer?.nextDrawable(), let commands = mesh.queue.makeCommandBuffer() else { return }
        mesh.draw(look, turned: turntable?.angle ?? 0, size: bounds.size, on: (color, drawable.texture, depth), in: commands)
        commands.present(drawable)
        commands.commit()
        isStale = false
    }
}

/// The display link keeps its target: this one lets the view go.
private final class SteelHumanTick {
    private weak var view: SteelHumanLayerView?
    init(_ view: SteelHumanLayerView) { self.view = view }
    @objc func tick(_ link: CADisplayLink) { view == nil ? link.invalidate() : view?.step(at: link.targetTimestamp) }
}
