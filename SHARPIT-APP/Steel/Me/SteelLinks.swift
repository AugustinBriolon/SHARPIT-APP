import Foundation
import Observation

/// Where a link stands. Each step is one the app really waits on: none is timed for show.
enum SteelLinkStage: Equatable {
    /// Nothing asked yet.
    case ready
    /// SharpIt prepares the provider's page.
    case opening
    /// The athlete answers, at the provider's or in iOS's own window.
    case authorizing
    /// The provider said yes: the server is asked what it holds.
    case checking
    case linked
    case failed(String)

    var isWorking: Bool { self == .opening || self == .authorizing || self == .checking }
}

/// The watch, the scales and the calendars that send something: what is linked, and the one way to link or
/// unlink each. Shared by the first opening and « Tes sources ».
@MainActor
@Observable
final class SteelLinks {
    let appleHealth: AppleHealthSource
    let appleCalendar: AppleCalendarSource
    private(set) var status: V1SyncStatus?
    /// What the server lists as connected, for the roles.
    private(set) var busy: ManagedSource?
    private(set) var error: String?
    /// How far the link asked for has come, for its sheet.
    private(set) var stage = SteelLinkStage.ready
    /// The link being followed: one left before its provider was asked opens nothing.
    private var attempt = 0
    /// Why nothing could be read, while there is no earlier answer to show.
    private(set) var isUnread = false

    /// A provider was linked: its history is worth pulling now.
    var linked: () -> Void = {}

    private let sync: any SyncServing
    private let handoff: any ProviderOAuthHandoffServing
    private let disconnection: any SourceDisconnecting
    private let prefs: any SourcePrefsServing
    private let tokenProvider: () async throws -> String
    /// Before sign-up, a guest has no preferences and no calendar of its own.
    private let isGuest: Bool

    init(
        appleHealth: AppleHealthSource, appleCalendar: AppleCalendarSource, isGuest: Bool = false,
        sync: any SyncServing = SharpitClient(), handoff: any ProviderOAuthHandoffServing = SharpitClient(),
        disconnection: any SourceDisconnecting = SourceDisconnectClient(), prefs: any SourcePrefsServing = SharpitClient(),
        tokenProvider: @escaping () async throws -> String
    ) {
        (self.appleHealth, self.appleCalendar, self.isGuest) = (appleHealth, appleCalendar, isGuest)
        (self.sync, self.handoff, self.disconnection, self.prefs) = (sync, handoff, disconnection, prefs)
        self.tokenProvider = tokenProvider
    }

    /// The watch first, the calendars last.
    static let order: [ManagedSource] = [.garmin, .appleHealth, .strava, .withings, .google, .appleCalendar]

    var all: Set<ManagedSource> {
        ConnectionsReadout.linkedSources(
            providerKeys: status?.providers.map(\.key) ?? [], appleHealthEnabled: appleHealth.isEnabled, appleCalendarLinked: appleCalendar.isLinked
        )
    }

    /// A provider whose permission ran out is to be linked again, not switched off.
    func isLinked(_ source: ManagedSource) -> Bool { all.contains(source) && !hasLapsed(source) }

    func hasLapsed(_ source: ManagedSource) -> Bool {
        source.oauth.map { status?.needsReconnect.contains($0.statusKey) == true } ?? false
    }

    /// What stops a source that is on, else nil.
    func problem(with source: ManagedSource) -> String? {
        switch source {
        case .appleHealth: if case .failed(let message) = appleHealth.state { message } else { nil }
        case .appleCalendar: if case .failed(let message) = appleCalendar.state { message } else { nil }
        default: hasLapsed(source) ? String(localized: "À relier de nouveau") : nil
        }
    }

    func tile(of source: ManagedSource) -> SteelLinkState {
        if source == .appleHealth, !appleHealth.isAvailable { return .unavailable }
        if problem(with: source) != nil { return .stopped }
        return isLinked(source) ? .linked : .off
    }

    func load() async {
        do {
            let token = try await tokenProvider()
            status = try await sync.syncStatus(token: token)
            isUnread = false
            // Only what the server says now turns the calendar on or off.
            guard !isGuest, !SharpitLastAnswer.isRecalling else { return }
            appleCalendar.syncLinkedFromServer(try await prefs.sourcePrefs(token: token).connected.contains(AppleCalendarSync.providerId))
        } catch is CancellationError {
        } catch {
            isUnread = status == nil
            self.error = SharpitErrorGuidance.message(for: error, subject: String(localized: "L’état des connexions"))
        }
    }

    /// Pulls every provider now.
    func pull() async {
        guard let token = try? await tokenProvider(), let fresh = try? await sync.sync(token: token) else { return }
        status = fresh
    }

    /// Links a source, `stage` following what really happens. What fails is said there, in the sheet.
    func link(_ source: ManagedSource, authenticate: ProviderOAuthConnect.Authenticate) async {
        guard busy == nil else { return }
        attempt += 1
        let attempt = attempt
        (busy, error) = (source, nil)
        defer { busy = nil }
        switch source {
        case .appleHealth:
            stage = .authorizing
            // A guest sends six weeks, enough for a first week; an account sends the year.
            await appleHealth.enable(token: tokenProvider, historyDays: isGuest ? AppleHealthSource.firstRunHistoryDays : AppleHealthSource.historyDays, waits: false)
            settle(isLinked: appleHealth.isEnabled, source, attempt)
        case .appleCalendar:
            stage = .authorizing
            await appleCalendar.enable(token: tokenProvider)
            settle(isLinked: appleCalendar.isLinked, source, attempt)
        case .garmin, .strava, .withings, .google:
            guard let provider = source.oauth else { return }
            await connect(provider, attempt, authenticate: authenticate)
        }
    }

    /// The sheet is closed: what was not asked of the provider yet no longer is.
    func leave() {
        attempt += 1
        stage = .ready
    }

    func unlink(_ source: ManagedSource) async {
        guard busy == nil else { return }
        (busy, error) = (source, nil)
        defer { busy = nil }
        switch source {
        case .appleHealth: await appleHealth.disable(token: tokenProvider)
        case .appleCalendar: await appleCalendar.disable(token: tokenProvider)
        case .garmin, .strava, .withings, .google:
            if let provider = source.oauth { await disconnect(provider) }
        }
    }

    private func connect(_ provider: DisconnectableSource, _ attempt: Int, authenticate: ProviderOAuthConnect.Authenticate) async {
        stage = .opening
        let outcome = await ProviderOAuthConnect.run(source: provider, client: handoff, tokenProvider: tokenProvider) { url, path in
            guard attempt == self.attempt else { throw CancellationError() }
            stage = .authorizing
            let callback = try await authenticate(url, path)
            follow(.checking, attempt)
            return callback
        }
        if outcome.isLinked {
            await load()
            linked()
            follow(.linked, attempt)
        } else {
            // Closing the provider's page is a choice: back to where the link was asked.
            follow(outcome == .cancelled ? .ready : .failed(outcome.message(for: provider)), attempt)
        }
    }

    private func settle(isLinked: Bool, _ source: ManagedSource, _ attempt: Int) {
        follow(isLinked ? .linked : .failed(problem(with: source) ?? String(localized: "Connexion \(source.name) impossible")), attempt)
    }

    private func follow(_ next: SteelLinkStage, _ attempt: Int) {
        if attempt == self.attempt { stage = next }
    }

    #if DEBUG
    func showForDemo(_ stage: SteelLinkStage) { self.stage = stage }
    #endif

    private func disconnect(_ provider: DisconnectableSource) async {
        do {
            try await SharpitRetry.run { try await self.disconnection.disconnect(provider, token: try await self.tokenProvider()) }
            await load()
        } catch {
            self.error = ConnectionsReadout.disconnectFailure(provider, error: error)
        }
    }
}
