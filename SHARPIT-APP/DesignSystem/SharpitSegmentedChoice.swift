import SwiftUI
import UIKit

/// The well every input sits in, in Clinique: the sheet's own white inside a hairline, no fill
/// and no shadow — the label stays outside, above. The line turns ink while the field is answered.
private struct SharpitFieldWell: ViewModifier {
    var isActive: Bool

    func body(content: Content) -> some View {
        content
            .padding(.horizontal, SharpitSpacing.sm + 2)
            .frame(maxWidth: .infinity, minHeight: 50, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: SharpitSpacing.chipRadius, style: .continuous)
                    .fill(SharpitColor.card)
            )
            .overlay(
                RoundedRectangle(cornerRadius: SharpitSpacing.chipRadius, style: .continuous)
                    .strokeBorder(isActive ? SharpitColor.primary : SharpitColor.outline, lineWidth: isActive ? 1.5 : 1)
            )
            .animation(SharpitMotion.selection, value: isActive)
    }
}

extension View {
    func sharpitFieldWell(isActive: Bool = false) -> some View {
        modifier(SharpitFieldWell(isActive: isActive))
    }
}

/// One of a few, side by side in a track; the pick is a pill that slides to it.
///
/// `allowsDeselection` lets a second tap on the pick take the answer back to nil, for a
/// question the athlete may leave unanswered (what they did with a session's warm-up).
///
/// The chosen one sits under a glass thumb that follows the finger across the row, as the tab
/// bar's does (the athlete's call, 2026-12-13, `docs/adr/0060`): the one segmented control of the app.
struct SharpitSegmentedChoice<Option: Hashable>: View {
    let options: [Option]
    let label: (Option) -> String
    var symbol: (Option) -> String? = { _ in nil }
    @Binding var selection: Option?
    var allowsDeselection = false

    @Namespace private var thumb
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var width: CGFloat = 0

    var body: some View {
        // At the accessibility sizes the options stack: side by side they broke mid-word.
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 4)) : AnyLayout(HStackLayout(spacing: 4))
        layout {
            ForEach(options, id: \.self) { option in
                let isSelected = selection == option
                Button {
                    SharpitMotion.run(SharpitMotion.selection) {
                        selection = allowsDeselection && isSelected ? nil : option
                    }
                } label: {
                    HStack(spacing: SharpitSpacing.xxs + 2) {
                        if let symbol = symbol(option) {
                            Image(systemName: symbol)
                                .symbolVariant(isSelected ? .fill : .none)
                                .contentTransition(.symbolEffect(.replace))
                        }
                        Text(label(option))
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                    .font(SharpitTypography.bodyEmphasis)
                    .foregroundStyle(isSelected ? SharpitColor.foreground : SharpitColor.slate)
                    .padding(.horizontal, SharpitSpacing.xs)
                    .frame(maxWidth: .infinity, minHeight: 42)
                    .background {
                        if isSelected {
                            Color.clear
                                .sharpitGlassControl(in: Capsule(), fallback: SharpitColor.card)
                                .matchedGeometryEffect(id: "thumb", in: thumb)
                        }
                    }
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
                .accessibilityHint(allowsDeselection && isSelected ? String(localized: "Touche de nouveau pour retirer ta réponse") : "")
            }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .simultaneousGesture(slide, isEnabled: !typeSize.isAccessibilitySize)
        .padding(4)
        // Flat under the thumb: glass cannot sample glass.
        .background(SharpitColor.tile, in: RoundedRectangle(cornerRadius: typeSize.isAccessibilitySize ? 25 : 100, style: .continuous))
    }

    /// The finger dragged along the row takes the thumb with it, option by option.
    private var slide: some Gesture {
        DragGesture(minimumDistance: 6)
            .onChanged { value in
                guard width > 0, !options.isEmpty else { return }
                let index = min(max(Int(value.location.x / (width / CGFloat(options.count))), 0), options.count - 1)
                guard selection != options[index] else { return }
                SharpitMotion.run(SharpitMotion.selection) { selection = options[index] }
            }
    }
}
