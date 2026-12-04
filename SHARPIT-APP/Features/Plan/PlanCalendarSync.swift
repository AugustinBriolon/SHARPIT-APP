import EventKit
import Foundation

/// One planned session as an event of the iPhone's calendar.
nonisolated struct PlanCalendarEvent: Equatable, Sendable {
    /// `sharpit://plan/session/<id>`: the event's key, and the link back to the session.
    let url: URL
    let title: String
    let start: Date
    let end: Date
    let isAllDay: Bool
    let notes: String?
}

/// What the calendar should hold — pure, so the rules are tested. A session with a time takes
/// its slot (its duration, an hour without one); a session without one is an all-day event.
/// Sessions done or linked to an activity stay: the calendar is a diary of the plan too — a done
/// session stands where the server put it, the day and time it was done, for as long as it took.
nonisolated enum PlanCalendarPlanner {
    /// How far ahead the plan is copied.
    static let horizonDays = 21
    /// How far back it is kept right: a session done on another day than planned moves there,
    /// often to a day already past — its event has to follow, and the planned one to go.
    static let lookbackDays = 7

    /// The minutes an event lasts: what the activity took once done, else what was planned.
    static func minutes(for session: V1PlannedSessionItem) -> Int {
        if let seconds = session.activity?.duration, seconds.isFinite, seconds >= 60 {
            return min(Int((seconds / 60).rounded()), 24 * 60)
        }
        return session.durationMin ?? defaultMinutes
    }
    static let defaultMinutes = 60

    static func url(for sessionId: String) -> URL {
        URL(string: "sharpit://plan/session/\(sessionId)")!
    }

    static func events(for sessions: [V1PlannedSessionItem], calendar: Calendar = .current) -> [PlanCalendarEvent] {
        sessions.compactMap { event(for: $0, calendar: calendar) }
    }

    private static func event(for session: V1PlannedSessionItem, calendar: Calendar) -> PlanCalendarEvent? {
        let day = calendar.startOfDay(for: session.date)
        let name = session.title ?? session.displayType
        let title = session.isKey ? String(localized: "\(name) · clé") : name
        let notes = [session.durationMin.map { "\($0) min" }, session.notes].compactMap { $0 }.joined(separator: "\n")
        let minutes = Self.minutes(for: session)
        if let clock = session.startTime.flatMap(Self.clock),
           let start = calendar.date(bySettingHour: clock.hour, minute: clock.minute, second: 0, of: day) {
            return PlanCalendarEvent(
                url: url(for: session.id), title: title, start: start,
                end: start.addingTimeInterval(TimeInterval(minutes * 60)), isAllDay: false,
                notes: notes.isEmpty ? nil : notes
            )
        }
        guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { return nil }
        return PlanCalendarEvent(
            url: url(for: session.id), title: title, start: day, end: next, isAllDay: true,
            notes: notes.isEmpty ? nil : notes
        )
    }

    private static func clock(_ value: String) -> (hour: Int, minute: Int)? {
        let parts = value.split(separator: ":").compactMap { Int($0) }
        guard parts.count >= 2, (0..<24).contains(parts[0]), (0..<60).contains(parts[1]) else { return nil }
        return (parts[0], parts[1])
    }
}

/// Apple Calendar: busy upload when enabled; EventKit write as soon as it is linked, for every athlete (ADR 0016).
@MainActor
final class AppleCalendarSync {
    private var lastUploadedBusy: [V1CalendarBusyInterval]?
    static let shared = AppleCalendarSync()

    static let providerId = "apple-calendar"
    static let calendarClassId = "calendar"
    static let enabledKey = "planCalendarSync.enabled"
    static let writeCalendarIdKey = "appleCalendar.writeCalendarId"
    static let syncedSessionIdsKey = "appleCalendar.syncedSessionIds"
    static let clearedSessionIdsKey = "appleCalendar.clearedSessionIds"
    static let skipApplyUntilKey = "appleCalendar.skipApplySessionUntil"
    /// Where each session's event was last written (its start, seconds since 1970): what tells
    /// an event the athlete moved from a session the plan moved.
    static let writtenStartsKey = "appleCalendar.writtenStarts"
    private static let skipApplyTTL: TimeInterval = 5 * 60
    private static let legacyCalendarIdKey = "planCalendarSync.calendarId"
    static let calendarTitle = "SharpIt"

    private let store = EKEventStore()
    private let defaults: UserDefaults
    private let calendar: Calendar
    /// Replaces the EventKit prompt in tests, where the simulator never grants it.
    private let accessRequest: (() async -> Bool)?

    init(
        defaults: UserDefaults = .standard,
        calendar: Calendar = .current,
        accessRequest: (() async -> Bool)? = nil
    ) {
        self.defaults = defaults
        self.calendar = calendar
        self.accessRequest = accessRequest
        migrateWriteCalendarIdIfNeeded()
    }

    var isEnabled: Bool { defaults.bool(forKey: Self.enabledKey) }

    var writeCalendarIdentifier: String? {
        get { defaults.string(forKey: Self.writeCalendarIdKey) }
        set {
            if let newValue {
                defaults.set(newValue, forKey: Self.writeCalendarIdKey)
            } else {
                defaults.removeObject(forKey: Self.writeCalendarIdKey)
            }
        }
    }

    static let legacyMigrationDoneKey = "appleCalendar.legacyMigrationDone"

    /// EventKit full access — does not touch legacy `planCalendarSync.enabled`.
    func requestAccess() async -> Bool {
        if let accessRequest { return await accessRequest() }
        if EKEventStore.authorizationStatus(for: .event) == .fullAccess { return true }
        return (try? await store.requestFullAccessToEvents()) ?? false
    }

    /// Writable calendars on this iPhone (after EventKit access).
    func writableCalendars() -> [EKCalendar] {
        guard EKEventStore.authorizationStatus(for: .event) == .fullAccess else { return [] }
        return store.calendars(for: .event).filter(\.allowsContentModifications)
    }

    func selectedWriteCalendarTitle() -> String? {
        guard let id = writeCalendarIdentifier else { return nil }
        return writableCalendars().first(where: { $0.calendarIdentifier == id })?.title
    }

    /// Athletes who used Paramètres › Calendrier de l'iPhone: link on the web, keep the SharpIt calendar id.
    @discardableResult
    func migrateLegacyPlanCalendarSync(calendarLinker: any AppleCalendarLinking, token: String) async -> Bool {
        guard !defaults.bool(forKey: Self.legacyMigrationDoneKey) else { return false }
        guard defaults.bool(forKey: Self.enabledKey) else {
            defaults.set(true, forKey: Self.legacyMigrationDoneKey)
            return false
        }
        migrateWriteCalendarIdIfNeeded()
        guard await requestAccess() else { return false }
        do {
            try await SharpitRetry.run {
                try await calendarLinker.linkAppleCalendar(true, token: token)
            }
        } catch {
            return false
        }
        defaults.set(true, forKey: Self.legacyMigrationDoneKey)
        defaults.set(false, forKey: Self.enabledKey)
        return true
    }

    /// Asks iOS for the calendar, then turns the copy on. False when the athlete refused.
    func enable() async -> Bool {
        let granted = await requestAccess()
        defaults.set(granted, forKey: Self.enabledKey)
        return granted
    }

    /// Turns the copy off and removes the SharpIt calendar with every event it held.
    func disable() {
        defaults.set(false, forKey: Self.enabledKey)
        if let calendar = existingWriteCalendar(), calendar.title == Self.calendarTitle {
            try? store.removeCalendar(calendar, commit: true)
        }
        defaults.removeObject(forKey: Self.legacyCalendarIdKey)
        defaults.removeObject(forKey: Self.syncedSessionIdsKey)
        defaults.removeObject(forKey: Self.skipApplyUntilKey)
        defaults.removeObject(forKey: Self.writtenStartsKey)
    }

    func refresh(
        plan: any PlannedSessionServing,
        tokenProvider: () async throws -> String,
        sourcePrefsClient: any SourcePrefsServing = SharpitClient(),
        sessionWriter: (any PlannedSessionMutating)? = nil,
        busyClient: (any AppleCalendarBusyServing)? = nil,
        calendarLinker: (any AppleCalendarLinking)? = nil,
        now: Date = .now
    ) async {
        guard EKEventStore.authorizationStatus(for: .event) == .fullAccess else { return }
        let today = calendar.startOfDay(for: now)
        let end = calendar.date(byAdding: .day, value: PlanCalendarPlanner.horizonDays, to: today) ?? now
        // The plan is kept right a week back as well; the busy slots only matter ahead.
        let start = calendar.date(byAdding: .day, value: -PlanCalendarPlanner.lookbackDays, to: today) ?? today
        do {
            let token = try await tokenProvider()
            let prefsAnswer = try await sourcePrefsClient.sourcePrefs(token: token)
            if Self.shouldUploadBusy(prefs: prefsAnswer.prefs, connected: prefsAnswer.connected) {
                await uploadBusy(from: today, to: end, client: busyClient, token: token)
            }
            guard Self.shouldWrite(connected: prefsAnswer.connected) else { return }
            if Self.serverWritesGoogle(prefs: prefsAnswer.prefs, connected: prefsAnswer.connected) {
                // The plan is already in Google; a second copy here doubled every session.
                if let writeCalendar = existingWriteCalendar() {
                    try? apply([], to: writeCalendar, from: start, to: end, preserveSessionIds: [])
                }
                return
            }
            guard let sessionWriter else { return }
            _ = try? await calendarLinker?.linkAppleCalendar(true, token: token)
            var sessions = try await plan.plannedSessions(from: start, to: end, token: token)
            guard let writeCalendar = writeCalendar() else { return }
            let pull = await pullBack(
                sessions: sessions,
                writeCalendar: writeCalendar,
                from: start,
                to: end,
                writer: sessionWriter,
                token: token
            )
            sessions = pull.sessions
            let clearedAfterUnlinkIds = AppleCalendarPull.clearedAfterUnlinkIds(
                stored: pull.clearedSessionIds,
                sessions: sessions
            )
            persistClearedSessionIds(clearedAfterUnlinkIds)
            let wanted = PlanCalendarPlanner.events(for: sessions, calendar: calendar)
                .filter { event in
                    guard let id = AppleCalendarPull.sessionId(fromSharpitURL: event.url) else { return true }
                    if pull.skipApplySessionIds.contains(id) { return false }
                    return AppleCalendarPull.shouldWriteSessionToCalendar(
                        sessionId: id,
                        clearedAfterUnlinkIds: clearedAfterUnlinkIds
                    )
                }
            do {
                try apply(wanted, to: writeCalendar, from: start, to: end, preserveSessionIds: pull.skipApplySessionIds)
                persistSyncedSessionIds(pull.syncedSessionIds, afterWriting: wanted)
                persistWrittenStarts(afterWriting: wanted, keeping: pull.skipApplySessionIds)
            } catch {
                SharpitWriteFailures.shared.report(String(localized: "Calendrier : mise à jour impossible. Réessaie plus tard."))
            }
        } catch {
            // Offline or signed out: the calendar keeps what it holds.
        }
    }

    /// Linked is enough: no Pro, no primary — the plan is the athlete's own data (ADR 0016).
    static func shouldWrite(connected: [String]) -> Bool {
        connected.contains(providerId)
    }

    /// Google primary for the calendar: the server writes the plan there (`shouldSyncGoogleCalendarWrites`).
    static func serverWritesGoogle(prefs: V1SourcePrefs, connected: [String]) -> Bool {
        let sources = prefs.sources(for: calendarClassId)
        return connected.contains("google") && sources.primary == "google" && sources.enabled.contains("google")
    }

    static func shouldUploadBusy(prefs: V1SourcePrefs, connected: [String]) -> Bool {
        connected.contains(providerId) && prefs.sources(for: calendarClassId).enabled.contains(providerId)
    }

    private struct PullBackResult {
        var sessions: [V1PlannedSessionItem]
        var skipApplySessionIds: Set<String>
        var syncedSessionIds: Set<String>
        var clearedSessionIds: Set<String>
    }

    private func pullBack(
        sessions: [V1PlannedSessionItem],
        writeCalendar: EKCalendar,
        from start: Date,
        to end: Date,
        writer: any PlannedSessionMutating,
        token: String
    ) async -> PullBackResult {
        let allCalendars = store.calendars(for: .event)
        let allPredicate = store.predicateForEvents(withStart: start, end: end, calendars: allCalendars)
        let writeCalendarId = writeCalendar.calendarIdentifier
        let eventsEverywhere = Dictionary(
            store.events(matching: allPredicate).compactMap { event in event.url.map { ($0, event) } },
            uniquingKeysWith: { a, b in
                if a.calendar.calendarIdentifier == writeCalendarId { return a }
                if b.calendar.calendarIdentifier == writeCalendarId { return b }
                return a
            }
        )
        let writePredicate = store.predicateForEvents(withStart: start, end: end, calendars: [writeCalendar])
        let onWriteCalendar = Set(
            store.events(matching: writePredicate).compactMap { event in event.url.flatMap(AppleCalendarPull.sessionId(fromSharpitURL:)) }
        )
        var syncedSessionIds = Set(defaults.stringArray(forKey: Self.syncedSessionIdsKey) ?? [])
        var clearedSessionIds = Set(defaults.stringArray(forKey: Self.clearedSessionIdsKey) ?? [])
        var skipApplySessionIds = loadSkipApplySessionIds()
        let writtenStarts = (defaults.dictionary(forKey: Self.writtenStartsKey) as? [String: Double]) ?? [:]
        var updated = sessions
        for (index, session) in sessions.enumerated() {
            let url = PlanCalendarPlanner.url(for: session.id)
            guard let ekEvent = eventsEverywhere[url] else {
                if AppleCalendarPull.shouldClearScheduleAfterCalendarDelete(
                    wasOnWriteCalendar: onWriteCalendar.contains(session.id),
                    wasSyncedBefore: syncedSessionIds.contains(session.id)
                ) {
                    skipApplySessionIds.insert(session.id)
                    do {
                        updated[index] = try await writer.updateSession(
                            id: session.id,
                            fields: AppleCalendarPull.clearScheduleFields(),
                            token: token
                        )
                        syncedSessionIds.remove(session.id)
                        clearedSessionIds.insert(session.id)
                        clearSkipApply(sessionId: session.id)
                    } catch {
                        markSkipApply(sessionId: session.id)
                    }
                }
                continue
            }
            // The plan moved, not the event: the copy below puts the event where the plan says.
            // Without this the old slot won, and a session moved in the app — or by the server,
            // once done on another day — was sent back to where it had been.
            guard AppleCalendarPull.eventWasMoved(
                event: ekEvent.startDate,
                lastWritten: writtenStarts[session.id].map(Date.init(timeIntervalSince1970:))
            ) else { continue }
            guard let planStart = AppleCalendarPull.planStart(for: session, calendar: calendar) else { continue }
            let resolved = AppleCalendarPull.resolveStart(plan: planStart, event: ekEvent.startDate)
            guard AppleCalendarPull.scheduleDiffers(plan: planStart, resolved: resolved) else { continue }
            let fields = AppleCalendarPull.patchFields(
                matching: resolved,
                isAllDay: ekEvent.isAllDay,
                calendar: calendar
            )
            guard !fields.isEmpty else { continue }
            do {
                updated[index] = try await writer.updateSession(id: session.id, fields: fields, token: token)
                clearSkipApply(sessionId: session.id)
            } catch {
                skipApplySessionIds.insert(session.id)
                markSkipApply(sessionId: session.id)
            }
        }
        return PullBackResult(
            sessions: updated,
            skipApplySessionIds: skipApplySessionIds,
            syncedSessionIds: syncedSessionIds,
            clearedSessionIds: clearedSessionIds
        )
    }

    private func loadSkipApplySessionIds(now: Date = .now) -> Set<String> {
        guard let raw = defaults.dictionary(forKey: Self.skipApplyUntilKey) as? [String: Double] else { return [] }
        let nowTs = now.timeIntervalSince1970
        var active = Set<String>()
        var pruned: [String: Double] = [:]
        for (sessionId, expiry) in raw where expiry > nowTs {
            active.insert(sessionId)
            pruned[sessionId] = expiry
        }
        if pruned.count != raw.count {
            defaults.set(pruned, forKey: Self.skipApplyUntilKey)
        }
        return active
    }

    private func markSkipApply(sessionId: String, now: Date = .now) {
        var raw = (defaults.dictionary(forKey: Self.skipApplyUntilKey) as? [String: Double]) ?? [:]
        raw[sessionId] = now.addingTimeInterval(Self.skipApplyTTL).timeIntervalSince1970
        defaults.set(raw, forKey: Self.skipApplyUntilKey)
    }

    private func clearSkipApply(sessionId: String) {
        guard var raw = defaults.dictionary(forKey: Self.skipApplyUntilKey) as? [String: Double] else { return }
        raw.removeValue(forKey: sessionId)
        if raw.isEmpty {
            defaults.removeObject(forKey: Self.skipApplyUntilKey)
        } else {
            defaults.set(raw, forKey: Self.skipApplyUntilKey)
        }
    }

    private func persistSyncedSessionIds(_ baseline: Set<String>, afterWriting wanted: [PlanCalendarEvent]) {
        var ids = baseline
        for event in wanted {
            if let id = AppleCalendarPull.sessionId(fromSharpitURL: event.url) {
                ids.insert(id)
            }
        }
        defaults.set(Array(ids), forKey: Self.syncedSessionIdsKey)
    }

    /// Only the sessions in the window are kept, so the record never grows; a session whose
    /// pull-back is still owed keeps its old mark, or the move would be forgotten.
    private func persistWrittenStarts(afterWriting wanted: [PlanCalendarEvent], keeping kept: Set<String>) {
        let previous = (defaults.dictionary(forKey: Self.writtenStartsKey) as? [String: Double]) ?? [:]
        var starts = previous.filter { kept.contains($0.key) }
        for event in wanted {
            if let id = AppleCalendarPull.sessionId(fromSharpitURL: event.url) {
                starts[id] = event.start.timeIntervalSince1970
            }
        }
        defaults.set(starts, forKey: Self.writtenStartsKey)
    }

    private func persistClearedSessionIds(_ ids: Set<String>) {
        if ids.isEmpty {
            defaults.removeObject(forKey: Self.clearedSessionIdsKey)
        } else {
            defaults.set(Array(ids), forKey: Self.clearedSessionIdsKey)
        }
    }

    private func uploadBusy(
        from start: Date,
        to end: Date,
        client: (any AppleCalendarBusyServing)?,
        token: String
    ) async {
        guard let client else { return }
        let intervals = busyIntervals(from: start, to: end)
        // Sent again only when the calendar changed: the copy ran on every beat of the plan.
        guard !intervals.isEmpty, intervals != lastUploadedBusy else { return }
        do {
            try await client.uploadAppleCalendarBusy(intervals, token: token)
            lastUploadedBusy = intervals
        } catch {
            // Background upkeep the athlete never asked for: the coach keeps the last copy
            // and the next beat sends again. It used to raise a toast on every beat.
        }
    }

    /// A calendar event as the server takes it: one with no length (a reminder-like event) is
    /// left out — the server refused the whole upload for a single such event.
    nonisolated static func busyInterval(start: Date, end: Date) -> V1CalendarBusyInterval? {
        guard end > start else { return nil }
        return V1CalendarBusyInterval(start: APIDate.string(from: start), end: APIDate.string(from: end))
    }

    /// The coming events of every calendar, as the trip finder reads them (`CalendarTripDetector`).
    /// Nothing without full access: the finder then proposes nothing.
    func upcomingEventFacts(days: Int = CalendarTripDetector.horizonDays, now: Date = .now) -> [CalendarEventFacts] {
        guard EKEventStore.authorizationStatus(for: .event) == .fullAccess else { return [] }
        let end = Calendar.current.date(byAdding: .day, value: days, to: now) ?? now
        let predicate = store.predicateForEvents(withStart: now, end: end, calendars: store.calendars(for: .event))
        return store.events(matching: predicate).prefix(2_000).map { event in
            CalendarEventFacts(
                id: event.calendarItemIdentifier,
                title: event.title ?? "",
                location: event.location,
                placeName: event.structuredLocation?.title,
                start: event.startDate,
                end: event.endDate,
                isAllDay: event.isAllDay,
                isRecurring: event.hasRecurrenceRules,
                isSharpit: event.url.flatMap(AppleCalendarPull.sessionId(fromSharpitURL:)) != nil
            )
        }
    }

    private func busyIntervals(from start: Date, to end: Date) -> [V1CalendarBusyInterval] {
        let calendars = store.calendars(for: .event)
        let predicate = store.predicateForEvents(withStart: start, end: end, calendars: calendars)
        let capped = store.events(matching: predicate).prefix(2_000)
        return capped.compactMap { Self.busyInterval(start: $0.startDate, end: $0.endDate) }
    }

    private func apply(
        _ wanted: [PlanCalendarEvent],
        to calendar: EKCalendar,
        from start: Date,
        to end: Date,
        preserveSessionIds: Set<String>
    ) throws {
        let predicate = store.predicateForEvents(withStart: start, end: end, calendars: [calendar])
        // Only SharpIt's own events: the chosen calendar may be the athlete's, full of linked meetings.
        var existing = Dictionary(
            store.events(matching: predicate).compactMap { event in
                event.url.flatMap { AppleCalendarPull.sessionId(fromSharpitURL: $0) == nil ? nil : ($0, event) }
            },
            uniquingKeysWith: { first, _ in first }
        )
        for event in wanted {
            let target = existing.removeValue(forKey: event.url) ?? EKEvent(eventStore: store)
            target.calendar = calendar
            target.url = event.url
            target.title = event.title
            target.startDate = event.start
            target.endDate = event.end
            target.isAllDay = event.isAllDay
            target.notes = event.notes
            try store.save(target, span: .thisEvent, commit: false)
        }
        for stale in existing.values {
            if let url = stale.url, AppleCalendarPull.retainEventDuringSkipApply(url: url, preserveSessionIds: preserveSessionIds) {
                continue
            }
            try store.remove(stale, span: .thisEvent, commit: false)
        }
        try store.commit()
    }

    private func migrateWriteCalendarIdIfNeeded() {
        guard writeCalendarIdentifier == nil,
              let legacy = defaults.string(forKey: Self.legacyCalendarIdKey)
        else { return }
        writeCalendarIdentifier = legacy
    }

    private func existingWriteCalendar() -> EKCalendar? {
        writeCalendarIdentifier.flatMap { store.calendar(withIdentifier: $0) }
    }

    private func writeCalendar() -> EKCalendar? {
        if let calendar = existingWriteCalendar() { return calendar }
        let calendar = EKCalendar(for: .event, eventStore: store)
        calendar.title = Self.calendarTitle
        guard let source = store.defaultCalendarForNewEvents?.source ?? store.sources.first(where: { $0.sourceType == .local })
        else { return nil }
        calendar.source = source
        do {
            try store.saveCalendar(calendar, commit: true)
            writeCalendarIdentifier = calendar.calendarIdentifier
            defaults.removeObject(forKey: Self.legacyCalendarIdKey)
            return calendar
        } catch {
            return nil
        }
    }
}

typealias PlanCalendarSync = AppleCalendarSync
