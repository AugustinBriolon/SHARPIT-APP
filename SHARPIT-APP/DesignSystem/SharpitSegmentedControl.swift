import SwiftUI

/// A choice among a few options, answered in place — appearance, reading density.
///
/// `SharpitSegmentedChoice` with an answer always given: the same glass thumb on its flat track
/// (`docs/adr/0060`). VoiceOver sees a set of buttons with one selected.
struct SharpitSegmentedControl<Value: Hashable>: View {
    struct Option: Identifiable {
        let value: Value
        let label: String
        var symbol: String?

        var id: Value { value }
    }

    @Binding var selection: Value
    let options: [Option]
    var isDisabled = false

    var body: some View {
        SharpitSegmentedChoice(
            options: options.map(\.value),
            label: { value in options.first { $0.value == value }?.label ?? "" },
            symbol: { value in options.first { $0.value == value }?.symbol },
            selection: Binding(get: { selection }, set: { picked in
                if let picked { selection = picked }
            })
        )
        .disabled(isDisabled)
        .opacity(isDisabled ? 0.5 : 1)
    }
}
