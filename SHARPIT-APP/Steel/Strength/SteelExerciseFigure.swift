import Metal
import QuartzCore
import RealityKit
import SwiftUI
import UIKit

/// The figure alone on the steel, no tile and no frame: it repeats the movement, and a finger across it
/// turns it round. Still under Reduce Motion and in Low Power Mode, at the movement's hardest point.
struct SteelExerciseFigure: View {
    let key: String
    /// A point of the repetition instead of the movement.
    var hold: Double?
    var from = SIMD3<Float>(0.8, 0.45, 1.6)

    @State private var turntable = SteelTurntable()
    @State private var isOnScreen = true
    @State private var place = UUID()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.steelIsAside) private var isAside

    private var motion: ExerciseMotion? { ExerciseMotionLibrary.file.motions[key] }

    var body: some View {
        if let motion {
            SteelFigureSurface(
                subject: .init(
                    key: key, work: SteelMuscles.work(ofMotion: key),
                    hold: hold ?? (reduceMotion || SharpitPower.shared.isLow ? motion.still ?? 0.5 : nil), isDark: colorScheme == .dark, from: from
                ),
                motion: motion, turntable: turntable,
                // Scrolled away, or under another page's figure, it holds its pose: nobody sees it move.
                isPlaying: isOnScreen && SteelFigureStage.shared.shown.last == place
            )
            .onScrollVisibilityChange(threshold: 0.05) { isOnScreen = $0 }
            .onAppear { SteelFigureStage.shared.shown.append(place) }
            .onDisappear { SteelFigureStage.shared.shown.removeAll { $0 == place } }
            .onChange(of: isAside) { _, isAside in
                SteelFigureStage.shared.shown.removeAll { $0 == place }
                if !isAside { SteelFigureStage.shared.shown.append(place) }
            }
            .contentShape(.rect)
            // Across only: a finger going down is reading the page.
            .simultaneousGesture(DragGesture(minimumDistance: 12).onChanged(turntable.pull).onEnded(turntable.release))
            .accessibilityElement()
            .accessibilityLabel("Démonstration de l’exercice")
            .accessibilityHint("Fais glisser pour tourner autour")
        }
    }
}

extension EnvironmentValues {
    /// In a page put aside while it goes on counting.
    @Entry var steelIsAside = false
}

/// The figures on screen, the last one shown on top.
@Observable
final class SteelFigureStage {
    static let shared = SteelFigureStage()
    var shown: [UUID] = []
}

/// What a surface shows: another subject is another scene.
private struct SteelFigureSubject: Equatable {
    var key: String
    var work: SteelMuscles.Work
    var hold: Double?
    var isDark: Bool
    var from: SIMD3<Float>
}

/// RealityKit's own renderer on a layer of ours. `RealityView` left every second scene blank when one
/// followed another, as the pages of a session do.
private struct SteelFigureSurface: UIViewRepresentable {
    let subject: SteelFigureSubject
    let motion: ExerciseMotion
    let turntable: SteelTurntable
    let isPlaying: Bool

    func makeUIView(context _: Context) -> SteelFigureLayerView { SteelFigureLayerView() }

    func updateUIView(_ view: SteelFigureLayerView, context _: Context) {
        view.turntable = turntable
        view.show(subject, motion)
        view.isPlaying = isPlaying
    }

    static func dismantleUIView(_ view: SteelFigureLayerView, coordinator _: ()) { view.stop() }
}

private final class SteelFigureLayerView: UIView {
    override class var layerClass: AnyClass { CAMetalLayer.self }

    var turntable: SteelTurntable?
    var isPlaying = true { didSet { if isPlaying != oldValue { run() } } }

    private let renderer = try? RealityRenderer()
    private var wanted: (subject: SteelFigureSubject, motion: ExerciseMotion)?
    private var scene: SteelFigureScene?
    private var link: CADisplayLink?
    private var last: CFTimeInterval = 0
    private var elapsed: TimeInterval = 0
    /// Frames still to draw though nothing moves: the first ones load the light the steel reflects.
    private var settling = 0
    private var isDrawing = false

    override init(frame: CGRect) {
        super.init(frame: frame)
        isOpaque = false
        backgroundColor = .clear
        isUserInteractionEnabled = false
        guard let layer = layer as? CAMetalLayer else { return }
        layer.device = MTLCreateSystemDefaultDevice()
        layer.pixelFormat = .bgra8Unorm_srgb
        layer.isOpaque = false
        layer.framebufferOnly = false
        renderer?.cameraSettings.colorBackground = .color(CGColor(red: 0, green: 0, blue: 0, alpha: 0))
        renderer?.cameraSettings.antialiasing = .multisample4X
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) { nil }

    func show(_ subject: SteelFigureSubject, _ motion: ExerciseMotion) {
        guard wanted?.subject != subject else { return }
        wanted = (subject, motion)
        build()
    }

    private func build() {
        guard let renderer, let wanted, bounds.width > 1, bounds.height > 1 else { return }
        let subject = wanted.subject
        let scene = SteelFigureScene(
            wanted.motion, work: subject.work, dark: subject.isDark, hold: subject.hold, wide: bounds.width / bounds.height, from: subject.from
        )
        renderer.entities.removeAll()
        renderer.entities.append(contentsOf: [scene.table, scene.camera] + scene.lights)
        renderer.activeCamera = scene.camera
        self.scene = scene
        turntable?.forget()
        (elapsed, settling) = (0, 8)
        run()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard let layer = layer as? CAMetalLayer else { return }
        // Twice the points: four samples a pixel already clean the edges.
        let scale = min(2, traitCollection.displayScale)
        let size = CGSize(width: bounds.width * scale, height: bounds.height * scale)
        guard layer.drawableSize != size else { return }
        layer.contentsScale = scale
        layer.drawableSize = size
        build()
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        run()
    }

    private func run() {
        guard window != nil, isPlaying || settling > 0, scene != nil else {
            link?.invalidate()
            link = nil
            return
        }
        guard link == nil else { return }
        last = 0
        let link = CADisplayLink(target: SteelFigureTick(self), selector: #selector(SteelFigureTick.tick))
        link.preferredFrameRateRange = CAFrameRateRange(minimum: 30, maximum: 60, preferred: 60)
        link.add(to: .main, forMode: .common)
        self.link = link
    }

    func stop() {
        link?.invalidate()
        link = nil
        renderer?.entities.removeAll()
        scene = nil
    }

    fileprivate func step(at time: CFTimeInterval) {
        guard let scene, let wanted else { return }
        // Come back from a wait, the movement goes on from where it was.
        let passed = last == 0 ? 1 / 60 : min(0.1, time - last)
        last = time
        let angle = turntable?.advance(by: passed)
        if let angle {
            scene.table.orientation = simd_quatf(angle: angle, axis: [0, 1, 0])
            scene.rig.clearView(from: wanted.subject.from, turned: angle)
        }
        if wanted.subject.hold == nil, isPlaying {
            elapsed += passed
            scene.rig.pose(at: elapsed / wanted.motion.duration)
        } else if angle == nil, settling == 0 {
            if !isPlaying { run() }
            return
        }
        draw(passed)
    }

    private func draw(_ passed: TimeInterval) {
        guard !isDrawing, let renderer, let drawable = (layer as? CAMetalLayer)?.nextDrawable(),
              let output = try? RealityRenderer.CameraOutput(.singleProjection(colorTexture: drawable.texture)) else { return }
        settling = max(0, settling - 1)
        isDrawing = true
        do {
            try renderer.updateAndRender(deltaTime: passed, cameraOutput: output) { [weak self] _ in
                drawable.present()
                Task { @MainActor in self?.isDrawing = false }
            }
        } catch {
            isDrawing = false
        }
    }
}

/// The display link keeps its target: this one lets the view go.
private final class SteelFigureTick {
    private weak var view: SteelFigureLayerView?
    init(_ view: SteelFigureLayerView) { self.view = view }
    @objc func tick(_ link: CADisplayLink) { view == nil ? link.invalidate() : view?.step(at: link.targetTimestamp) }
}

/// The figure's own turntable: it follows the finger, then runs on and settles.
final class SteelTurntable {
    private(set) var angle: Float = 0
    private var speed: Float = 0
    private var shown: Float = 0
    private var grabbed: Float?
    private var isAcross: Bool?
    /// Where the finger came down: a drag the page's scroll took over never says it ended.
    private var start: CGPoint?
    var isHeld: Bool { grabbed != nil }
    /// Said at each touch, for a figure whose clock has stopped.
    var onTouch: (() -> Void)?
    /// Said at each new angle, for what is pinned to the figure to follow it.
    var onTurn: ((Float) -> Void)?

    /// A full turn takes about a screen and a half.
    private static let reach: Float = 0.0105
    /// Where it turns by itself, to show a place on its other side.
    private var goal: Float?

    init(facing angle: Float = 0) { self.angle = angle }

    /// Shows this side, the shortest way round.
    func face(_ side: Float) {
        goal = angle + remainder(side - angle, 2 * .pi)
        speed = 0
        onTouch?()
    }

    func pull(_ touch: DragGesture.Value) {
        if start != touch.startLocation { (start, isAcross, grabbed) = (touch.startLocation, nil, nil) }
        if isAcross == nil { isAcross = abs(touch.translation.width) > abs(touch.translation.height) }
        guard isAcross == true else { return }
        goal = nil
        if grabbed == nil { grabbed = angle - Float(touch.translation.width) * Self.reach }
        angle = (grabbed ?? 0) + Float(touch.translation.width) * Self.reach
        speed = 0
        onTouch?()
    }

    func release(_ touch: DragGesture.Value) {
        if isAcross == true { speed = min(9, max(-9, Float(touch.velocity.width) * Self.reach)) }
        (grabbed, isAcross, start) = (nil, nil, nil)
        onTouch?()
    }

    /// Another figure is shown from the front.
    func forget() { (angle, speed, shown, grabbed, goal) = (0, 0, 0, nil, nil) }

    /// The new angle, nil while nothing turned.
    func advance(by time: TimeInterval) -> Float? {
        if let goal {
            angle += (goal - angle) * (1 - exp(-7 * Float(time)))
            if abs(goal - angle) < 0.005 { (angle, self.goal) = (goal, nil) }
        }
        if grabbed == nil, abs(speed) > 0.01 {
            angle += speed * Float(time)
            speed *= exp(-3.2 * Float(time))
        }
        guard angle != shown else { return nil }
        shown = angle
        return angle
    }
}
