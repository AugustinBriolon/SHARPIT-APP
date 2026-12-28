import Foundation
import Observation
import SwiftData
import SwiftUI
import UserNotifications

/// What « Toi » talks to.
struct SteelMeServices {
    let appleHealth: AppleHealthSource
    let appleCalendar: AppleCalendarSource
    let displayMode: DisplayModeStore
    let features: FeatureStore
    var profile: any AthleteProfileServing & ThresholdEstimating = AthleteProfileClient()
    var sync: any SyncServing = SharpitClient()
    var prefs: any SourcePrefsServing = SharpitClient()
    var googleCalendars: any GoogleCalendarsServing = GoogleCalendarsClient()
    var tests: any ThresholdTestServing = ThresholdTestClient()
    var consents: any PrivacyConsentServing = PrivacyConsentClient()
    var assistants: any ConnectedAssistantServing = ConnectedAssistantClient()
    var healthGrounds: any HealthGroundServing = HealthGroundClient()
}

/// Everything behind « Toi »: the profile and what is set beside it, each kept by its shipped store.
@MainActor
@Observable
final class SteelMeStore {
    let profile: AthleteProfileStore
    let links: SteelLinks
    let roles: SourcePrefsStore
    let google: GoogleCalendarPickerStore
    let suggestions: ThresholdSuggestionStore
    let tests: ThresholdTestStore
    let privacy: PrivacySettingsStore
    let assistants: ConnectedAssistantsStore
    let healthGrounds: any HealthGroundServing
    let displayMode: DisplayModeStore
    let features: FeatureStore
    let tokenProvider: () async throws -> String
    let client: any AthleteProfileServing

    /// What iOS says of the notifications; nil before it was asked.
    private(set) var permission: UNAuthorizationStatus?
    private(set) var languageChosen = AppLanguage.chosen
    private var saving: Task<Void, Never>?
    private var waiting = AthleteProfilePatch()

    init(services: SteelMeServices, tokenProvider: @escaping () async throws -> String, modelContext: ModelContext?) {
        client = services.profile
        healthGrounds = services.healthGrounds
        self.tokenProvider = tokenProvider
        (displayMode, features) = (services.displayMode, services.features)
        profile = AthleteProfileStore(client: services.profile, tokenProvider: tokenProvider, modelContext: modelContext)
        links = SteelLinks(appleHealth: services.appleHealth, appleCalendar: services.appleCalendar, sync: services.sync, prefs: services.prefs, tokenProvider: tokenProvider)
        roles = SourcePrefsStore(client: services.prefs, tokenProvider: tokenProvider)
        google = GoogleCalendarPickerStore(client: services.googleCalendars, tokenProvider: tokenProvider)
        suggestions = ThresholdSuggestionStore(client: services.profile, tokenProvider: tokenProvider)
        tests = ThresholdTestStore(client: services.tests, tokenProvider: tokenProvider, modelContext: modelContext)
        privacy = PrivacySettingsStore(client: services.consents, tokenProvider: tokenProvider)
        assistants = ConnectedAssistantsStore(client: services.assistants, tokenProvider: tokenProvider)
        // Just linked, a source brings what it holds now rather than at the next sync.
        links.linked = { [weak links, roles] in
            Task {
                await links?.pull()
                await roles.load()
            }
        }
    }

    var athlete: V1AthleteProfile { profile.profile }
    /// Nothing is written over a profile that was never read.
    var isRead: Bool { profile.phase == .loaded }

    func load() async {
        async let athlete: Void = profile.load()
        async let sources: Void = SharpitLastAnswer.load(links) { await links.load() }
        async let iOS: Void = readPermission()
        _ = await (athlete, sources, iOS)
    }

    // MARK: - Writing

    /// One answer, kept at once.
    func set(_ write: (inout AthleteProfilePatch) -> Void) {
        var patch = AthleteProfilePatch()
        write(&patch)
        profile.save(patch)
    }

    /// A value under the finger: shown as it moves, sent once it rests.
    func slide(_ write: (inout AthleteProfilePatch) -> Void) {
        write(&waiting)
        var shown = AthleteProfilePatch()
        write(&shown)
        profile.show(shown)
        saving?.cancel()
        saving = Task { [weak self] in
            try? await Task.sleep(for: .seconds(0.7))
            guard !Task.isCancelled else { return }
            self?.settle()
        }
    }

    /// Sends what still waits: the page is leaving.
    func settle() {
        saving?.cancel()
        guard !waiting.isEmpty else { return }
        profile.save(waiting)
        waiting = AthleteProfilePatch()
    }

    // MARK: - The app

    func speak(_ language: AppLanguage) {
        guard language != languageChosen else { return }
        AppLanguage.choose(language)
        languageChosen = language
        // The device's own is learned at the next launch, once the app has opened in it.
        if language != .system { set { $0.set(.locale, string: language.rawValue) } }
    }

    func read(asExpert isExpert: Bool) {
        profile.setExpertReading(isExpert)
        displayMode.adopt(isExpert: isExpert)
    }

    // MARK: - Notifications

    var isNotified: Bool { PushNotificationManager.shared.isEnabledByAthlete && permission != .denied }
    var notices: V1NotificationPrefs { athlete.notificationPrefs ?? V1NotificationPrefs() }

    func readPermission() async { permission = await PushNotificationManager.shared.authorizationStatus() }

    func setNotified(_ isOn: Bool) async {
        await PushNotificationManager.shared.setEnabled(isOn, tokenProvider: tokenProvider)
        await readPermission()
        await refresh([.session, .journal, .night])
    }

    /// The reminders this iPhone rings by itself.
    enum Reminder { case session, journal, night }

    func setNotice(_ key: String, _ value: JSONValue, reminder: Reminder? = nil) {
        set { $0.setNotificationPrefs([key: value]) }
        guard let reminder else { return }
        // They read the server's own copy: it must have the answer first.
        Task {
            await profile.settle()
            await refresh([reminder])
        }
    }

    private func refresh(_ reminders: Set<Reminder>) async {
        let isOn = isNotified
        if reminders.contains(.session) { await SessionReminderScheduler.shared.refresh(isEnabledOnPhone: isOn, profiles: client, plan: PlannedSessionClient(), tokenProvider: tokenProvider) }
        if reminders.contains(.journal) { await DayCheckInReminderScheduler.shared.refresh(isEnabledOnPhone: isOn, profiles: client, tokenProvider: tokenProvider, journalIsOn: features.isOn(.journal)) }
        if reminders.contains(.night) { await WindDownReminderScheduler.shared.refresh(isEnabledOnPhone: isOn, profiles: client, tokenProvider: tokenProvider) }
    }

    // MARK: - Which source speaks first

    func choose(_ role: SourcePrefsStore.Role, for provider: String, in sourceClass: V1SourceClass) async {
        let current = roles.role(of: provider, in: sourceClass.id)
        guard role != current else { return }
        switch role {
        case .ignored: await turn(provider, on: false, in: sourceClass.id)
        case .primary:
            if current == .ignored { await turn(provider, on: true, in: sourceClass.id) }
            await roles.setPrimary(provider, in: sourceClass.id)
        case .backup:
            if current == .ignored { await turn(provider, on: true, in: sourceClass.id) }
            guard roles.role(of: provider, in: sourceClass.id) == .primary, let next = roles.successor(of: provider, in: sourceClass.id) else { return }
            if !roles.isEnabled(next, in: sourceClass.id) { await turn(next, on: true, in: sourceClass.id) }
            await roles.setPrimary(next, in: sourceClass.id)
        }
    }

    /// The iPhone's calendar asks its own access first, and is unlinked when nothing reads it.
    private func turn(_ provider: String, on: Bool, in classId: String) async {
        if provider == AppleCalendarSync.providerId, classId == "calendar" {
            if on { await links.appleCalendar.enable(token: tokenProvider) } else { await links.appleCalendar.disable(token: tokenProvider) }
            guard links.appleCalendar.isLinked == on else { return }
            roles.patchConnected(provider, linked: on)
        }
        await roles.setEnabled(provider, in: classId, on)
    }
}

/// The words of « Toi », apart from its pages.
nonisolated enum SteelMeWords {
    /// « 25 ans, 1 m 85 », with whatever is known of the two.
    static func body(birth: Date?, height: Int?, now: Date = .now) -> String? {
        let parts = [birth.map { String(localized: "\(SteelAge.age(born: $0, now: now)) ans") }, height.map(SteelMeasures.words(height:))].compactMap(\.self)
        return parts.isEmpty ? nil : parts.joined(separator: ", ")
    }

    static func sports(_ sports: [String]) -> String? {
        sports.isEmpty ? nil : sports.map { SteelWords.inline(SteelSports.name($0)) }.joined(separator: ", ")
    }

    /// « Garmin, puis Strava ».
    static func order(_ names: [String]) -> String {
        guard let first = names.first else { return String(localized: "personne") }
        return names.dropFirst().reduce(first) { String(localized: "\($0), puis \($1)") }
    }
}

/// Zones as the athlete reads them: a name, and from where to where.
nonisolated enum SteelZoneBounds {
    static func words(_ bounds: [Int]) -> [String] {
        guard bounds.count == 4 else { return [] }
        return [
            String(localized: "sous \(bounds[0])"), String(localized: "\(bounds[0]) à \(bounds[1] - 1)"), String(localized: "\(bounds[1]) à \(bounds[2] - 1)"),
            String(localized: "\(bounds[2]) à \(bounds[3] - 1)"), String(localized: "dès \(bounds[3])"),
        ]
    }

    static let efforts = [0.34, 0.52, 0.67, 0.8, 1]
}
