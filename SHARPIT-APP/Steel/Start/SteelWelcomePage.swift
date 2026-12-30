import SwiftUI

/// The first thing seen: a plan that runs without end and repairs itself, under the finger as well.
struct SteelWelcomePage: View {
    let start: () -> Void
    let signIn: () -> Void

    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(LaunchCurtain.self) private var launchCurtain: LaunchCurtain?
    /// The words and the two buttons under the plan.
    @State private var foot: CGFloat = 290

    /// Under the launch picture nothing would be seen of it.
    private var isSeen: Bool { launchCurtain?.isHandedOver ?? true }

    var body: some View {
        GeometryReader { proxy in
            let top = proxy.safeAreaInsets.top, whole = proxy.size.height + top + proxy.safeAreaInsets.bottom
            // At the largest sizes the words take the room of the drawing.
            if isSeen, !typeSize.isAccessibilitySize {
                SteelWelcomeWeek(rows: (top + 44)...max(top + 60, whole - proxy.safeAreaInsets.bottom - foot - 8)).ignoresSafeArea().transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.6), value: isSeen)
        .overlay(alignment: .topTrailing) {
            HStack(spacing: 7) {
                SteelKnot(size: 34, isStill: true)
                Text(verbatim: "SharpIt").font(SteelType.font(20, weight: .semibold, relativeTo: .title3)).tracking(-0.3).accessibilityAddTraits(.isHeader)
            }
            .padding(.trailing, 24).padding(.top, SharpitSpacing.sm)
            .allowsHitTesting(false)
        }
        .overlay(alignment: .bottom) {
            VStack(alignment: .leading, spacing: 24) {
                SteelSentence(String(localized: "Ton plan se répare tout seul."), size: 42)
                VStack(spacing: 4) {
                    Button("Commencer", action: start).buttonStyle(.steelTempered)
                    Button(action: signIn) { Text("J'ai déjà un compte").font(SteelType.font(16, weight: .medium)).frame(maxWidth: .infinity, minHeight: 52).contentShape(.rect) }
                        .buttonStyle(.plain)
                }
            }
            .steelColumn()
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { foot = $0 }
        }
        .steelPage()
    }
}
