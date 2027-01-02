import SwiftUI

/// A thing followed or not.
struct SteelSignalSwitch: View {
    let journal: JournalStore
    let trackable: JournalTrackable

    var body: some View {
        let isOn = journal.prefs.isEnabled(trackable.id)
        SteelSwitchLine(sticker: SteelSticker(trackable), isOn: isOn) { wanted in Task { await journal.setTrackableEnabled(trackable.id, wanted) } }
    }
}

/// A line that turns: the whole of it answers, and its sticker takes its colours with it.
struct SteelSwitchLine: View {
    let sticker: SteelSticker
    let isOn: Bool
    let turn: @MainActor @Sendable (Bool) -> Void

    var body: some View {
        Toggle(isOn: Binding(get: { isOn }, set: turn)) {
            HStack(spacing: 12) {
                SteelStickerView(face: sticker.face, side: 42).saturation(isOn ? 1 : 0).opacity(isOn ? 1 : 0.35).animation(.smooth(duration: 0.25), value: isOn)
                Text(sticker.name).font(SteelType.row).tracking(-0.4).fixedSize(horizontal: false, vertical: true)
            }
        }
        .toggleStyle(.steel)
        .frame(minHeight: 52)
    }
}
