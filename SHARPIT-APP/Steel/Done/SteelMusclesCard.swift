import SwiftUI

/// What a session asks of each muscle, or asked, on the athlete's own body, front and back, then one by one: a share
/// worked out from the sport or the exercises, never measured.
struct SteelMusclesCard: View {
    /// Said of a session to come.
    var isAhead = false
    let shares: [SteelMuscleLoad.Portion]
    @State private var isWhole = false
    @State private var sides: [UIImage] = []
    @AppStorage(SteelHumanShape.key) private var shape = SteelHumanShape.man
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var typeSize
    /// Grown with the text: scaled down to fit, the figures came out in different sizes.
    @ScaledMetric(relativeTo: .headline) private var percentWidth: CGFloat = 46

    private static let shown = 5
    private nonisolated static let figure = CGSize(width: 170, height: 392)

    /// What the figures are drawn from: drawn again when one of them changes.
    private struct Drawn: Equatable {
        let look: SteelHumanLook
        let shape: SteelHumanShape
    }

    var body: some View {
        let drawn = Drawn(look: SteelHumanLook(muscles: Dictionary(shares.map { ($0.muscle, SteelFreshness.heat($0.freshness)) }, uniquingKeysWith: max), isDark: colorScheme == .dark), shape: shape)
        SteelSessionPart {
            if let first = shares.first {
                SteelLead(
                    value: ExerciseAnatomy.muscle(first.muscle.rawValue),
                    note: isAhead ? String(localized: "\(first.percent) % du travail prévu, répartition estimée") : String(localized: "\(first.percent) % du travail, répartition estimée"), isWord: true
                )
            }
            HStack(spacing: 0) {
                side(0, String(localized: "Face"))
                side(1, String(localized: "Dos"))
            }
            .accessibilityHidden(true)
            .task(id: drawn) { sides = await Self.pictures(drawn.look, shape: drawn.shape) }
            scale
            VStack(spacing: 0) { ForEach(isWhole ? shares : Array(shares.prefix(Self.shown)), content: row) }
            if shares.count > Self.shown, !isWhole {
                Button { withAnimation(SharpitMotion.gated(.snappy)) { isWhole = true } } label: {
                    Label("Voir plus", systemImage: "chevron.down").font(SteelType.note).foregroundStyle(SharpitColor.slate).frame(maxWidth: .infinity, minHeight: 44).contentShape(.rect)
                }
                .buttonStyle(.plain)
            }
            BodyCredit()
        }
    }

    private func side(_ index: Int, _ name: String) -> some View {
        VStack(spacing: SharpitSpacing.xs) {
            Group { if sides.indices.contains(index) { Image(uiImage: sides[index]).resizable().scaledToFit() } else { Color.clear } }
                // Narrower on a small iPhone, where two do not fit.
                .aspectRatio(Self.figure.width / Self.figure.height, contentMode: .fit).frame(maxWidth: Self.figure.width)
            Text(name).font(SteelType.caption).foregroundStyle(SharpitColor.slate)
        }
        .frame(maxWidth: .infinity)
    }

    /// What the colours say.
    private var scale: some View {
        HStack(spacing: SharpitSpacing.sm) {
            Text("Peu")
            Capsule().fill(LinearGradient(colors: stride(from: 0.2, through: 1, by: 0.2).map { SteelColor.heat(SteelFreshness.heat(SteelMuscleLoad.Portion.freshness($0))) }, startPoint: .leading, endPoint: .trailing)).frame(height: 6)
            Text("Beaucoup")
        }
        .font(SteelType.caption).foregroundStyle(SharpitColor.slate)
        .accessibilityHidden(true)
    }

    private func row(_ portion: SteelMuscleLoad.Portion) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: SharpitSpacing.sm) {
                SteelMuscleSign(muscle: portion.muscle, percent: portion.freshness)
                Text(ExerciseAnatomy.muscle(portion.muscle.rawValue)).font(SteelType.row).lineLimit(2).frame(maxWidth: .infinity, alignment: .leading)
                if !typeSize.isAccessibilitySize {
                    SteelShareBar(share: Double(portion.percent) / Double(max(1, shares.first?.percent ?? 1)) * 0.9, color: SteelColor.heat(SteelFreshness.heat(portion.freshness)))
                        // As wide in every row, or they would not compare; shorter where a long name needs the room.
                        .containerRelativeFrame(.horizontal) { width, _ in min(84, max(48, width - 318)) }
                }
                Text("\(portion.percent) %").font(SteelType.row).monospacedDigit().lineLimit(1).frame(width: percentWidth, alignment: .trailing)
            }
            .padding(.vertical, SharpitSpacing.xs)
        }
        .accessibilityElement(children: .combine)
    }

    /// Three quarters from the front, then from the back. Away from the screen: the scan may have to be read first.
    @concurrent
    private static func pictures(_ look: SteelHumanLook, shape: SteelHumanShape) async -> [UIImage] {
        guard let mesh = SteelHumanMesh.of(shape) else { return [] }
        return [0.35, 0.35 + Float.pi].compactMap { mesh.picture(look, turned: $0, size: figure, scale: 3) }
    }
}
