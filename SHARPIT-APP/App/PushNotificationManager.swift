import Foundation
import UIKit
import UserNotifications

/// Manages APNs push notification authorization, device token registration,
/// and incoming notification routing (Moment 1 — Wake / Morning verdict).
@MainActor
@Observable
final class PushNotificationManager {
    static let shared = PushNotificationManager()

    var deviceToken: String?
    var isAuthorized: Bool = false
    private(set) var lastRegisteredToken: String?

    /// Where the last tapped notification leads, until the shell opens it.
    var pendingDestination: NotificationDestination?
    /// The title of a notification that arrived while the app was open, for the toast (`ForegroundNotice`).
    private(set) var foregroundNotice: ForegroundNotice?

    func reportForeground(_ line: String?) {
        guard let line else { return }
        foregroundNotice = ForegroundNotice(line: line)
    }

    /// Bumped on every tap so RootView's `onChange` fires even when the destination equals the
    /// previous one (e.g. two `/plan` reminders in a row).
    private(set) var pendingDeliveryToken = 0

    /// The athlete's own switch, in Paramètres. iOS owns the permission and the app cannot take
    /// it back, so « off » means the server forgets this device and SharpIt stops asking — the
    /// only way to be silent without sending the athlete into iOS Settings.
    private(set) var isEnabledByAthlete: Bool

    static let enabledKey = "sharpit.notifications.enabled"
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        isEnabledByAthlete = defaults.object(forKey: Self.enabledKey) as? Bool ?? true
    }

    /// The system permission as it stands now.
    func authorizationStatus() async -> UNAuthorizationStatus {
        await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
    }

    /// Turns SharpIt's notifications on or off for this iPhone. On asks iOS when it has not been
    /// asked yet and registers the device; off unregisters it server-side. Returns whether the
    /// notifications are now actually deliverable.
    @discardableResult
    func setEnabled(
        _ enabled: Bool,
        tokenProvider: @escaping () async throws -> String,
        client: PushDeviceTokenServing = SharpitClient()
    ) async -> Bool {
        isEnabledByAthlete = enabled
        defaults.set(enabled, forKey: Self.enabledKey)
        if enabled {
            let granted = await requestAuthorization()
            if granted { await syncDeviceTokenIfNeeded(tokenProvider: tokenProvider, client: client) }
            return granted
        }
        if let registered = lastRegisteredToken ?? deviceToken,
           let authToken = try? await tokenProvider() {
            try? await client.unregisterDeviceToken(registered, token: authToken)
        }
        // The same client as the device token's: a test's stub reaches no server here either.
        if let liveActivities = client as? LiveActivityTokenServing {
            await PlanDayLiveActivityTokens.shared.forget(tokenProvider: tokenProvider, client: liveActivities)
        }
        lastRegisteredToken = nil
        return false
    }

    /// Requests user authorization for alerts, badges, and sounds,
    /// then registers for remote notifications with APNs.
    func requestAuthorization() async -> Bool {
        do {
            let center = UNUserNotificationCenter.current()
            let settings = await center.notificationSettings()
            if settings.authorizationStatus == .notDetermined {
                let granted = try await center.requestAuthorization(options: [.alert, .badge, .sound])
                self.isAuthorized = granted
                if granted {
                    UIApplication.shared.registerForRemoteNotifications()
                }
                return granted
            } else {
                let granted = settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional
                self.isAuthorized = granted
                if granted {
                    UIApplication.shared.registerForRemoteNotifications()
                }
                return granted
            }
        } catch {
            return false
        }
    }

    /// Stores the hex device token received from APNs.
    func didRegisterForRemoteNotifications(with deviceTokenData: Data) {
        let hexString = deviceTokenData.map { String(format: "%02.2hhx", $0) }.joined()
        self.deviceToken = hexString
    }

    /// Registers the device token with the server if available and not yet synced.
    func syncDeviceTokenIfNeeded(
        tokenProvider: @escaping () async throws -> String,
        client: PushDeviceTokenServing = SharpitClient()
    ) async {
        guard isEnabledByAthlete else { return }
        if let liveActivities = client as? LiveActivityTokenServing {
            PlanDayLiveActivityTokens.shared.watch(tokenProvider: tokenProvider, client: liveActivities)
        }
        guard let deviceToken, deviceToken != lastRegisteredToken else { return }
        do {
            let authToken = try await tokenProvider()
            #if DEBUG
            let isDebug = true
            #else
            let isDebug = false
            #endif
            try await client.registerDeviceToken(deviceToken, debug: isDebug, token: authToken)
            self.lastRegisteredToken = deviceToken
        } catch {
            // Fails silently; will retry on next app foreground / launch
        }
    }

    /// Handles a tapped notification: remembers where it leads, and drops the icon badge.
    func didReceiveNotificationResponse(userInfo: [AnyHashable: Any]) {
        didReceiveNotificationResponse(destination: Self.destination(for: userInfo))
    }

    func didReceiveNotificationResponse(destination: NotificationDestination?) {
        pendingDestination = destination
        pendingDeliveryToken &+= 1
        clearIconBadge()
    }

    /// Morning push (and others) set `aps.badge = 1`; nothing used to clear it, so the home-screen
    /// « 1 » stuck until the athlete long-pressed the icon. Opening SharpIt is enough.
    func clearIconBadge() {
        Task {
            try? await UNUserNotificationCenter.current().setBadgeCount(0)
        }
    }

    /// Consumes where the last tapped notification leads, if anywhere.
    func consumePendingDestination() -> NotificationDestination? {
        defer { pendingDestination = nil }
        return pendingDestination
    }

    /// The server's paths, and the session reminder's, to where the app opens.
    nonisolated static let planGeneratorPath = "/plan/generator"
    nonisolated static let weeklyReviewPath = "/plan/review"
    nonisolated static let sourcesPath = "/settings/sources"
    /// « FTP vélo : 170 W → 185 W » opens Seuils & repères, where the proposal waits (web ADR-176).
    nonisolated static let thresholdsPath = "/settings/thresholds"
    nonisolated static let activityPathPrefix = "/activity/"
    nonisolated static let plannedSessionPathPrefix = "/plan/session/"
    nonisolated static let catchUpPath = "/plan/catch-up"
    /// A post-session answer that calls for adapting (web ADR-153): the adapter, the reason said.
    nonisolated static let adaptPath = "/plan/adapt"
    /// « Ta récupération est terminée » opens the season, where the next race is chosen (web ADR-250).
    nonisolated static let goalsPath = "/goals"
    /// The next-morning check (web ADR-181, `MORNING_CHECK_PATH`).
    nonisolated static let morningCheckPath = "/zones/morning-check"

    /// Where a notification leads: by its category for the morning verdict, by its `url`
    /// otherwise. Pure, so every push the server sends is routed in a test.
    nonisolated static func destination(for userInfo: [AnyHashable: Any]) -> NotificationDestination? {
        let aps = userInfo["aps"] as? [String: Any]
        let category = userInfo["category"] as? String ?? aps?["category"] as? String
        // A change of plan waits: the day, with the coach's question open over it.
        if MorningProposalNotification.decision(from: userInfo) != nil { return .today(.decision) }
        if category == "MORNING_VERDICT"
            || aps?["thread-id"] as? String == "morning-verdict"
            || userInfo["openCoachBrief"] as? Bool == true
        {
            let day = (userInfo["trainingDayId"] as? String)?
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let resolved = (day?.isEmpty == false) ? day! : TrainingDayId.today()
            return .morningBrief(day: resolved)
        }
        // Relative paths from our APNs payloads, or absolute https://sharpit.app/… — nothing else.
        guard let urlString = userInfo["url"] as? String,
              let path = Self.trustedPushPath(urlString)
        else { return nil }
        switch path {
        case planGeneratorPath: return .planGenerator
        case weeklyReviewPath: return .weeklyReview
        case goalsPath: return .goals
        case sourcesPath: return .settings(.sources)
        case thresholdsPath: return .settings(.thresholds)
        // Local day-check-in reminders — Journal lives under Résumé.
        case "/journal": return .journal
        // « Dommage pour hier » opens « Ajuster le planning » with the miss said.
        case catchUpPath:
            guard let missed = userInfo["catchUp"] as? [String: Any],
                  let label = missed["label"] as? String,
                  let day = missed["day"] as? String
            else { return .tab(.plan) }
            return .catchUp(label: label, day: day)
        // The next-morning check opens its sheet; without its payload, Résumé.
        case morningCheckPath:
            return MorningZoneCheck.from(userInfo: userInfo).map { .morningCheck($0) } ?? .tab(.today)
        // « On allège la suite ? » opens « Ajuster le planning » with the answer said.
        case adaptPath:
            guard let adapt = userInfo["adapt"] as? [String: Any],
                  let focus = adapt["focus"] as? String,
                  !focus.isEmpty
            else { return .tab(.plan) }
            return .adapt(focus: focus)
        // A push's `/settings` predates the Paramètres sheet.
        case "/settings": return .settings(nil)
        // « Séance dans la boîte » opens the activity that counted.
        case let path where path.hasPrefix(activityPathPrefix):
            let id = String(path.dropFirst(activityPathPrefix.count))
            return id.isEmpty || id.contains("/") ? nil : .activity(id: id)
        // Local session reminder — open that planned session in Plan.
        case let path where path.hasPrefix(plannedSessionPathPrefix):
            let id = String(path.dropFirst(plannedSessionPathPrefix.count))
            return id.isEmpty || id.contains("/") ? .tab(.plan) : .plannedSession(id: id)
        default:
            // A page pushed from Résumé (Sommeil, Nutrition); `/today` itself stays the tab.
            if let page = IncomingLink.todayPage(forPath: path), page != .overview {
                return .today(page)
            }
            return IncomingLink.tab(forPath: path).map(NotificationDestination.tab)
        }
    }

    /// Path-only (`/plan`) or `https://sharpit.app/…`. Foreign hosts and other schemes are ignored.
    /// Paths go through `URL.path` so a trailing slash matches Foundation's normalisation.
    nonisolated static func trustedPushPath(_ raw: String) -> String? {
        if raw.hasPrefix("/"), !raw.hasPrefix("//") {
            guard let url = URL(string: raw) else { return nil }
            let path = url.path
            return path.isEmpty ? "/" : path
        }
        guard let url = URL(string: raw),
              url.scheme == "https",
              url.host == IncomingLink.trustedHost
        else { return nil }
        return url.path.isEmpty ? "/" : url.path
    }
}

/// A notification received with the app open: no banner over the screen, one line in the toast.
nonisolated struct ForegroundNotice: Equatable {
    let id = UUID()
    let line: String

    /// Kept in Notification Centre, never drawn over the app nor heard.
    static let options: UNNotificationPresentationOptions = [.list]

    /// The title, else the body's first sentence; nil for a silent one.
    static func line(title: String, body: String) -> String? {
        let text = title.trimmingCharacters(in: .whitespacesAndNewlines)
        if !text.isEmpty { return text }
        let rest = body.trimmingCharacters(in: .whitespacesAndNewlines)
        return rest.isEmpty ? nil : rest
    }
}
