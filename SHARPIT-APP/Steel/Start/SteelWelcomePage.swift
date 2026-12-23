import SwiftUI

/// The first thing seen: the ring takes its colours once, and lights the three sports on its way.
struct SteelWelcomePage: View {
    let start: () -> Void
    let signIn: () -> Void

    @State private var began: Date?
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(LaunchCurtain.self) private var launchCurtain: LaunchCurtain?

    private static let sports: [(share: Double, symbol: String, ink: SteelInk)] = [
        (0.2, V1ActivityType.swim.steelSymbol, .azure), (0.5, V1ActivityType.bike.steelSymbol, .gold), (0.8, V1ActivityType.run.steelSymbol, .copper),
    ]
    private static let length = 2.2

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                ring
                SteelSentence("SharpIt", size: 44).padding(.top, 6).accessibilityAddTraits(.isHeader)
                Text("Ton plan se répare tout seul.").font(SteelType.row).foregroundStyle(SharpitColor.slate).multilineTextAlignment(.center).padding(.top, 8)
            }
            .steelColumn()
            .containerRelativeFrame(.vertical, alignment: .center) { height, _ in height }
        }
        .scrollBounceBehavior(.basedOnSize)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 4) {
                Button("Commencer", action: start).buttonStyle(.steelTempered)
                Button(action: signIn) { Text("J'ai déjà un compte").font(SteelType.font(16, weight: .medium)).frame(maxWidth: .infinity, minHeight: 56).contentShape(.rect) }
                    .buttonStyle(.plain)
            }
            .steelColumn()
        }
        .steelPage()
        // Under the launch picture nothing would be seen of it.
        .task(id: launchCurtain?.isHandedOver ?? true) {
            guard launchCurtain?.isHandedOver ?? true, began == nil else { return }
            try? await Task.sleep(for: .seconds(0.4))
            began = reduceMotion ? .distantPast : .now
        }
    }

    private var ring: some View {
        TimelineView(.animation(paused: isDone)) { line in
            let share = share(at: line.date)
            GeometryReader { proxy in
                let crown = CGPoint(x: proxy.size.width / 2, y: 37)
                SteelTrackSurface(pose: .init(fold: 0, crown: crown, rail: .zero, railLength: 331, filled: share, bead: 0, isDark: colorScheme == .dark))
                SteelKnot(size: 150).position(x: crown.x, y: crown.y + SteelTrackGeometry.ringDiameter / 2 + 4)
                ForEach(Self.sports, id: \.symbol) { sport in
                    let isLit = share >= sport.share
                    SteelKnob(symbol: sport.symbol, tint: isLit ? sport.ink.color : nil, diameter: 52)
                        .scaleEffect(isLit ? 1 : 0.9)
                        .animation(.spring(duration: 0.4, bounce: 0.3), value: isLit)
                        .position(SteelTrackGeometry.ringPoint(at: sport.share, crown: crown))
                }
            }
        }
        .frame(width: 354, height: 344)
        .accessibilityHidden(true)
        .task(id: began) {
            guard began != nil else { return }
            try? await Task.sleep(for: .seconds(reduceMotion ? 0 : Self.length + 0.6))
            isDone = true
        }
    }

    @State private var isDone = false

    private func share(at now: Date) -> Double {
        guard let began else { return 0 }
        if isDone { return 1 }
        let passed = min(1, max(0, now.timeIntervalSince(began) / Self.length))
        return 1 - pow(1 - passed, 2.4)
    }
}
