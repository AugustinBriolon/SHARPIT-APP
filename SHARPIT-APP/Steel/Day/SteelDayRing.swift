import SwiftUI

/// The day as a loop, from waking up to going to bed. It fills to now once, as the page is first seen; a
/// finger then moves the hour, and the sentence at the heart says it.
struct SteelDayRing<Heart: View>: View {
    let facts: SteelDayFacts
    @Binding var hour: Double
    let heat: SteelDayHeat
    /// Where the finger left from: now, or the end of a day gone by. Nil while it stands there.
    var home: (hour: Double, name: String, symbol: String)?
    /// The day is over: nothing is left to go through, the ring rests closed.
    var isOver = false
    let open: (SteelSession) -> Void
    let comeBack: () -> Void
    @ViewBuilder let heart: Heart

    @State private var isFilled = false
    @State private var isSeen = false
    @GestureState private var isHeld = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Between the frame's top and the ring's middle line.
    private static var top: CGFloat { 27 }
    private static var height: CGFloat { 344 }
    /// How long the ring takes to fill.
    private static var fill: Double { 1.1 }

    var body: some View {
        GeometryReader { proxy in
            let crown = CGPoint(x: proxy.size.width / 2, y: Self.top)
            SteelFilledRing(filled: isFilled ? facts.share(of: hour) : 0, crown: crown, isHeld: isHeld, hasGrip: isFilled && (!isOver || isHeld || home != nil), heat: heat)
            hours(crown: crown)
            if let home {
                Circle().fill(SharpitColor.foreground).frame(width: 7, height: 7).position(SteelTrackGeometry.ringPoint(at: facts.share(of: home.hour), crown: crown)).allowsHitTesting(false).accessibilityHidden(true)
            }
            handle(crown: crown)
            ForEach(facts.sessions.filter { $0.hour != nil }) { session in
                if let start = session.hour { seat(session, at: start, crown: crown) }
            }
            heart
                .frame(width: 252)
                .position(x: proxy.size.width / 2, y: Self.top + SteelTrackGeometry.ringDiameter / 2 - 2)
            if home == nil || isHeld {
                SteelHeatKey().position(x: proxy.size.width / 2, y: Self.top + SteelTrackGeometry.ringDiameter - 12).transition(.opacity).opacity(isFilled ? 1 : 0)
            }
            // In the opening of the ring, where the finger already is.
            if let home, !isHeld {
                Button(action: comeBack) {
                    Label(home.name, systemImage: home.symbol).font(SteelType.font(14, weight: .semibold)).lineLimit(1)
                        .padding(.horizontal, 14).frame(minHeight: 34).steelGlass(in: .capsule).contentShape(.capsule.inset(by: -6))
                }
                .buttonStyle(.plain)
                .dynamicTypeSize(...DynamicTypeSize.xLarge)
                .position(x: proxy.size.width / 2, y: Self.top + SteelTrackGeometry.ringDiameter - 12)
                .transition(.scale(scale: 0.7).combined(with: .opacity))
            }
        }
        .animation(SharpitMotion.gated(.snappy(duration: 0.28)), value: home == nil || isHeld)
        .frame(height: Self.height)
        .steelSeen { isSeen = true }
        .onChange(of: isSeen && !facts.isWaitingForData, initial: true) { _, isReady in
            withAnimation(isReady && !reduceMotion ? .smooth(duration: Self.fill) : nil) { isFilled = isReady }
        }
    }

    /// The hours inside the ring, the quarters of the day written.
    private func hours(crown: CGPoint) -> some View {
        let center = CGPoint(x: crown.x, y: crown.y + SteelTrackGeometry.ringDiameter / 2)
        func inside(_ hour: Double, by depth: CGFloat) -> CGPoint {
            let point = SteelTrackGeometry.ringPoint(at: facts.share(of: hour), crown: crown), reach = 1 - depth / (SteelTrackGeometry.ringDiameter / 2)
            return CGPoint(x: center.x + (point.x - center.x) * reach, y: center.y + (point.y - center.y) * reach)
        }
        return ForEach(Int(facts.hours.lowerBound.rounded(.up))...Int(facts.hours.upperBound.rounded(.down)), id: \.self) { hour in
            if hour.isMultiple(of: 3) {
                Text(verbatim: "\(hour % 24)").font(SteelType.fixed(11, weight: .medium)).foregroundStyle(SharpitColor.slate).position(inside(Double(hour), by: 24))
            } else {
                Circle().fill(SharpitColor.slate.opacity(0.35)).frame(width: 2.5, height: 2.5).position(inside(Double(hour), by: 22))
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func seat(_ session: SteelSession, at start: Double, crown: CGPoint) -> some View {
        let share = facts.share(of: start)
        return Button { open(session) } label: {
            SteelSeat(look: session.look).frame(width: 48, height: 48).contentShape(.circle)
        }
        .buttonStyle(.plain)
        .scaleEffect(isFilled ? 1 : 0.2)
        .opacity(isFilled ? 1 : 0)
        // Each lands as the ring reaches it.
        .animation(reduceMotion ? nil : .spring(duration: 0.45, bounce: 0.35).delay(share * Self.fill * 0.75), value: isFilled)
        .position(SteelTrackGeometry.ringPoint(at: share, crown: crown))
        .accessibilityLabel(session.name)
        .accessibilityValue(SteelWords.clock(start))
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
            .gesture(DragGesture(minimumDistance: 0).updating($isHeld) { _, isHeld, _ in isHeld = true }.onChanged { touch in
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

/// The ring and what the finger holds of it, one number drawing both.
private struct SteelFilledRing: View, Animatable {
    var filled: Double
    let crown: CGPoint
    let isHeld: Bool
    let hasGrip: Bool
    let heat: SteelDayHeat
    @Environment(\.colorScheme) private var colorScheme

    var animatableData: Double {
        get { filled }
        set { filled = newValue }
    }

    var body: some View {
        SteelTrackSurface(pose: .init(fold: 0, crown: crown, rail: .zero, railLength: 331, filled: filled, bead: 0, isDark: colorScheme == .dark, tints: heat.tints(isDark: colorScheme == .dark)))
        SteelGrip(isHeld: isHeld).opacity(hasGrip ? 1 : 0).position(SteelTrackGeometry.ringPoint(at: filled, crown: crown))
    }
}
