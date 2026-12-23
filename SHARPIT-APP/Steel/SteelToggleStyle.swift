import SwiftUI

/// A turned ball in a milled slot, metal in both states: the slot is shallow and the ball dull when
/// off, the slot deep and the ball polished when on. The whole line answers, as every switch of the
/// app does.
struct SteelToggleStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        Button {
            withAnimation(.spring(duration: 0.32, bounce: 0.18)) { configuration.isOn.toggle() }
        } label: {
            HStack(spacing: 14) {
                configuration.label
                Spacer(minLength: 0)
                SteelSwitchSlot(isOn: configuration.isOn)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityRepresentation {
            Toggle(isOn: configuration.$isOn) { configuration.label }
        }
    }
}

extension ToggleStyle where Self == SteelToggleStyle {
    static var steel: SteelToggleStyle { SteelToggleStyle() }
}

private struct SteelSwitchSlot: View {
    let isOn: Bool
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let isDark = colorScheme == .dark
        ZStack(alignment: isOn ? .trailing : .leading) {
            Capsule()
                .fill(LinearGradient(colors: slot(isDark: isDark), startPoint: .top, endPoint: .bottom))
                .strokeBorder(
                    LinearGradient(
                        colors: [.black.opacity(isOn ? 0.7 : 0.35), .white.opacity(isDark ? 0.35 : 0.95)],
                        startPoint: .top, endPoint: .bottom
                    ),
                    lineWidth: 1.2
                )
                .frame(width: 60, height: 30)
            SteelBall()
                .padding(-SteelBall.margin)
                .frame(width: 32, height: 32)
                .brightness(isOn ? 0.06 : (isDark ? -0.16 : -0.05))
                .offset(x: isOn ? 1 : -1)
        }
        .frame(width: 60, height: 44)
    }

    private func slot(isDark: Bool) -> [Color] {
        switch (isOn, isDark) {
        case (true, true): [Color(steel: 0x050607), Color(steel: 0x1B1F24)]
        case (true, false): [Color(steel: 0x1D2126), Color(steel: 0x4A5159)]
        case (false, true): [Color(steel: 0x2A2F35), Color(steel: 0x3A4047)]
        case (false, false): [Color(steel: 0xB4BABF), Color(steel: 0xD8DCDF)]
        }
    }
}
