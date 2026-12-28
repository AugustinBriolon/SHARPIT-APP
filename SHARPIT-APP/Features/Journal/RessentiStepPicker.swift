import SwiftUI

/// Five named steps in a row: the step's face, its word under it (`docs/adr/0044`). The chosen one
/// takes an ink border on the grey tile and its face grows a touch; the others are bordered tiles.
/// No hue per step — a feeling is not a warning. Asked the same way wherever a feeling is asked
/// (`docs/adr/0053`): the morning, a session, a brick, a guided strength session.
struct RessentiStepPicker: View {
    let steps: [(value: Int, label: String, emoji: String)]
    let selection: Int?
    let onPick: (Int) -> Void

    var body: some View {
        HStack(spacing: 8) {
            ForEach(steps, id: \.value) { step in
                let isOn = step.value == selection
                let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
                Button {
                    withAnimation(SharpitMotion.selection) { onPick(step.value) }
                } label: {
                    VStack(spacing: 6) {
                        SharpitEmoji(step.emoji, size: 26)
                            .frame(height: 28)
                            .scaleEffect(isOn ? 1.18 : 1)
                            .animation(SharpitMotion.gated(.spring(duration: 0.3, bounce: 0.25)), value: isOn)
                        Text(step.label)
                            .font(SharpitTypography.system(size: 12, weight: .semibold, relativeTo: .caption))
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                    }
                    .foregroundStyle(SharpitColor.foreground)
                    .frame(maxWidth: .infinity, minHeight: 72)
                    .padding(.horizontal, 4)
                    .background(isOn ? SharpitColor.tile : .clear, in: shape)
                    .overlay(shape.strokeBorder(isOn ? SharpitColor.foreground : SharpitColor.outline, lineWidth: isOn ? 2 : 1))
                    .contentShape(.rect)
                }
                .buttonStyle(.sharpitPressable)
                .accessibilityLabel("\(step.value), \(step.label)")
                .accessibilityAddTraits(isOn ? [.isSelected] : [])
            }
        }
    }
}
