import SwiftUI

extension EnvironmentValues {
    /// The nights, the recovery and the steps come from a Garmin watch, by the athlete's own order of sources.
    @Entry var steelReadsGarmin = false
}

/// Whose measures these are. Garmin asks to be named beside the title of what its watch measured, plainly, never in
/// a footnote nor behind a fold (API Brand Guidelines, 2025).
struct SteelCredit: View {
    @Environment(\.steelReadsGarmin) private var readsGarmin

    var body: some View {
        if readsGarmin { Text(verbatim: "Garmin").font(SteelType.caption).foregroundStyle(SharpitColor.slate).lineLimit(1).fixedSize() }
    }
}
