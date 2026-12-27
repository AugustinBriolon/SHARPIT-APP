import Foundation
import Observation

/// Apple Health as a source of SHARPIT data, beside Garmin.
///
/// When the athlete turns it on, the app sends the last year of Apple Health, then on each sync
/// what came in since: day summaries, which the server writes only where no provider did, and
/// workouts, which become activities while no Garmin or Strava account is connected (ADR-043 on
/// the web). Garmin stays the reference; an athlete with an Apple Watch alone gets everything
/// from here.
@MainActor
@Observable
final class AppleHealthSource {
    enum State: Equatable {
        case idle
        case sending
        case failed(String)
    }

    /// Before the switch was kept per account: one value for the whole iPhone.
    static let legacyEnabledKey = "appleHealthEnabled"
    /// A week: long enough to catch a night Garmin missed, short enough to send in one go.
    static let lookbackDays = 7
    /// What switching the source on sends: a year, the history an athlete without Garmin has.
    static let historyDays = 365
    /// What the first run sends before sign-up: six weeks, the span the coach's fitness reads,
    /// so the week is not kept waiting for a year of sessions (`docs/adr/0066`).
    static let firstRunHistoryDays = 42
    /// The guest athlete's switch and markers, before an account exists.
    static let guestUserId = "guest"
    /// The server's limits per call: 31 days, 10 workouts — 5 keeps a call with long streams
    /// well under the request size the host accepts.
    static let dayBatch = 31
    static let workoutBatch = 5
    static let workoutWindowDays = 30

    private(set) var isEnabled: Bool
    private(set) var state: State = .idle
    /// True from the switch's tap until its first send is over.
    private(set) var isStarting = false
    private(set) var lastSentAt: Date?
    /// The send a refusal for this window put off: a first import stopped by the server's limit
    /// used to wait for the next Health sample or the next visit to Résumé, sometimes for days.
    private(set) var resume: Task<Bool, Never>?
    private let resumeDelay: Duration

    private let reader: any HealthReading
    private let client: any HealthUploadServing & AppleHealthLinking
    private let defaults: UserDefaults
    private let now: () -> Date
    private let calendar = Calendar.current
    /// The account the switch belongs to: a new account on this iPhone starts with it off, so
    /// no Health data reaches an account that never asked for it.
    private var userId: String?

    init(
        reader: any HealthReading,
        client: any HealthUploadServing & AppleHealthLinking,
        defaults: UserDefaults = .standard,
        now: @escaping () -> Date = Date.init,
        resumeDelay: Duration = .seconds(120)
    ) {
        self.reader = reader
        self.client = client
        self.defaults = defaults
        self.now = now
        self.resumeDelay = resumeDelay
        isEnabled = false
    }

    static func enabledKey(userId: String) -> String { "appleHealthEnabled.\(userId)" }

    /// Reads the switch of the signed-in account. The iPhone-wide value of earlier versions goes
    /// to the first account read, and is then forgotten.
    func bind(userId: String?) {
        self.userId = userId
        guard let userId else {
            isEnabled = false
            return
        }
        let key = Self.enabledKey(userId: userId)
        if defaults.object(forKey: key) == nil, defaults.object(forKey: Self.legacyEnabledKey) != nil {
            defaults.set(defaults.bool(forKey: Self.legacyEnabledKey), forKey: key)
            defaults.removeObject(forKey: Self.legacyEnabledKey)
        }
        isEnabled = defaults.bool(forKey: key)
    }

    var isAvailable: Bool { reader.isAvailable }

    /// Asks for Health access, then sends the last year — the history an athlete without Garmin
    /// has nowhere else — and from then on what is new.
    ///
    /// `waits` false gives the switch back as soon as access is given: the history goes on being sent
    /// behind it (`waitForSend` waits for it where it is needed).
    func enable(token: @escaping () async throws -> String, historyDays: Int = AppleHealthSource.historyDays, waits: Bool = true) async {
        isStarting = true
        var isHandedOver = false
        defer { if !isHandedOver { isStarting = false } }
        guard reader.isAvailable else {
            state = .failed(String(localized: "Apple Santé n'est pas disponible sur cet appareil."))
            return
        }
        do {
            try await reader.requestAuthorization()
        } catch {
            state = .failed(String(localized: "Accès à Apple Santé refusé."))
            return
        }
        setEnabled(true)
        // Switched back on, the source may meet a server that dropped what it had: send it all.
        setSentDays([:])
        if waits { await link(true, token: token) }
        let start = historyStart(days: historyDays)
        if marker(.days) == nil { setMarker(.days, start) }
        if marker(.workouts) == nil { setMarker(.workouts, start) }
        guard waits else {
            isHandedOver = true
            Task {
                await link(true, token: token)
                _ = await send(token: token)
                isStarting = false
            }
            return
        }
        _ = await send(token: token)
    }

    func disable(token: @escaping () async throws -> String) async {
        setEnabled(false)
        state = .idle
        await link(false, token: token)
    }

    /// Tells the web the switch moved, so Apple Health counts among the athlete's sources
    /// (SHARPIT ADR-054). Sending links it too, so a failure here costs nothing lasting.
    private func link(_ linked: Bool, token: @escaping () async throws -> String) async {
        do {
            try await SharpitRetry.run {
                try await client.linkAppleHealth(linked, token: try await token())
            }
        } catch {
            // Linking heals itself at the next send; an unlink that failed leaves the web
            // counting Apple Santé among the sources, so it is said.
            if !linked {
                SharpitWriteFailures.shared.report(String(localized: "Apple Santé est coupé ici, mais le serveur ne l’a pas encore noté. Réessaie plus tard."))
            }
        }
    }

    /// Sends what Apple Health holds since the last send, when the source is on: the days (the
    /// last week at least, so a night filled late still arrives), then the workouts. True when
    /// the server changed something, so the caller reloads what it shows.
    ///
    /// Each batch moves its marker forward once the server has it, so a send cut short — the app
    /// closed, the server's limit reached — picks up where it stopped.
    func send(token: @escaping () async throws -> String) async -> Bool {
        guard isEnabled, state != .sending else { return false }
        state = .sending
        // Asks only for the types added since the athlete last answered; silent otherwise.
        try? await reader.requestAuthorization()
        do {
            let daysChanged = try await sendDays(token: token)
            let workoutsChanged = try await sendWorkouts(token: token)
            lastSentAt = now()
            state = .idle
            return daysChanged || workoutsChanged
        } catch let error as SharpitAPIError where error == .rateLimited {
            // The markers hold what went out; the rest goes once the window has room again.
            state = .idle
            scheduleResume(token: token)
            return false
        } catch is HealthReadUnavailable {
            // Nothing the athlete can fix, and nothing lost: the next sync reads the same window.
            state = .idle
            return false
        } catch {
            state = .failed(String(localized: "Envoi Apple Santé impossible."))
            return false
        }
    }

    /// Health could not be read, as on a locked iPhone.
    private struct HealthReadUnavailable: Error {}

    private func scheduleResume(token: @escaping () async throws -> String) {
        guard resume == nil else { return }
        let delay = resumeDelay
        resume = Task { [weak self] in
            try? await Task.sleep(for: delay)
            guard let self, !Task.isCancelled else { return false }
            self.resume = nil
            return await self.send(token: token)
        }
    }

    private func sendDays(token: @escaping () async throws -> String) async throws -> Bool {
        let lastWeek = calendar.date(byAdding: .day, value: -Self.lookbackDays, to: now()) ?? now()
        let since = min(marker(.days) ?? lastWeek, lastWeek)
        var sent = sentDays()
        // The week is read again on every sync so a night filled late still arrives; a day the
        // server already has as it is now is not sent again (`docs/adr/0048`).
        let days = await reader.dailySummaries(since: since).filter { sent[$0.date] != Self.encoded($0) }
        var changed = false
        for batch in days.chunked(by: Self.dayBatch) {
            let updated = try await SharpitRetry.run {
                try await client.uploadHealth(batch, token: try await token())
            }
            changed = changed || updated > 0
            for day in batch { sent[day.date] = Self.encoded(day) }
            if let last = batch.last, let date = TrainingDayId.date(last.date) {
                setMarker(.days, max(marker(.days) ?? date, date))
            }
        }
        // Only the week is read again: older days are never compared, so they are not kept.
        let oldest = TrainingDayId.today(in: calendar, now: lastWeek)
        setSentDays(sent.filter { $0.key >= oldest })
        return changed
    }

    /// A day as it was sent: field order fixed so the same values always read the same.
    private static func encoded(_ day: HealthDailySummary) -> Data? {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        return try? encoder.encode(day)
    }

    static func sentDaysKey(userId: String) -> String { "appleHealthSentDays.\(userId)" }

    private func sentDays() -> [String: Data] {
        guard let userId else { return [:] }
        return defaults.dictionary(forKey: Self.sentDaysKey(userId: userId)) as? [String: Data] ?? [:]
    }

    private func setSentDays(_ days: [String: Data]) {
        guard let userId else { return }
        defaults.set(days, forKey: Self.sentDaysKey(userId: userId))
    }

    private func sendWorkouts(token: @escaping () async throws -> String) async throws -> Bool {
        let end = now()
        var windowStart = marker(.workouts) ?? calendar.date(byAdding: .day, value: -Self.lookbackDays, to: end) ?? end
        var changed = false
        // A month at a time: a year of workouts with their streams is too much to hold at once.
        while windowStart < end {
            let windowEnd = min(calendar.date(byAdding: .day, value: Self.workoutWindowDays, to: windowStart) ?? end, end)
            // A read that fails leaves the marker where it is: moving it past a window that
            // could not be read (the iPhone locked) lost that window's sessions for good.
            guard let workouts = try? await reader.workouts(endingIn: DateInterval(start: windowStart, end: windowEnd)) else {
                throw HealthReadUnavailable()
            }
            for batch in workouts.chunked(by: Self.workoutBatch) {
                let result = try await SharpitRetry.run {
                    try await client.uploadWorkouts(batch, token: try await token())
                }
                guard result.acceptsWorkouts else {
                    // Garmin or Strava owns sessions: do not advance the marker — when the
                    // server starts accepting again (unlink), these workouts are offered once more.
                    return changed
                }
                changed = changed || result.imported > 0
                if let last = batch.last { setMarker(.workouts, last.end) }
            }
            setMarker(.workouts, windowEnd)
            windowStart = windowEnd
        }
        return changed
    }

    private func setEnabled(_ value: Bool) {
        isEnabled = value
        guard let userId else { return }
        defaults.set(value, forKey: Self.enabledKey(userId: userId))
    }

    // MARK: - How far each kind was sent, per account

    enum Kind: String {
        case days
        case workouts
    }

    static func markerKey(_ kind: Kind, userId: String) -> String {
        "appleHealthSentThrough.\(kind.rawValue).\(userId)"
    }

    private func historyStart(days: Int) -> Date {
        calendar.date(byAdding: .day, value: -days, to: now()) ?? now()
    }

    /// Waits for a send under way — the first run holds the coach until the history is in — but
    /// never longer than `limit`: the week is written from what arrived.
    func waitForSend(upTo limit: Duration = .seconds(30)) async {
        let deadline = ContinuousClock.now + limit
        while isStarting || state == .sending, ContinuousClock.now < deadline {
            try? await Task.sleep(for: .milliseconds(300))
        }
    }

    /// The guest is gone without an account taking its place: its switch goes with it.
    static func forgetGuestSwitch(defaults: UserDefaults = .standard) {
        let guest = guestUserId
        for key in [enabledKey(userId: guest), sentDaysKey(userId: guest), markerKey(.days, userId: guest), markerKey(.workouts, userId: guest)] {
            defaults.removeObject(forKey: key)
        }
    }

    /// The account takes the switch its guest turned on. It is owed the year, not the guest's six
    /// weeks: the markers go back to the start, and the server skips what it already holds.
    static func handGuestSwitch(to userId: String, defaults: UserDefaults = .standard, now: Date = .now) {
        defer { forgetGuestSwitch(defaults: defaults) }
        guard defaults.bool(forKey: enabledKey(userId: guestUserId)), defaults.object(forKey: enabledKey(userId: userId)) == nil else { return }
        defaults.set(true, forKey: enabledKey(userId: userId))
        let start = Calendar.current.date(byAdding: .day, value: -historyDays, to: now) ?? now
        defaults.set(start, forKey: markerKey(.days, userId: userId))
        defaults.set(start, forKey: markerKey(.workouts, userId: userId))
    }

    private func marker(_ kind: Kind) -> Date? {
        guard let userId else { return nil }
        return defaults.object(forKey: Self.markerKey(kind, userId: userId)) as? Date
    }

    private func setMarker(_ kind: Kind, _ date: Date) {
        guard let userId else { return }
        defaults.set(date, forKey: Self.markerKey(kind, userId: userId))
    }
}

extension Array {
    /// The array in consecutive slices of at most `size`.
    nonisolated func chunked(by size: Int) -> [[Element]] {
        stride(from: 0, to: count, by: size).map { Array(self[$0..<Swift.min($0 + size, count)]) }
    }
}
