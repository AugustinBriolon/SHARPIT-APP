import SwiftUI

/// A session done, opened over a page that is not one of the three times.
struct SteelDoneOpening: Identifiable, Equatable {
    let id: String
    /// The row it grows out of: its own id, or another where one session stands on several rows.
    let door: String

    init(id: String, door: String? = nil) {
        self.id = id
        self.door = door ?? id
    }
}

extension View {
    /// Grows a session done out of its row.
    func steelDone(
        _ opening: Binding<SteelDoneOpening?>, desk: SteelSessionDesk, usualDay: Double?, back: String, doors: Namespace.ID, open: @escaping SteelOpener
    ) -> some View {
        fullScreenCover(item: opening) { done in
            SteelDoneCover(id: done.id, desk: desk, usualDay: usualDay, back: back, open: open)
                .navigationTransition(.zoom(sourceID: AnyHashable(done.door), in: doors))
        }
    }
}

private struct SteelDoneCover: View {
    let usualDay: Double?
    let back: String
    let open: SteelOpener
    @State private var store: SteelDoneStore
    /// Nothing flies here: the system's zoom carries the page.
    @State private var flight: SteelFlight
    @State private var leg: SteelDoneOpening?
    @Namespace private var doors
    @Environment(\.dismiss) private var dismiss

    init(id: String, desk: SteelSessionDesk, usualDay: Double?, back: String, open: @escaping SteelOpener) {
        self.usualDay = usualDay
        self.back = back
        self.open = open
        let store = SteelDoneStore(id: id, desk: desk)
        store.onChanged = { open(.sessionDone) }
        _store = State(initialValue: store)
        let flight = SteelFlight()
        flight.stay()
        _flight = State(initialValue: flight)
    }

    var body: some View {
        SteelDonePage(store: store, usualDay: usualDay, back: back, flight: flight, close: { dismiss() }) { opening in
            // A leg of a race has its own recording: it comes over the race, and gives it back.
            if case .activity(let id) = opening { leg = SteelDoneOpening(id: id) } else { open(opening) }
        }
        // The shell's own flight is at rest on its row: read here, it would hide the title's sign.
        .environment(flight)
        .steelPage()
        .steelDone($leg, desk: store.desk, usualDay: usualDay, back: String(localized: "La séance"), doors: doors, open: open)
    }
}
