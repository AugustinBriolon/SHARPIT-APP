import Metal
import SwiftUI

/// The GPU's side of the track, made once.
nonisolated final class SteelForge: @unchecked Sendable {
    static let shared = SteelForge()

    let device: any MTLDevice
    let queue: any MTLCommandQueue
    let pipeline: any MTLRenderPipelineState

    /// Nil where there is no GPU to ask: the page then shows without its track rather than crash.
    private init?() {
        guard let device = MTLCreateSystemDefaultDevice(),
              let queue = device.makeCommandQueue(),
              let library = try? device.makeLibrary(source: SteelTrackShader.source, options: nil)
        else { return nil }
        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.vertexFunction = library.makeFunction(name: "trackV")
        descriptor.fragmentFunction = library.makeFunction(name: "trackF")
        descriptor.colorAttachments[0].pixelFormat = .bgra8Unorm
        guard let pipeline = try? device.makeRenderPipelineState(descriptor: descriptor) else { return nil }
        self.device = device
        self.queue = queue
        self.pipeline = pipeline
    }
}

/// The track itself: one layer, drawn when something changed and never otherwise.
final class SteelTrackLayerView: UIView {
    override class var layerClass: AnyClass { CAMetalLayer.self }

    struct Pose: Equatable {
        var fold: Double
        /// The top middle of the ring, and the middle of the rail, in this view.
        var crown: CGPoint
        var rail: CGPoint
        var railLength: Double
        var filled: Double
        var bead: Double
        var isDark: Bool
        /// The colours along what is filled, evenly spread over the whole track.
        var tints: [SIMD4<Float>] = []
    }

    private var uniforms = SteelTrackShader.Uniforms()
    private var tints: [SIMD4<Float>] = []
    private var isStale = true
    private let pass = MTLRenderPassDescriptor()
    private var metalLayer: CAMetalLayer? { layer as? CAMetalLayer }

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        isOpaque = false
        backgroundColor = .clear
        metalLayer?.device = SteelForge.shared?.device
        metalLayer?.pixelFormat = .bgra8Unorm
        metalLayer?.isOpaque = false
        pass.colorAttachments[0].loadAction = .clear
        pass.colorAttachments[0].storeAction = .store
        pass.colorAttachments[0].clearColor = MTLClearColor()
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) { nil }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard let metalLayer else { return }
        let scale = traitCollection.displayScale
        metalLayer.contentsScale = scale
        let size = CGSize(width: bounds.width * scale, height: bounds.height * scale)
        if metalLayer.drawableSize != size {
            metalLayer.drawableSize = size
            isStale = true
        }
        if isStale { draw(withViews: true) }
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window != nil { draw(withViews: true) }
    }

    func take(_ pose: Pose) {
        let geometry = SteelTrackGeometry(railLength: pose.railLength)
        var next = uniforms
        next.middle = [
            Float(pose.crown.x + (pose.rail.x - pose.crown.x) * pose.fold),
            Float(pose.crown.y + (pose.rail.y - pose.crown.y) * pose.fold),
        ]
        next.angle = Float(geometry.angle(pose.fold))
        next.length = Float(geometry.length(pose.fold))
        next.fold = Float(pose.fold)
        next.filled = Float(pose.filled)
        next.bead = Float(pose.bead)
        next.isDark = pose.isDark ? 1 : 0
        next.rail = Float(pose.railLength)
        next.tints = Float(pose.tints.count)
        if next != uniforms || pose.tints != tints {
            (uniforms, tints) = (next, pose.tints)
            isStale = true
            // Drawn by the layout alone, once its size is known: drawn here too, a turn of the iPad showed the new
            // ring stretched from the old width.
            setNeedsLayout()
        }
    }

    /// `withViews`: shown in the same transaction as the views around it, for the first and last
    /// frames of a flight.
    func draw(withViews: Bool) {
        guard bounds.width > 0, bounds.height > 0, window != nil,
              let forge = SteelForge.shared, let metalLayer, let drawable = metalLayer.nextDrawable()
        else { return }
        isStale = false
        uniforms.scale = Float(metalLayer.contentsScale)
        uniforms.size = [Float(bounds.width), Float(bounds.height)]
        if metalLayer.presentsWithTransaction != withViews { metalLayer.presentsWithTransaction = withViews }
        pass.colorAttachments[0].texture = drawable.texture
        guard let buffer = forge.queue.makeCommandBuffer(),
              let encoder = buffer.makeRenderCommandEncoder(descriptor: pass)
        else { return }
        encoder.setRenderPipelineState(forge.pipeline)
        encoder.setFragmentBytes(&uniforms, length: MemoryLayout<SteelTrackShader.Uniforms>.stride, index: 0)
        let colours = tints.isEmpty ? [.zero] : tints
        encoder.setFragmentBytes(colours, length: MemoryLayout<SIMD4<Float>>.stride * colours.count, index: 1)
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        encoder.endEncoding()
        if withViews {
            buffer.commit()
            buffer.waitUntilScheduled()
            drawable.present()
        } else {
            buffer.present(drawable)
            buffer.commit()
        }
    }
}

/// The track at rest inside a page.
struct SteelTrackSurface: UIViewRepresentable {
    let pose: SteelTrackLayerView.Pose

    func makeUIView(context _: Context) -> SteelTrackLayerView { SteelTrackLayerView() }

    func updateUIView(_ view: SteelTrackLayerView, context _: Context) {
        view.take(pose)
    }
}
