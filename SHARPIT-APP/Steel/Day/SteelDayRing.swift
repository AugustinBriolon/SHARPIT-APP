import SwiftUI

/// The day as a loop of milled steel, from waking up to going to bed. The bead is now; a finger
/// moves it, and the sentence at the heart says that hour.
struct SteelDayRing<Heart: View>: View {
    let facts: SteelDayFacts
    @Binding var hour: Double
    let fold: SteelFold
    let open: (SteelSession) -> Void
    @ViewBuilder let heart: Heart

    @Environment(\.colorScheme) private var colorScheme

    /// Between the frame's top and the ring's middle line.
    private static var top: CGFloat { 27 }
    private static var height: CGFloat { 344 }

    var body: some View {
        GeometryReader { proxy in
            let crown = CGPoint(x: proxy.size.width / 2, y: Self.top)
            SteelTrackSurface(pose: .init(
                fold: 0, crown: crown, rail: .zero, railLength: 331,
                filled: facts.isWaitingForData ? 0 : facts.share(of: hour),
                bead: facts.isWaitingForData ? 0 : 1, isDark: colorScheme == .dark
            ))
            // The balls live on the ring only at rest: in flight the track carries them.
            .opacity(fold.isFlying ? 0 : 1)
            handle(crown: crown)
            ForEach(facts.sessions.filter { $0.hour != nil }) { session in
                if let start = session.hour {
                    Button { open(session) } label: {
                        SteelSeat(look: session.look).steelHome(.ball, of: session.id, in: .day, size: SteelSeat.diameter)
                            .frame(width: 48, height: 48).contentShape(.circle)
                    }
                    .buttonStyle(.plain)
                    .position(SteelTrackGeometry.ringPoint(at: facts.share(of: start), crown: crown))
                    .opacity(fold.isFlying ? 0 : 1)
                    .accessibilityLabel(session.name)
                    .accessibilityValue(SteelWords.clock(start))
                }
            }
            heart
                .frame(width: 252)
                .position(x: proxy.size.width / 2, y: Self.top + SteelTrackGeometry.ringDiameter / 2 - 2)
        }
        .frame(height: Self.height)
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frame in
            fold.crown = CGPoint(x: frame.midX, y: frame.minY + Self.top)
        }
        .onChange(of: facts.share(of: hour), initial: true) { _, share in fold.dayFilled = share }
    }

    private func handle(crown: CGPoint) -> some View {
        let ring = Path { path in
            for step in 0...60 {
                let point = SteelTrackGeometry.ringPoint(at: Double(step) / 60, crown: crown)
                step == 0 ? path.move(to: point) : path.addLine(to: point)
            }
        }
        return Color.clear
            .contentShape(ring.strokedPath(StrokeStyle(lineWidth: 44)))
            // From the first point touched: any wait and the page's own scroll takes the finger.
            .gesture(DragGesture(minimumDistance: 0).onChanged { touch in
                move(to: facts.hour(atShare: SteelTrackGeometry.ringShare(at: touch.location, crown: crown)))
            })
            .allowsHitTesting(!facts.isWaitingForData)
            .accessibilityElement()
            .accessibilityLabel("Ta journée")
            .accessibilityValue(SteelWords.clock(hour))
            .accessibilityAdjustableAction { direction in move(to: hour + (direction == .increment ? 1 : -1)) }
    }

    private func move(to wanted: Double) {
        let next = min(facts.hours.upperBound, max(facts.hours.lowerBound, wanted))
        // Felt at each hour passed.
        if Int(next) != Int(hour) { SharpitHaptics.play(.notch(major: false)) }
        hour = next
    }
}
