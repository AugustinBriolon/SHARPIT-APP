import Foundation
import Testing
@testable import Sharpit

private func isolatedDefaults() -> UserDefaults {
    let name = "SpotlightEntryStoreTests-\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: name)!
    defaults.removePersistentDomain(forName: name)
    return defaults
}

private let now = ISO8601DateFormatter().date(from: "2026-12-08T09:00:00Z")!

private func entry(_ kind: SpotlightEntry.Kind, _ id: String, days: Int?) -> SpotlightEntry {
    SpotlightEntry(
        kind: kind, id: id, title: "Titre \(id)", detail: "Détail",
        date: days.map { now.addingTimeInterval(Double($0) * 86_400) },
        link: WidgetSnapshot.link("/plan/session/\(id)")
    )
}

@Test func siriNamesWhatTheIndexLastHeldKindByKind() {
    let store = SpotlightEntryStore(defaults: isolatedDefaults())
    store.replace(.plannedSession, with: [entry(.plannedSession, "a", days: 1)])
    store.replace(.goal, with: [entry(.goal, "g", days: nil)])
    // A kind read again is replaced whole: the session deleted on the server leaves Siri too.
    store.replace(.plannedSession, with: [entry(.plannedSession, "b", days: 2)])
    #expect(Set(store.all().map(\.id)) == ["b", "g"])
    store.clear()
    #expect(store.all().isEmpty)
}

@Test func siriSuggestsTheSessionsAheadSoonestFirstThenTheGoals() {
    let store = SpotlightEntryStore(defaults: isolatedDefaults())
    store.replace(.plannedSession, with: [
        entry(.plannedSession, "later", days: 5),
        entry(.plannedSession, "past", days: -2),
        entry(.plannedSession, "soon", days: 1),
    ])
    store.replace(.activity, with: [entry(.activity, "done", days: -1)])
    store.replace(.goal, with: [entry(.goal, "goal", days: nil)])
    #expect(store.suggested(now: now).map(\.id) == ["soon", "later", "goal"])
}

@Test func anEntityIsTheIndexedPageAndNeverAHealthFigure() {
    let indexed = entry(.plannedSession, "ps-1", days: 1)
    let entity = SharpitPageEntity(indexed)
    #expect(entity.id == "https://sharpit.app/plan/session/ps-1")
    #expect(IncomingLink.parse(entity.link) == .plannedSession(id: "ps-1"))
    #expect(entity.title == indexed.title)
    #expect(SpotlightEntry.subtitle(detail: "Course", date: nil) == "Course")
}
