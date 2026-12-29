import SwiftUI

/// SharpIt's mark and the source's: they turn round each other while a link is made, stand on either side of
/// a lock once the provider said yes, and leave the source alone with its check when it is linked.
struct SteelLinkMarks: View {
    let source: ManagedSource
    let stage: SteelLinkStage

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        // What moves on its own rests under Reduce Motion and in Low Power Mode: the marks stand side by side.
        let isTurning = (stage == .opening || stage == .authorizing) && !reduceMotion && !SharpitPower.shared.isLow
        TimelineView(.animation(paused: !isTurning)) { time in
            SteelLinkPlaces(
                source: source, angle: SteelLinkOrbit.angle(at: time.date), turning: isTurning ? 1 : 0,
                alone: stage == .linked ? 1 : 0, sign: sign
            )
        }
        .animation(SharpitMotion.gated(.smooth(duration: 0.55)), value: stage)
        .frame(maxWidth: .infinity)
        .frame(height: 132)
        .dynamicTypeSize(.large)
        .accessibilityHidden(true)
    }

    /// What stands between the two marks.
    private var sign: String {
        switch stage {
        case .checking: "lock.fill"
        case .failed: "xmark"
        case .ready, .opening, .authorizing, .linked: "link"
        }
    }
}

/// Where a mark stands on the turn: seen a little from above, so the one in front is larger and lower.
nonisolated enum SteelLinkOrbit {
    /// Seconds for one turn.
    static let period = 2.6

    struct Place: Equatable {
        var x: Double
        var y: Double
        var scale: Double
    }

    static func angle(at date: Date) -> Double {
        date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: period) / period * 2 * .pi
    }

    static func place(at angle: Double) -> Place {
        Place(x: 34 * cos(angle), y: 22 * sin(angle), scale: 0.86 + 0.2 * sin(angle))
    }

    static func between(_ from: Place, _ to: Place, _ share: Double) -> Place {
        Place(x: from.x + (to.x - from.x) * share, y: from.y + (to.y - from.y) * share, scale: from.scale + (to.scale - from.scale) * share)
    }
}

private struct SteelLinkPlaces: View, Animatable {
    let source: ManagedSource
    let angle: Double
    /// 1 on the turn, 0 side by side.
    var turning: Double
    /// 1 once the source stands alone, linked.
    var alone: Double
    let sign: String

    var animatableData: AnimatablePair<Double, Double> {
        get { .init(turning, alone) }
        set { (turning, alone) = (newValue.first, newValue.second) }
    }

    private static let side: CGFloat = 60

    var body: some View {
        let ours = place(angle + .pi, standing: -56), theirs = place(angle, standing: 56)
        ZStack {
            thread.opacity((1 - turning) * (1 - alone))
            mark.modifier(SteelLinkPlaced(place: ours)).opacity(1 - alone)
                .zIndex(ours.scale)
            ProviderLogo(provider: source.logo, size: Self.side)
                .overlay(alignment: .bottomTrailing) { check }
                .modifier(SteelLinkPlaced(place: SteelLinkOrbit.between(theirs, .init(x: 0, y: 0, scale: 1.2), alone)))
                .zIndex(theirs.scale + 0.001)
        }
    }

    private func place(_ angle: Double, standing x: Double) -> SteelLinkOrbit.Place {
        SteelLinkOrbit.between(.init(x: x, y: 0, scale: 1), SteelLinkOrbit.place(at: angle), turning)
    }

    private var mark: some View {
        SharpitLaunchSplash.mark.scaleEffect(0.72)
            .frame(width: Self.side, height: Self.side)
            .background(SharpitColor.card, in: tile)
            .overlay { tile.strokeBorder(SharpitColor.divider, lineWidth: 0.5) }
    }

    /// The corner iOS draws on an app icon, as `ProviderLogo`'s.
    private var tile: RoundedRectangle { RoundedRectangle(cornerRadius: Self.side * 0.2237, style: .continuous) }

    private var thread: some View {
        HStack(spacing: 5) {
            dot
            Image(systemName: sign).font(.system(size: 12, weight: .semibold)).foregroundStyle(SharpitColor.slate).frame(width: 18)
            dot
        }
    }

    private var dot: some View { Circle().fill(SharpitColor.slate.opacity(0.5)).frame(width: 4, height: 4) }

    private var check: some View {
        SteelLinkBadge(symbol: "checkmark", color: SharpitColor.statusGoodMark, size: 24)
            .scaleEffect(alone).opacity(alone)
    }
}

private struct SteelLinkPlaced: ViewModifier {
    let place: SteelLinkOrbit.Place
    func body(content: Content) -> some View { content.scaleEffect(place.scale).offset(x: place.x, y: place.y) }
}
