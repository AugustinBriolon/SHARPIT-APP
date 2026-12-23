import SwiftUI

/// The bar: the body on the left, the three times in the middle, the coach on the right. A finger on
/// the times bends the track under it.
struct SteelTimeBar: View {
    enum Time: CaseIterable { case day, week, season

        var name: String {
            switch self {
            case .day: String(localized: "Jour")
            case .week: String(localized: "Semaine")
            case .season: String(localized: "Saison")
            }
        }
    }

    let fold: SteelFold
    /// What the body and the coach grow out of.
    let doors: Namespace.ID
    let unread: Int
    let pick: (Time) -> Void
    let openBody: () -> Void
    let openCoach: () -> Void

    private static let width: CGFloat = 222
    private static let inset: CGFloat = 4
    /// From one time to the next.
    static let step: CGFloat = (width - 2 * inset) / 3

    var body: some View {
        GlassEffectContainer(spacing: 10) {
            HStack(spacing: 10) {
                round(String(localized: "Ton corps"), action: openBody) {
                    Image(.steelKnotMark).renderingMode(.template).resizable().frame(width: 44, height: 44)
                }
                .matchedTransitionSource(id: "body", in: doors)
                times
                round(String(localized: "Coach"), action: openCoach) {
                    Image(systemName: "bubble").font(.system(size: 21))
                }
                .matchedTransitionSource(id: "coach", in: doors)
                .overlay(alignment: .topTrailing) {
                    if unread > 0 {
                        Circle().fill(SteelInk.copper.color).frame(width: 11, height: 11).offset(x: -6, y: 6).accessibilityLabel("\(unread) messages")
                    }
                }
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xLarge) // one line at the foot of the screen, as the system's own bar
        .accessibilityElement(children: .contain)
    }

    private func round(_ name: String, action: @escaping () -> Void, @ViewBuilder label: () -> some View) -> some View {
        Button(action: action) { label().frame(width: 60, height: 60).contentShape(.circle) }
            .buttonStyle(.plain)
            .glassEffect(.regular.interactive(), in: .circle)
            .accessibilityLabel(name)
    }

    private var times: some View {
        HStack(spacing: 0) {
            ForEach(Time.allCases, id: \.self) { time in
                let isShown = time == Time.allCases[fold.side.rawValue]
                Button { pick(time) } label: {
                    Text(time.name)
                        .font(SteelType.font(15, weight: .medium, relativeTo: .subheadline))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .opacity(isShown ? 1 : 0.72)
                        .frame(maxWidth: .infinity, minHeight: 52)
                        .contentShape(.capsule)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isShown ? .isSelected : [])
            }
        }
        .background(alignment: .leading) { SteelBarMark(fold: fold).frame(width: Self.step, height: 52) }
        .highPriorityGesture(
            DragGesture(minimumDistance: 8)
                .onChanged { fold.pull(by: $0.translation.width / Self.step) }
                .onEnded { fold.release(velocity: $0.velocity.width / Self.step) }
        )
        .padding(Self.inset)
        .frame(width: Self.width, height: 60)
        .glassEffect(.regular, in: .capsule)
    }
}

/// The mark under the shown time. UIKit's, so that it moves in the same frame as the track.
private struct SteelBarMark: UIViewRepresentable {
    let fold: SteelFold

    func makeUIView(context _: Context) -> UIView {
        let box = UIView()
        let mark = UIView(frame: CGRect(x: 0, y: 0, width: SteelTimeBar.step, height: 52))
        box.isUserInteractionEnabled = false
        mark.backgroundColor = .label.withAlphaComponent(0.10)
        mark.layer.cornerRadius = 26
        mark.layer.cornerCurve = .continuous
        mark.transform = CGAffineTransform(translationX: SteelTimeBar.step * fold.spring.position, y: 0)
        box.addSubview(mark)
        fold.pip = mark
        return box
    }

    func updateUIView(_: UIView, context _: Context) {}
}
