#if DEBUG
import SwiftUI

/// « Toi » on a made-up athlete who answers back: what is changed stays changed until the app closes.
enum SteelMeDemo {
    static func services() -> SteelMeServices {
        let profile = SteelDemoProfile()
        return SteelMeServices(
            appleHealth: AppleHealthSource(reader: HealthKitReader(), client: SharpitClient()), appleCalendar: AppleCalendarSource(client: SharpitClient()),
            displayMode: DisplayModeStore(client: profile), features: FeatureStore(client: profile, snapshotDirectory: nil),
            profile: profile, sync: SteelDemoLinks(), prefs: SteelDemoLinks(), googleCalendars: SteelDemoLinks(), tests: SteelDemoTests(), consents: SteelDemoConsents(), assistants: SteelDemoAssistants(), healthGrounds: SteelDemoHealth()
        )
    }

    static func page(_ state: SteelDemo) -> AnyView? {
        if [.joinable, .joining, .joined, .unjoined, .tied].contains(state) { return AnyView(SteelLinkDemo(state: state)) }
        let routes: [SteelDemo: SettingsRoute] = [
            .profile: .account, .healthy: .health, .thresholds: .thresholds, .kit: .equipment, .free: .availability, .sources: .sources, .notices: .notifications,
            .followed: .features, .mine: .privacy, .opinion: .feedback,
        ]
        if state == .ranked { return AnyView(SteelRankDemo()) }
        guard state == .me || state == .tested || routes[state] != nil else { return nil }
        return AnyView(SteelMeDemoPage(route: routes[state], isTest: state == .tested))
    }
}

private struct SteelMeDemoPage: View {
    let route: SettingsRoute?
    let isTest: Bool
    @State private var store = SteelMeStore(services: SteelMeDemo.services(), tokenProvider: { "demo" }, modelContext: nil)

    var body: some View {
        if isTest {
            SteelTestPage(store: store, result: SteelDemoTests.swim)
        } else if let route {
            SteelMeLeafPage(store: store, route: route, open: { _ in })
        } else {
            SteelMePage(store: store, open: { _ in })
        }
    }
}

/// The sheet of a source over « Tes sources », held at one of its states or walked through them.
private struct SteelLinkDemo: View {
    let state: SteelDemo
    @State private var store = SteelMeStore(services: SteelMeDemo.services(), tokenProvider: { "demo" }, modelContext: nil)

    /// `-SharpitSteelSource`, Garmin unless said.
    nonisolated static var source: ManagedSource { UserDefaults.standard.string(forKey: "SharpitSteelSource").flatMap(ManagedSource.init(rawValue:)) ?? .garmin }

    var body: some View {
        let source = Self.source
        SteelSourcesPage(store: store)
            .sheet(isPresented: .constant(true)) { SteelLinkSheet(links: store.links, source: source) }
            .task {
                switch state {
                case .joining:
                    while !Task.isCancelled {
                        for stage in [SteelLinkStage.ready, .opening, .authorizing, .checking, .linked] {
                            store.links.showForDemo(stage)
                            try? await Task.sleep(for: .seconds(3))
                        }
                    }
                case .joined: store.links.showForDemo(.linked)
                case .unjoined: store.links.showForDemo(.failed(ProviderOAuthConnectOutcome.linkedElsewhere.message(for: source.oauth ?? .garmin)))
                default: break
                }
            }
    }
}

private struct SteelRankDemo: View {
    @State private var store = SourcePrefsStore(client: SteelDemoLinks(), tokenProvider: { "demo" })
    var body: some View { SteelSourceOrderPage(store: store).task { await store.load() } }
}

private actor SteelDemoHealth: HealthGroundServing {
    private var grounds = [HealthGroundInput(key: "asthma", stage: "controlled"), HealthGroundInput(key: "cardiovascular", stage: "cleared")]
    func healthGrounds(token _: String) async throws -> [HealthGroundInput] { grounds }
    func replaceHealthGrounds(_ next: [HealthGroundInput], token _: String) async throws { grounds = next }
}

/// Asks about breath after a session, and answers as the server does.
actor SteelDemoAsking: PostSessionCheckInServing {
    private var asked = V1HealthCheckIn(key: "asthma", question: String(localized: "Ton souffle ?"), answers: [
        .init(id: "normal", label: String(localized: "Normal")), .init(id: "short", label: String(localized: "Un peu court")),
        .init(id: "wheezing", label: String(localized: "Sifflant"), detail: String(localized: "Ou toux, poitrine serrée")),
    ])

    func postSessionStatus(activityId _: String, token _: String) async throws -> V1PostSessionStatus {
        V1PostSessionStatus(checkIn: nil, adaptFocus: asked.answered == "wheezing" ? "Allège la suite." : nil, health: asked)
    }

    func answerPostSession(_: V1PostSessionCheckIn, answer _: String, token: String) async throws -> V1PostSessionStatus { try await postSessionStatus(activityId: "", token: token) }

    func answerHealth(_: String, answer: String, activityId: String, token: String) async throws -> V1PostSessionStatus {
        asked.answered = answer
        asked.advice = answer == "wheezing" ? String(localized: "Garde ton traitement sur toi et parles-en à ton médecin. D’ici là, le plan reste facile. Si tu as du mal à respirer au repos, appelle les secours.") : nil
        return try await postSessionStatus(activityId: activityId, token: token)
    }
}

private actor SteelDemoProfile: AthleteProfileServing, ThresholdEstimating {
    private var profile: V1AthleteProfile?

    private func current() async throws -> V1AthleteProfile {
        if let profile { return profile }
        let read = try JSONDecoder().decode(V1AthleteProfile.self, from: Data(#"""
        { "sex": "male", "heightCm": 185, "birthDate": "2001-05-04T00:00:00.000Z", "runThresholdPaceSecPerKm": 296, "runEasyPaceSecPerKm": 340, "ftpW": 170,
          "swimCssSecPer100m": 104, "maxHr": 194, "lthr": 169, "defaultPoolLengthM": 25, "vo2maxRunning": 52,
          "practicedSports": { "version": 1, "sports": ["run", "bike", "swim", "strength"] },
          "equipment": { "version": 1, "strengthVenue": "both", "owned": ["strength_dumbbells", "strength_bands", "strength_rings", "bike_home_trainer", "bike_outdoor", "swim_pull_buoy"], "maxDumbbellKg": 21 },
          "trainingAvailability": { "version": 1, "targetSessionsPerWeek": 5, "availableWeekdays": [1, 2, 3, 4, 6, 0], "earliestStart": "07:00", "latestEnd": "20:00", "minHoursBetweenSessions": 4,
            "days": { "1": { "slots": [{ "start": "12:00", "end": "14:00" }] }, "2": { "slots": [{ "start": "18:00", "end": "20:00" }] }, "3": { "slots": [{ "start": "17:00", "end": "20:00" }, { "start": "12:00", "end": "13:00" }] },
                      "4": { "slots": [{ "start": "12:00", "end": "13:30" }] }, "6": { "slots": [{ "start": "08:00", "end": "13:00" }], "length": "long", "sports": ["BIKE"] } } } }
        """#.utf8))
        profile = read
        return read
    }

    func athleteProfile(token _: String) async throws -> V1AthleteProfile { try await current() }

    func patchAthleteProfile(_ patch: AthleteProfilePatch, token _: String) async throws -> V1AthleteProfile {
        let next = try await current().applying(patch)
        profile = next
        return next
    }

    func thresholdHistory(token _: String) async throws -> [V1ThresholdSnapshot] {
        try [(312, "2026-03-02"), (306, "2026-05-11"), (300, "2026-07-06"), (303, "2026-08-24"), (296, "2026-10-10")].enumerated().map { index, mark in
            try JSONDecoder().decode(V1ThresholdSnapshot.self, from: Data(#"{ "id": "\#(index)", "createdAt": "\#(mark.1)T08:00:00.000Z", "runThresholdPaceSecPerKm": \#(mark.0) }"#.utf8))
        }
    }

    func thresholdPreview(token _: String) async throws -> V1ThresholdApplyPreview {
        V1ThresholdApplyPreview(changes: [V1ThresholdChange(field: .runThresholdPaceSecPerKm, label: String(localized: "Allure seuil"), from: "4:56", to: "4:50", direction: .up)])
    }

    func applyThresholdEstimates(fields _: [V1ThresholdField], token _: String) async throws {}
}

private struct SteelDemoLinks: SyncServing, SourcePrefsServing, GoogleCalendarsServing {
    /// The source a demo is linking is not linked yet.
    private static var keys: [String] {
        let asked = UserDefaults.standard.string(forKey: "SharpitSteelDemo") ?? ""
        let isLinking = ["joinable", "joining", "unjoined"].contains(asked)
        return ["garmin", "strava", "withings", "google"].filter { !isLinking || $0 != SteelLinkDemo.source.rawValue }
    }

    func syncStatus(token _: String) async throws -> V1SyncStatus {
        try JSONDecoder().decode(V1SyncStatus.self, from: Data(#"{ "apiVersion": 1, "lastSyncAt": null, "providers": [\#(Self.keys.map { "{ \"key\": \"\($0)\", \"label\": \"\($0)\", \"lastSyncAt\": null }" }.joined(separator: ","))], "needsReconnect": ["withings"] }"#.utf8))
    }

    func sync(token: String) async throws -> V1SyncStatus { try await syncStatus(token: token) }

    func sourcePrefs(token _: String) async throws -> V1SourcePrefsResponse {
        func kind(_ id: String, _ label: String, _ providers: [(String, String)]) -> V1SourceClass { V1SourceClass(id: id, label: label, description: "", providers: providers.map { .init(id: $0.0, name: $0.1) }) }
        return V1SourcePrefsResponse(
            prefs: V1SourcePrefs(classes: [
                "wearable_health": .init(primary: "garmin", enabled: ["garmin"]), "weight": .init(primary: "withings", enabled: ["withings"]),
                "activities": .init(primary: "garmin", enabled: ["garmin", "strava", "apple-health"]), "calendar": .init(primary: "google", enabled: ["google"]),
            ]),
            connected: Self.keys + ["apple-health"],
            classes: [
                kind("activities", String(localized: "Séances"), [("garmin", "Garmin"), ("strava", "Strava"), ("apple-health", "Apple Santé")]), kind("wearable_health", String(localized: "Sommeil"), [("garmin", "Garmin"), ("apple-health", "Apple Santé")]),
                kind("weight", String(localized: "Poids"), [("withings", "Withings")]), kind("calendar", String(localized: "Calendrier"), [("google", "Google Agenda")]),
            ]
        )
    }

    func setSourceOrder(_ order: [String], dataClass: String, token: String) async throws -> V1SourcePrefs {
        var prefs = try await sourcePrefs(token: token).prefs
        prefs.classes[dataClass] = V1ClassSources(primary: order.first, enabled: order)
        return prefs
    }

    func googleCalendars(token _: String) async throws -> [V1GoogleCalendar] {
        [V1GoogleCalendar(id: "a", summary: "SharpIt", primary: false, isTarget: true), V1GoogleCalendar(id: "b", summary: String(localized: "Perso"), primary: true, isTarget: false)]
    }

    func selectGoogleCalendar(calendarId _: String, calendarName _: String?, token _: String) async throws {}
}

private struct SteelDemoTests: ThresholdTestServing {
    static let swim = V1ThresholdTestStatus.Result(
        sessionId: "swim", testId: "swim-css-400-200", date: TrainingDayId.today(now: SteelSeasonDemo.day(-1)), measured: nil, current: .init(swimCssSecPer100m: 104), needsSwimTimes: true
    )

    func status(token _: String) async throws -> V1ThresholdTestStatus {
        V1ThresholdTestStatus(due: [.init(sport: "BIKE", testId: "bike-ftp-20", title: "", summary: String(localized: "20 minutes à fond, après un bon échauffement."))], scheduled: [], results: UserDefaults.standard.string(forKey: "SharpitSteelDemo") == "week" ? [] : [Self.swim], proposal: .init(
            sport: "BIKE", testId: "bike-ftp-20", reason: "estimated", date: TrainingDayId.today(now: SteelSeasonDemo.day(2)), replaces: .init(sessionId: "tempo", title: SteelDemo.said("Seuil"))
        ))
    }

    func schedule(testId _: String, date _: String, replacing _: String?, token _: String) async throws {}
    func apply(sessionId _: String, seconds400 _: Int?, seconds200 _: Int?, token _: String) async throws {}
}

private struct SteelDemoConsents: PrivacyConsentServing {
    func consents(token _: String) async throws -> V1PrivacyConsents {
        V1PrivacyConsents(termsAcceptedAt: .now, privacyAcceptedAt: .now, privacyVersion: "demo", healthDataConsentAt: .now, aiProcessingConsentAt: .now, currentPrivacyVersion: "demo")
    }

    func updateConsents(_ update: PrivacyConsentUpdate, token: String) async throws -> V1PrivacyConsents {
        var saved = try await consents(token: token)
        if update.aiProcessingConsent == false { saved.aiProcessingConsentAt = nil }
        return saved
    }
}

private struct SteelDemoAssistants: ConnectedAssistantServing {
    func assistants(token _: String) async throws -> [V1ConnectedAssistant] {
        [V1ConnectedAssistant(id: "c", name: "Claude", clientHost: "claude.ai", firstUsedAt: .now, lastUsedAt: .now)]
    }

    func revoke(id _: String, token _: String) async throws {}
}
#endif
