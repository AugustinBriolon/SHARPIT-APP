import SwiftUI

/// A session done, opened over a page that is not one of the three times.
struct SteelDoneOpening: Identifiable, Hashable {
    let id: String
}

extension View {
    /// Opens a session done over the page.
    func steelDone(
        _ opening: Binding<SteelDoneOpening?>, desk: SteelSessionDesk, usualDay: Double?, open: @escaping SteelOpener
    ) -> some View {
        steelPush(item: opening) { done in
            SteelDoneCover(id: done.id, desk: desk, usualDay: usualDay, open: open)
        }
    }
}

private struct SteelDoneCover: View {
    let usualDay: Double?
    let open: SteelOpener
    @State private var store: SteelDoneStore
    @State private var leg: SteelDoneOpening?
    @Environment(\.dismiss) private var dismiss

    init(id: String, desk: SteelSessionDesk, usualDay: Double?, open: @escaping SteelOpener) {
        self.usualDay = usualDay
        self.open = open
        let store = SteelDoneStore(id: id, desk: desk)
        store.onChanged = { open(.sessionDone) }
        _store = State(initialValue: store)
    }

    var body: some View {
        SteelDonePage(store: store, usualDay: usualDay, close: { dismiss() }) { opening in
            // A leg of a race has its own recording: it comes over the race, and gives it back.
            if case .activity(let id) = opening { leg = SteelDoneOpening(id: id) } else { open(opening) }
        }
        .steelPage()
        .steelDone($leg, desk: store.desk, usualDay: usualDay, open: open)
    }
}
