import SwiftUI

extension AnyTransition {
    /// One step of a page leaves before the next one comes, so their words never cross.
    static var steelTurn: AnyTransition {
        .asymmetric(insertion: .opacity.animation(.easeOut(duration: 0.25).delay(0.12)), removal: .opacity.animation(.easeOut(duration: 0.12)))
    }
}

extension View {
    /// A drawing traced once, the first time it is seen: a line from its beginning, a year from its top.
    func steelTraced(_ axis: Axis = .horizontal, duration: Double = 0.9) -> some View { modifier(SteelTraced(axis: axis, duration: duration)) }

    /// A row coming up from under the bar: a little smaller and paler until it is in.
    func steelRises() -> some View {
        scrollTransition(.interactive(timingCurve: .easeOut), axis: .vertical) { row, phase in
            let below = max(0, phase.value)
            return row.scaleEffect(1 - 0.06 * below, anchor: .top).opacity(1 - 0.7 * below).offset(y: 18 * below)
        }
    }

    /// Runs `seen` the first time the view comes on screen.
    func steelSeen(_ seen: @escaping () -> Void) -> some View { modifier(SteelSeen(seen: seen)) }
}

private struct SteelSeen: ViewModifier {
    let seen: () -> Void
    @State private var isDone = false
    @Environment(LaunchCurtain.self) private var launchCurtain: LaunchCurtain?

    @State private var isVisible = false

    func body(content: Content) -> some View {
        content
            .onScrollVisibilityChange(threshold: 0.25) { isVisible = $0 }
            // Under the launch picture nothing would be seen of it.
            .onChange(of: isVisible && launchCurtain?.isHandedOver ?? true, initial: true) { _, isSeen in
                guard isSeen, !isDone else { return }
                isDone = true
                seen()
            }
    }
}

/// How much of a drawing shows, with the room its glow needs around it. A plain rectangle: a mask would be drawn apart for as
/// long as the drawing stands.
private nonisolated struct SteelReach: Shape {
    var share: Double
    let axis: Axis
    var animatableData: Double { get { share } set { share = newValue } }

    func path(in rect: CGRect) -> Path {
        let all = rect.insetBy(dx: -GraphicsContext.glowRoom, dy: -GraphicsContext.glowRoom)
        return Path(CGRect(x: all.minX, y: all.minY, width: all.width * (axis == .horizontal ? share : 1), height: all.height * (axis == .vertical ? share : 1)))
    }
}

private struct SteelTraced: ViewModifier {
    let axis: Axis
    let duration: Double
    @State private var share = 0.0
    @Environment(\.steelIsTurned) private var isTurned
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .clipShape(SteelReach(share: isTurned ? 1 : share, axis: axis))
            .steelSeen { withAnimation(reduceMotion ? nil : .smooth(duration: duration)) { self.share = 1 } }
    }
}
