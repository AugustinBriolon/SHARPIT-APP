import AppIntents
import CoreSpotlight
import Foundation
import SwiftUI

/// A session planned, a session done or a goal, as Siri, Spotlight and Apple Intelligence name
/// it (Apple Intelligence audit, 2026-12-08): « ouvre ma séance de jeudi », a search result that
/// carries its entity, a page Siri knows is on screen. It is exactly what Spotlight already holds —
/// a title, a sport and a day, never a health figure (the athlete's call, 2026-11-25) — and its
/// identifier is the page's link, so opening it goes through the link inbox like any other.
struct SharpitPageEntity: IndexedEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Séance ou objectif"
    static let defaultQuery = SharpitPageEntityQuery()

    let id: String
    @Property(title: "Titre") var title: String
    @Property(title: "Type") var detail: String
    let date: Date?
    let kind: SpotlightEntry.Kind

    init(_ entry: SpotlightEntry) {
        id = entry.uniqueIdentifier
        date = entry.date
        kind = entry.kind
        title = entry.title
        detail = entry.detail
    }

    var link: URL { URL(string: id) ?? WidgetSnapshot.link("/plan") }

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(
            title: "\(title)",
            subtitle: "\(SpotlightEntry.subtitle(detail: detail, date: date))",
            image: .init(systemName: kind.symbol)
        )
    }
}

/// Finds the entities among what the index last held (`SpotlightEntryStore`): no network, so
/// Siri answers even when the server is slow.
struct SharpitPageEntityQuery: EntityStringQuery {
    func entities(for identifiers: [String]) async throws -> [SharpitPageEntity] {
        let wanted = Set(identifiers)
        return SpotlightEntryStore.shared.all().filter { wanted.contains($0.uniqueIdentifier) }.map(SharpitPageEntity.init)
    }

    func entities(matching string: String) async throws -> [SharpitPageEntity] {
        SpotlightEntryStore.shared.all()
            .filter { $0.title.localizedStandardContains(string) || $0.detail.localizedStandardContains(string) }
            .map(SharpitPageEntity.init)
    }

    func suggestedEntities() async throws -> [SharpitPageEntity] {
        SpotlightEntryStore.shared.suggested(now: .now).map(SharpitPageEntity.init)
    }
}

/// « Ouvre ma séance de jeudi dans SharpIt »: the page, through the app's link inbox.
struct OpenSharpitPageIntent: OpenIntent {
    static let title: LocalizedStringResource = "Ouvrir une séance ou un objectif"
    static let openAppWhenRun = true

    @Parameter(title: "Séance ou objectif")
    var target: SharpitPageEntity

    @MainActor
    func perform() async throws -> some IntentResult {
        SharpitPageOpener.request(target.link)
        return .result()
    }
}

nonisolated extension SpotlightEntry.Kind {
    var symbol: String {
        switch self {
        case .plannedSession: "calendar"
        case .activity: "figure.run"
        case .goal: "flag.checkered"
        }
    }
}

extension View {
    /// Tells Siri which entity the page shows (onscreen awareness, iOS 18.2+), so « envoie-moi
    /// ça » or « ouvre la séance » acts on it. Nothing when the page has no link yet.
    func sharpitOnscreenEntity(_ link: URL?) -> some View {
        userActivity(SharpitPageEntity.activityType, isActive: link != nil) { activity in
            guard let link else { return }
            activity.targetContentIdentifier = link.absoluteString
            if #available(iOS 18.2, *) {
                activity.appEntityIdentifier = EntityIdentifier(for: SharpitPageEntity.self, identifier: link.absoluteString)
            }
        }
    }
}

extension SharpitPageEntity {
    static let activityType = "app.sharpit.page"
}

/// The verdict as Siri shows it under its words: the headline and today's session, the same
/// reading as the dialog (`SharpitShortcutReadout`), nothing more.
struct TodayVerdictSnippet: View {
    let lines: SharpitShortcutReadout.Lines

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(lines.headline)
                .font(.headline)
                .fixedSize(horizontal: false, vertical: true)
            if let session = lines.session {
                Label(session, systemImage: lines.isDone ? "checkmark.circle" : "figure.run")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
    }
}
