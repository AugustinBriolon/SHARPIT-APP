import AppIntents
import SwiftUI
import Foundation

/// What Siri, Spotlight and the Shortcuts app can do with SharpIt without opening a menu
/// (the athlete's call, 2026-11-25). The phrases are French here and translated in
/// `AppShortcuts.xcstrings`, the catalog Siri reads them from. Each action lands on a page the app already opens from a
/// link (`IncomingLink`), so a shortcut never builds a route of its own.
struct SharpitShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: TodayVerdictIntent(),
            phrases: [
                "Mon verdict \(.applicationName)",
                "Quel est mon verdict \(.applicationName)",
            ],
            shortTitle: "Verdict du jour",
            systemImageName: "circle.hexagongrid"
        )
        AppShortcut(
            intent: OpenTodaySessionIntent(),
            phrases: [
                "Ma séance \(.applicationName)",
                "Ouvre ma séance \(.applicationName)",
            ],
            shortTitle: "Séance du jour",
            systemImageName: "figure.run"
        )
        AppShortcut(
            intent: LogMealIntent(),
            phrases: [
                "Noter un repas dans \(.applicationName)",
                "Scanner un aliment avec \(.applicationName)",
            ],
            shortTitle: "Noter un repas",
            systemImageName: "barcode.viewfinder"
        )
        AppShortcut(
            intent: OpenSharpitPageIntent(),
            phrases: [
                "Ouvre \(\.$target) dans \(.applicationName)",
                "Montre \(\.$target) dans \(.applicationName)",
            ],
            shortTitle: "Ouvrir une séance",
            systemImageName: "calendar"
        )
        AppShortcut(
            intent: AskCoachIntent(),
            phrases: [
                "Demander au coach \(.applicationName)",
                "Parler au coach \(.applicationName)",
            ],
            shortTitle: "Demander au coach",
            systemImageName: "bubble.left"
        )
    }
}

/// The morning's verdict, said by Siri without opening the app: what Résumé's widget reads.
struct TodayVerdictIntent: AppIntent {
    static let title: LocalizedStringResource = "Verdict du jour"
    static let description = IntentDescription("Ce que SharpIt conseille aujourd'hui, et la séance prévue.")

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog & ShowsSnippetView {
        let snapshot = WidgetSnapshotStore.read()
        let dialog = IntentDialog(stringLiteral: SharpitShortcutReadout.verdict(snapshot: snapshot, now: .now))
        guard let lines = SharpitShortcutReadout.lines(snapshot: snapshot, now: .now) else {
            return .result(dialog: dialog, view: AnyView(EmptyView()))
        }
        return .result(dialog: dialog, view: AnyView(TodayVerdictSnippet(lines: lines)))
    }
}

struct OpenTodaySessionIntent: AppIntent {
    static let title: LocalizedStringResource = "Séance du jour"
    static let description = IntentDescription("Ouvre la séance prévue aujourd'hui, ou ce que tu as fait.")
    static let openAppWhenRun = true

    @MainActor
    func perform() async throws -> some IntentResult {
        SharpitPageOpener.request(SharpitShortcutReadout.sessionLink(snapshot: WidgetSnapshotStore.read(), now: .now))
        return .result()
    }
}

struct LogMealIntent: AppIntent {
    static let title: LocalizedStringResource = "Noter un repas"
    static let description = IntentDescription("Ouvre le scanner du journal alimentaire.")
    static let openAppWhenRun = true

    @MainActor
    func perform() async throws -> some IntentResult {
        SharpitPageOpener.request(WidgetSnapshot.foodScanLink(snapshot: WidgetSnapshotStore.read()))
        return .result()
    }
}

struct AskCoachIntent: AppIntent {
    static let title: LocalizedStringResource = "Demander au coach"
    static let description = IntentDescription("Ouvre la conversation avec le coach.")
    static let openAppWhenRun = true

    @MainActor
    func perform() async throws -> some IntentResult {
        SharpitPageOpener.request(WidgetSnapshot.link("/coach"))
        return .result()
    }
}

/// What the shortcuts say and where they land, apart from App Intents so it can be tested.
nonisolated enum SharpitShortcutReadout {
    /// « Reste en endurance facile. Aujourd'hui : Course · Seuil 40 min. » — only from today's
    /// day: a day the app has not read yet is said as such, never yesterday's verdict.
    static func verdict(snapshot: WidgetSnapshot?, now: Date, calendar: Calendar = .current) -> String {
        guard snapshot?.day(on: now, calendar: calendar) != nil else {
            return String(localized: "Ouvre SharpIt pour charger ta journée.")
        }
        guard let lines = lines(snapshot: snapshot, now: now, calendar: calendar) else {
            return String(localized: "Ton verdict attend ta nuit. Ouvre SharpIt une fois ta montre synchronisée.")
        }
        guard let session = lines.session else {
            return lines.headline + " " + String(localized: "Pas de séance prévue aujourd'hui.")
        }
        return lines.isDone
            ? lines.headline + " " + String(localized: "Séance faite : \(session).")
            : lines.headline + " " + String(localized: "Aujourd'hui : \(session).")
    }

    /// Today's verdict and session, as the snippet lays them out; nil until today holds a verdict.
    struct Lines: Equatable {
        let headline: String
        let session: String?
        let isDone: Bool
    }

    static func lines(snapshot: WidgetSnapshot?, now: Date, calendar: Calendar = .current) -> Lines? {
        guard let day = snapshot?.day(on: now, calendar: calendar), let verdict = day.verdict else { return nil }
        let headline = verdict.headline.hasSuffix(".") ? verdict.headline : verdict.headline + "."
        return Lines(headline: headline, session: day.leadSession?.title, isDone: day.leadSession?.isDone ?? false)
    }

    /// Today's session, done or to do; the plan when the day holds none or is not read yet.
    static func sessionLink(snapshot: WidgetSnapshot?, now: Date, calendar: Calendar = .current) -> URL {
        snapshot?.day(on: now, calendar: calendar)?.leadSession?.link ?? WidgetSnapshot.link("/plan")
    }
}
