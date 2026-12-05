import SwiftUI

/// The cold launch's loading screen (`LaunchCurtain`): the app icon's mark, drawn from the first
/// frame exactly where the system launch screen put it (`LaunchMark`, screen centre), breathing
/// while Résumé is read. Given the curtain, it leaves when that lifts: the backdrop fades and the
/// mark grows a touch as it fades — or, onto the welcome, flies to that screen's own mark.
struct SharpitLaunchSplash: View {
    var curtain: LaunchCurtain?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// How the mark is leaving, once the curtain has lifted. State rather than a transition: a
    /// transition is fixed when the mark is inserted, before the welcome has said where it lands.
    @State private var markExit: MarkExit?

    /// `landed`: the mark sits over its landing and fades as the backdrop does, so the real avatar shows through.
    private enum MarkExit { case flying, landed, fading, gone }
    /// The backdrop covers the screen under the splash until the mark has landed.
    @State private var isBackdropUp = true

    private static let markSize: CGFloat = 52
    /// The curtain's own lift (`SharpitApp`): the mark fades in step with the backdrop.
    private static let fadeOut = Animation.spring(response: 0.35, dampingFraction: 1)

    var body: some View {
        ZStack {
            if isBackdropUp {
                ZStack {
                    SharpitCanvasBackground()
                    // The welcome's and the sheets' wash: the launch opens on the app's own page.
                    LinearGradient(colors: [CliniqueWash.good.color, SharpitColor.card], startPoint: .top, endPoint: .bottom)
                        .frame(height: 360)
                        .frame(maxHeight: .infinity, alignment: .top)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Chargement")
                .transition(.opacity)
            }
            if markExit != .gone {
                Self.mark
                    // Stopped only once landed: switched off mid-flight, it left a pale copy at the centre.
                    .symbolEffect(.breathe, isActive: !reduceMotion && !SharpitPower.shared.isLow && (markExit == nil || markExit == .flying))
                    .modifier(LaunchMarkFlight(progress: hasLanded ? 1 : 0, landing: curtain?.markLanding))
                    .scaleEffect(markExit == .fading ? 1.08 : 1)
                    .opacity(markExit == .fading || markExit == .landed ? 0 : 1)
                    .accessibilityHidden(true)
                    .allowsHitTesting(false)
                    .zIndex(1)
            }
        }
        // The screen's centre, not the safe area's: the launch screen's image sits there.
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .ignoresSafeArea()
        .onChange(of: curtain?.isUp) { _, isUp in
            if isUp == false { dismissMark() }
        }
    }

    private var hasLanded: Bool { markExit == .flying || markExit == .landed }

    private func dismissMark() {
        guard !reduceMotion else {
            curtain?.finishHandOver()
            isBackdropUp = false
            markExit = .gone
            return
        }
        guard curtain?.markLanding != nil else {
            curtain?.finishHandOver()
            withAnimation(Self.fadeOut) {
                isBackdropUp = false
                markExit = .fading
            } completion: {
                markExit = .gone
            }
            return
        }
        // The backdrop holds over the screen for the whole flight: the screen under it is never seen
        // through the mark, then the two fade into each other.
        withAnimation(LaunchMarkFlight.animation) {
            markExit = .flying
        } completion: {
            curtain?.finishHandOver()
            withAnimation(.easeOut(duration: 0.2)) {
                isBackdropUp = false
                markExit = .landed
            } completion: {
                markExit = .gone
            }
        }
    }

    /// Also rendered into the `LaunchMark` asset, so the system launch screen draws the same pixels.
    static var mark: some View {
        Image(systemName: "circle.hexagonpath.fill")
            .font(.system(size: markSize, weight: .regular))
            .foregroundStyle(SharpitColor.brandMarkGradient)
    }
}

/// The splash's mark leaving for the welcome's own: it shrinks to that frame as it travels, so
/// the launch and the welcome show one mark, not two.
struct LaunchMarkFlight: ViewModifier, Animatable {
    /// The app stalls briefly after the lift (about 0.2 s on a Debug launch): the mark waits it out,
    /// or it freezes on departure and jumps.
    static let delay: TimeInterval = 0.3
    static let travel: TimeInterval = 0.55
    static let duration = delay + travel

    /// Fast then slow (the athlete's call): it leaves at once and settles onto the landing.
    static var animation: Animation { .timingCurve(0.23, 1, 0.32, 1, duration: travel).delay(delay) }

    /// 0 where the splash drew it, 1 on the landing.
    var progress: CGFloat
    /// In global coordinates; nil keeps the mark where it stands.
    let landing: CGRect?

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    nonisolated struct Pose: Equatable {
        var scale: CGFloat
        var offset: CGSize
    }

    /// The mark `progress` of the way (0…1) from `start` to `landing`, both in one space.
    nonisolated static func pose(at progress: CGFloat, from start: CGRect, to landing: CGRect) -> Pose {
        let endScale = start.height > 0 ? landing.height / start.height : 1
        return Pose(
            scale: 1 + (endScale - 1) * progress,
            // A straight line: the animation's ease-in-out is the only easing.
            offset: CGSize(
                width: (landing.midX - start.midX) * progress,
                height: (landing.midY - start.midY) * progress
            )
        )
    }

    func body(content: Content) -> some View {
        content.visualEffect { [progress, landing] view, proxy in
            let start = proxy.frame(in: .global)
            let pose = LaunchMarkFlight.pose(at: progress, from: start, to: landing ?? start)
            return view.scaleEffect(pose.scale).offset(pose.offset)
        }
        // `progress` is already this frame's value: animated again, the effect trails behind it.
        .transaction { $0.animation = nil }
    }
}

extension View {
    /// Marks the welcome's mark as where the splash's lands when the cold launch opens on it.
    func launchMarkLanding() -> some View {
        modifier(LaunchMarkLandingReport())
    }
}

private struct LaunchMarkLandingReport: ViewModifier {
    @Environment(LaunchCurtain.self) private var curtain: LaunchCurtain?

    func body(content: Content) -> some View {
        content.onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frame in
            // Only the launch reads it: once lifted, a scroll or a rotation is nobody's business.
            guard let curtain, curtain.isUp else { return }
            curtain.markLanding = frame
        }
    }
}

#Preview {
    SharpitLaunchSplash()
}
