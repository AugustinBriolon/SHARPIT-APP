import Foundation
import Observation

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

    private func hasLapsed(_ source: ManagedSource) -> Bool {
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

    func turn(_ source: ManagedSource, on: Bool, authenticate: ProviderOAuthConnect.Authenticate) async {
        guard busy == nil else { return }
        (busy, error) = (source, nil)
        defer { busy = nil }
        switch source {
        case .appleHealth:
            // A guest sends six weeks, enough for a first week; an account sends the year.
            if on { await appleHealth.enable(token: tokenProvider, historyDays: isGuest ? AppleHealthSource.firstRunHistoryDays : AppleHealthSource.historyDays, waits: false) } else { await appleHealth.disable(token: tokenProvider) }
        case .appleCalendar:
            if on { await appleCalendar.enable(token: tokenProvider) } else { await appleCalendar.disable(token: tokenProvider) }
        case .garmin, .strava, .withings, .google:
            guard let provider = source.oauth else { return }
            if on { await connect(provider, authenticate: authenticate) } else { await disconnect(provider) }
        }
    }

    private func connect(_ provider: DisconnectableSource, authenticate: ProviderOAuthConnect.Authenticate) async {
        let outcome = await ProviderOAuthConnect.run(source: provider, client: handoff, tokenProvider: tokenProvider, authenticate: authenticate)
        if outcome.isLinked {
            await load()
            linked()
        } else if outcome != .cancelled {
            error = outcome.message(for: provider)
        }
    }

    private func disconnect(_ provider: DisconnectableSource) async {
        do {
            try await SharpitRetry.run { try await self.disconnection.disconnect(provider, token: try await self.tokenProvider()) }
            await load()
        } catch {
            self.error = ConnectionsReadout.disconnectFailure(provider, error: error)
        }
    }
}
