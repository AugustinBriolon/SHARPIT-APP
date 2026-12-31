import SwiftUI

/// What the athlete says of a session, on one line: the face chosen for each question, or a plus. Held or
/// touched, a seat opens its faces in an arc; the finger slides along them and the one it leaves is the answer.
struct SteelFeltLine: View {
    nonisolated enum Ask: Hashable, Sendable {
        case effort, feeling
        /// How the changes between sports went, for a chain only.
        case transitions

        var name: String {
            switch self {
            case .effort: String(localized: "Effort")
            case .feeling: String(localized: "Sensations")
            case .transitions: String(localized: "Transitions")
            }
        }

        @MainActor var faces: [SteelFace] {
            switch self {
            case .effort: .efforts
            case .feeling: .feelings
            case .transitions: .transitions
            }
        }
    }

    /// What is asked, and the face chosen for each; three seats stand over their words, two beside them.
    let asks: [(ask: Ask, chosen: Int?)]
    let answer: (Ask, Int) -> Void

    @State private var open: Ask?
    /// The face under the finger.
    @State private var aimed: Int?
    @State private var start: CGPoint?
    @State private var size = CGSize(width: 354, height: SteelFeltArc.seat)
    /// Too near the top of the screen, the arc hangs under the line.
    @State private var hangs = false

    @Environment(\.dynamicTypeSize) private var typeSize
    /// Three seats, or words too large to stand beside theirs.
    private var isStacked: Bool { asks.count > 2 || typeSize.isAccessibilitySize }
    private var arc: SteelFeltArc { SteelFeltArc(width: size.width, hangs: hangs, asks: asks.map(\.ask), isStacked: isStacked, foot: size.height) }

    var body: some View {
        HStack(alignment: isStacked ? .top : .center, spacing: SteelFeltArc.gap) {
            ForEach(asks, id: \.ask) { seat($0.ask) }
        }
        .frame(height: isStacked ? nil : SteelFeltArc.seat)
        .contentShape(.rect)
        .onGeometryChange(for: CGSize.self) { $0.size } action: { size = $0 }
        .onGeometryChange(for: Bool.self) { $0.frame(in: .global).minY < 250 } action: { if open == nil { hangs = $0 } }
        .onTapGesture { touch in show(arc.ask(at: touch.x)) }
        .gesture(SteelHoldAndSlide(isEnabled: open == nil) { phase in
            switch phase {
            case .began(let touch): start = touch; show(arc.ask(at: touch.x))
            case .moved(let touch): slide(to: touch)
            case .ended: leave()
            case .cancelled: close()
            }
        })
        .overlay(alignment: .topLeading) { if let open { faces(of: open) } }
    }

    private func chosen(_ ask: Ask) -> Int? { asks.first { $0.ask == ask }?.chosen }

    private func seat(_ ask: Ask) -> some View {
        let chosen = chosen(ask)
        let layout = isStacked ? AnyLayout(VStackLayout(spacing: SharpitSpacing.xs)) : AnyLayout(HStackLayout(spacing: SharpitSpacing.sm))
        return layout {
            ZStack {
                Circle().fill(SteelShareBar.track)
                if let chosen {
                    Text(verbatim: ask.faces[chosen].emoji).font(.system(size: 27)).id(chosen).transition(.scale(scale: 0.4).combined(with: .opacity))
                } else {
                    Image(systemName: "plus").font(.system(size: 16, weight: .semibold)).foregroundStyle(SharpitColor.slate)
                }
            }
            .frame(width: SteelFeltArc.seat, height: SteelFeltArc.seat)
            .opacity(open == ask ? 0.35 : 1)
            VStack(alignment: isStacked ? .center : .leading, spacing: 1) {
                Text(ask.name).font(SteelType.font(14, relativeTo: .footnote)).foregroundStyle(SharpitColor.slate)
                Text(chosen.map { ask.faces[$0].name } ?? String(localized: "À noter")).font(SteelType.row).contentTransition(.opacity)
            }
            .lineLimit(1).minimumScaleFactor(isStacked ? 0.45 : 0.7)
            if !isStacked { Spacer(minLength: 0) }
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(ask.name)
        .accessibilityValue(chosen.map { ask.faces[$0].name } ?? String(localized: "pas de réponse"))
        .accessibilityAdjustableAction { direction in
            let next = min(ask.faces.count - 1, max(0, (chosen ?? ask.faces.count / 2) + (direction == .increment ? 1 : -1)))
            if next != chosen { answer(ask, next) }
        }
    }

    // MARK: - The arc

    private func faces(of ask: Ask) -> some View {
        ZStack(alignment: .topLeading) {
            // Touched anywhere else, it closes; a drag there still scrolls the page.
            Color.clear.frame(width: 1_200, height: 3_000).contentShape(.rect).onTapGesture(perform: close).position(x: size.width / 2, y: 0)
            // The figures step back: read through, they and the faces blurred each other.
            Rectangle().fill(SharpitElevatedColor.groupedCanvas.opacity(0.94)).frame(width: size.width + 80, height: arc.reach.height + 10).blur(radius: 16)
                .offset(x: -40, y: arc.reach.minY - 10).allowsHitTesting(false)
            SteelFeltFaces(faces: ask.faces, chosen: chosen(ask), aimed: aimed, arc: arc, from: arc.seat(of: ask))
            // Opened by a touch, it is slid along the same way.
            Color.clear.frame(width: size.width, height: arc.reach.height).contentShape(.rect)
                .gesture(DragGesture(minimumDistance: 0, coordinateSpace: .named(Self.space)).onChanged { aim($0.location) }.onEnded { _ in leave() })
                .offset(y: arc.reach.minY)
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .coordinateSpace(.named(Self.space))
        .transition(.opacity)
        .accessibilityHidden(true)
    }

    private static let space = "felt"

    private func show(_ ask: Ask) {
        SharpitHaptics.prepare()
        withAnimation(.easeOut(duration: 0.15)) { (open, aimed) = (ask, nil) }
    }

    /// A finger still on the seat has asked for nothing yet.
    private func slide(to touch: CGPoint) {
        guard aimed != nil || start.map({ hypot(touch.x - $0.x, touch.y - $0.y) > 14 }) == true else { return }
        aim(touch)
    }

    private func aim(_ touch: CGPoint) {
        let next = arc.face(at: touch)
        guard next != aimed else { return }
        if next != nil { SharpitHaptics.play(.notch(major: false)) }
        withAnimation(.snappy(duration: 0.2)) { aimed = next }
    }

    private func leave() {
        // Let go where it was held, the arc waits for a second touch. The face already chosen is answered too: that is how one that
        // could not be saved is sent again, and the stores drop an answer they already hold.
        guard let open, let aimed else { return start = nil }
        withAnimation(SharpitMotion.gated(.snappy(duration: 0.3))) { answer(open, aimed) }
        close()
    }

    private func close() { withAnimation(.easeOut(duration: 0.2)) { (open, aimed, start) = (nil, nil, nil) } }
}

/// Where the faces stand around their line.
nonisolated struct SteelFeltArc: Equatable {
    var width: CGFloat
    var hangs = false
    /// The questions side by side, each on its own part of the line.
    var asks: [SteelFeltLine.Ask] = [.effort, .feeling]
    /// The seats stand over their words, in the middle of their part.
    var isStacked = false
    /// Where the line ends: the arc hangs from there.
    var foot = SteelFeltArc.seat

    static let seat: CGFloat = 46
    static let gap: CGFloat = 12
    static let count = 5

    /// The middle of a face, from the line's own corner.
    func place(_ index: Int) -> CGPoint {
        let step = width / CGFloat(Self.count), away = (CGFloat(index) - 2) / 2
        let rise = 62 + 26 * (1 - away * away)
        return CGPoint(x: step * (CGFloat(index) + 0.5), y: hangs ? foot + rise : -rise)
    }

    func seat(of ask: SteelFeltLine.Ask) -> CGPoint {
        let part = (width + Self.gap) / CGFloat(asks.count), start = CGFloat(asks.firstIndex(of: ask) ?? 0) * part
        return CGPoint(x: start + (isStacked ? (part - Self.gap) / 2 : Self.seat / 2), y: Self.seat / 2)
    }

    func ask(at x: CGFloat) -> SteelFeltLine.Ask { asks[min(asks.count - 1, max(0, Int(x / width * CGFloat(asks.count))))] }

    /// All around the arc, where a finger still points at a face.
    var reach: CGRect { hangs ? CGRect(x: 0, y: foot, width: width, height: 150) : CGRect(x: 0, y: -150, width: width, height: 150) }

    /// The face a finger points at; nil once it has gone away, to answer nothing.
    func face(at touch: CGPoint) -> Int? {
        let near = reach.insetBy(dx: -40, dy: -70)
        guard near.contains(touch) else { return nil }
        return min(Self.count - 1, max(0, Int(touch.x / width * CGFloat(Self.count))))
    }
}

/// The faces, out of the seat they came from.
private struct SteelFeltFaces: View {
    let faces: [SteelFace]
    let chosen: Int?
    let aimed: Int?
    let arc: SteelFeltArc
    let from: CGPoint
    @State private var isOut = false

    var body: some View {
        ZStack(alignment: .topLeading) {
            ForEach(faces.indices, id: \.self) { index in
                let isAimed = index == aimed, place = arc.place(index)
                Text(verbatim: faces[index].emoji).font(.system(size: 34))
                    .frame(width: 54, height: 54)
                    .background { if index == chosen { Circle().strokeBorder(SharpitColor.foreground, lineWidth: 2) } }
                    .glassEffect(.regular, in: .circle)
                    .scaleEffect(isOut ? (isAimed ? 1.5 : aimed == nil ? 1 : 0.86) : 0.3)
                    .opacity(isOut ? 1 : 0)
                    .position(x: isOut ? place.x : from.x, y: isOut ? place.y - (isAimed ? 16 : 0) : from.y)
                    .zIndex(isAimed ? 1 : 0)
                    .animation(SharpitMotion.gated(.spring(duration: 0.34, bounce: 0.28).delay(Double(index) * 0.018)), value: isOut)
            }
            if let aimed {
                Text(faces[aimed].name).font(SteelType.font(16, weight: .semibold)).fixedSize()
                    .padding(.horizontal, 14).frame(height: 34).glassEffect(.regular, in: .capsule)
                    .position(x: min(arc.width - 62, max(62, arc.place(aimed).x)), y: arc.place(aimed).y - 80)
                    .contentTransition(.opacity).transition(.opacity).zIndex(2)
            }
        }
        .onAppear { isOut = true }
        .allowsHitTesting(false)
    }
}

/// A finger that stays, then slides: held a moment, it takes the touch from the page's scroll.
private struct SteelHoldAndSlide: UIGestureRecognizerRepresentable {
    enum Phase { case began(CGPoint), moved(CGPoint), ended, cancelled }

    let isEnabled: Bool
    let act: (Phase) -> Void

    func makeUIGestureRecognizer(context _: Context) -> UILongPressGestureRecognizer {
        let hold = UILongPressGestureRecognizer()
        hold.minimumPressDuration = 0.16
        return hold
    }

    func handleUIGestureRecognizerAction(_ recognizer: UILongPressGestureRecognizer, context: Context) {
        let touch = context.converter.localLocation
        switch recognizer.state {
        case .began: if isEnabled { act(.began(touch)) } else { recognizer.state = .cancelled }
        case .changed: act(.moved(touch))
        case .ended: act(.ended)
        case .cancelled, .failed: act(.cancelled)
        default: break
        }
    }
}
