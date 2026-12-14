import SwiftUI

/// Every switch in the app: the native switch on the brand's lime, darkened as the mock-ups draw it. The app tint is `primary`,
/// near-white in dark mode, which left a white knob on a white track. Set by `AccountGate` for
/// the app and by `sharpitSheet()` for each sheet, which does not inherit it.
struct SharpitSwitchStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        SharpitSwitchLine(configuration: configuration)
    }
}

/// The label and the switch side by side, as the system lays them out, so the label can take a
/// tap of its own: a line that carries a switch answers anywhere on it (the athlete's call,
/// 2026-12-14). The switch keeps its own touch, so nothing toggles twice.
private struct SharpitSwitchLine: View {
    let configuration: ToggleStyleConfiguration
    @Environment(\.labelsVisibility) private var labelsVisibility

    var body: some View {
        HStack(spacing: SharpitSpacing.sm) {
            if labelsVisibility != .hidden {
                configuration.label
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .sharpitSwitchLabel(configuration.$isOn)
                    .accessibilityHidden(true) // the switch beside it already carries the label
            }
            Toggle(isOn: configuration.$isOn) { configuration.label }
                .labelsHidden()
                .toggleStyle(.switch)
                .tint(SharpitColor.pillarRecovery)
        }
    }
}

extension View {
    /// What sits beside a switch on its line turns it on a tap. Every labelled `Toggle` has it
    /// through `SharpitSwitchStyle`; a row that lays its switch out beside its own text
    /// (`labelsHidden`) puts it on that text. Nil while the line cannot be turned.
    @ViewBuilder
    func sharpitSwitchLabel(_ isOn: Binding<Bool>?) -> some View {
        if let isOn {
            contentShape(Rectangle())
                .onTapGesture { isOn.wrappedValue.toggle() }
        } else {
            self
        }
    }
}

extension ToggleStyle where Self == SharpitSwitchStyle {
    static var sharpitSwitch: SharpitSwitchStyle { SharpitSwitchStyle() }
}
