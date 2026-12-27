import Observation
import SwiftUI

/// The plan, one week per page.
///
/// Weeks are addressed by an offset from the current one rather than by a mutable start
/// date. A page in the pager is then a stable identity — page 3 is always three weeks
/// ahead — and swiping, tapping "Aujourd'hui" and picking a date in the calendar all
/// reduce to one operation: set `selectedOffset`.
@MainActor
@Observable
final class PlanStore {
    enum Phase {
        case loading
        case loaded([PlanEntry])
        case error(String)
        case unauthorized
    }

    /// Half a year either side of today. Bounded so the pager stays a fixed set of pages
    /// instead of an infinite one, which is where paging bugs live.
    static let offsets: ClosedRange<Int> = -SharpitWeeks.historyWeeks...26

    let weekCalendar = SharpitWeeks(offsets: PlanStore.offsets)

    var selectedOffset = 0
    /// A day the strip asked the list to scroll to. Consumed by the visible page.
    var scrollTarget: Date?

    private var weeks: [Int: Phase] = [:]
    /// The weeks the server answered this launch. A week painted from the iPhone's copy is not
    /// one of them: it is shown, and still read.
    @ObservationIgnored private var freshOffsets: Set<Int> = []
    /// Each week as last answered, read from the iPhone once and only when its page is drawn.
    @ObservationIgnored private var storedWeeks: [Int: [PlanEntry]?] = [:]
    /// The planned sessions last read for this week and the two after, for the iPhone's search.
    @ObservationIgnored fileprivate var spotlightWeeks: [Int: [V1PlannedSessionItem]] = [:]

    private let client: any PlannedSessionServing
    private let activityClient: any ActivityServing
    private let tokenProvider: () async throws -> String
    private var calendar: Calendar { weekCalendar.calendar }

    init(
        client: any PlannedSessionServing,
        activityClient: any ActivityServing,
        tokenProvider: @escaping () async throws -> String
    ) {
        self.client = client
        self.activityClient = activityClient
        self.tokenProvider = tokenProvider
    }

    // MARK: - Weeks

    func weekStart(forOffset offset: Int) -> Date {
        weekCalendar.weekStart(forOffset: offset)
    }

    /// The offset of the week containing `day`, clamped to the pager's range.
    func offset(forWeekContaining day: Date) -> Int {
        weekCalendar.offset(forWeekContaining: day)
    }

    var weekStart: Date { weekStart(forOffset: selectedOffset) }

    func weekDays(forOffset offset: Int) -> [Date] {
        weekCalendar.weekDays(forOffset: offset)
    }

    var weekDays: [Date] { weekDays(forOffset: selectedOffset) }

    var isCurrentWeek: Bool { selectedOffset == 0 }

    /// The range the calendar sheet may pick from — the pager's own bounds.
    var selectableDates: ClosedRange<Date> { weekCalendar.selectableDates }

    // MARK: - Navigation

    func showWeek(containing day: Date) {
        selectedOffset = offset(forWeekContaining: day)
    }

    func goToToday() {
        selectedOffset = 0
    }

    // MARK: - Reading

    /// A week not read yet this launch shows what the iPhone kept of it rather than a skeleton.
    func phase(forOffset offset: Int) -> Phase {
        if let phase = weeks[offset] { return phase }
        return storedEntries(forOffset: offset).map(Phase.loaded) ?? .loading
    }

    private func storedEntries(forOffset offset: Int) -> [PlanEntry]? {
        if let known = storedWeeks[offset] { return known }
        let start = weekStart(forOffset: offset)
        var entries: [PlanEntry]?
        if let end = calendar.date(byAdding: .day, value: 6, to: start),
           let nextWeek = calendar.date(byAdding: .day, value: 7, to: start),
           let planned = client.storedPlannedSessions(from: start, to: end) {
            entries = PlanEntryBuilder.entries(
                planned: planned,
                activities: (activityClient.storedActivities(from: start, to: nextWeek) ?? [])
                    .filter { $0.date >= start && $0.date < nextWeek },
                calendar: calendar
            )
        }
        storedWeeks[offset] = .some(entries)
        return entries
    }

    var phase: Phase { phase(forOffset: selectedOffset) }

    func entries(on day: Date, from entries: [PlanEntry]) -> [PlanEntry] {
        entries.filter { calendar.isDate($0.date, inSameDayAs: day) }
    }

    /// What the strip shows for `day`, if that day's week has loaded.
    ///
    /// Takes the offset rather than reading the selection, because the strip pages the
    /// same weeks as the content: a neighbouring page must draw its own dots while it
    /// scrolls past, not the selected week's.
    func status(on day: Date, offset: Int) -> PlanDayStatus? {
        guard case .loaded(let entries) = phase(forOffset: offset) else { return nil }
        return PlanDayStatus.status(of: self.entries(on: day, from: entries))
    }

    func status(on day: Date) -> PlanDayStatus? {
        status(on: day, offset: selectedOffset)
    }

    /// Next actionable session in the visible week: today or later, and still to be done.
    /// Never highlights the past, and never a session already absorbed by an activity.
    func focusSession(from entries: [PlanEntry], now: Date = Date()) -> PlanSelection? {
        let startOfToday = calendar.startOfDay(for: now)
        return entries
            .compactMap { entry -> PlanSelection? in
                switch entry {
                case .planned(let session): .session(session)
                case .brick(let brick) where !brick.isMissed: .brick(brick)
                default: nil
                }
            }
            .filter { $0.date >= startOfToday }
            .sorted { lhs, rhs in
                if calendar.isDateInToday(lhs.date) != calendar.isDateInToday(rhs.date) {
                    return calendar.isDateInToday(lhs.date)
                }
                return lhs.date < rhs.date
            }
            .first
    }

    // MARK: - Local edits

    /// The athlete's own change, on screen before the server has it. The reload that follows
    /// every write replaces it with the truth, so nothing here has to be undone by hand.
    func showRemoved(sessionId: String) {
        withAnimation(SharpitMotion.reveal) {
            for (offset, phase) in weeks {
                guard case .loaded(let entries) = phase else { continue }
                let kept = entries.filter { !$0.isPrescription(id: sessionId) }
                if kept.count != entries.count { weeks[offset] = .loaded(kept) }
            }
        }
    }

    /// Shows a session edited or added, in the week its day falls in.
    func show(_ session: V1PlannedSessionItem, now: Date = Date()) {
        showRemoved(sessionId: session.id)
        let offset = offset(forWeekContaining: session.date)
        guard case .loaded(let entries) = weeks[offset] else { return }
        let isPast = calendar.startOfDay(for: session.date) < calendar.startOfDay(for: now)
        let entry: PlanEntry = isPast ? .missed(session) : .planned(session)
        withAnimation(SharpitMotion.reveal) {
            weeks[offset] = .loaded((entries + [entry]).sorted { $0.date < $1.date })
        }
    }

    // MARK: - Loading

    /// Loads the selected week, then its neighbours, so a swipe lands on content instead
    /// of a skeleton.
    func loadAroundSelection() async {
        await load(offset: selectedOffset)
        await loadBeside(selectedOffset)
    }

    func load() async {
        await reload()
    }

    /// Re-fetches the target date's week and selection forcefully, clearing client caches.
    func reload(around date: Date? = nil) async {
        await activityClient.invalidateActivities()
        let targetOffset = date.map { offset(forWeekContaining: $0) } ?? selectedOffset
        await load(offset: targetOffset, force: true)
        if targetOffset != selectedOffset {
            await load(offset: selectedOffset, force: true)
        }
        await loadBeside(targetOffset, force: true)
    }

    /// The weeks on either side, together.
    private func loadBeside(_ offset: Int, force: Bool = false) async {
        async let before: Void = loadIfHeld(offset - 1, force: force)
        async let after: Void = loadIfHeld(offset + 1, force: force)
        _ = await (before, after)
    }

    private func loadIfHeld(_ offset: Int, force: Bool) async {
        if Self.offsets.contains(offset) { await load(offset: offset, force: force) }
    }

    /// Marks for the month view, across every week the pager holds — not only the weeks
    /// already loaded: a day with an activity is filled, a planned day still ahead is a
    /// ring, a planned day gone by without one is muted. The same shapes as the strip.
    func calendarMarks(now: Date = Date()) async -> [Date: SharpitCalendarMark] {
        guard let token = try? await tokenProvider() else { return [:] }
        let range = selectableDates
        async let planned = try? client.plannedSessions(from: range.lowerBound, to: range.upperBound, token: token)
        let end = calendar.date(byAdding: .day, value: 1, to: range.upperBound)
        async let recorded = try? activityClient.activities(from: range.lowerBound, to: end, token: token)
        return Self.calendarMarks(
            planned: (await planned ?? []).map(\.date),
            activities: (await recorded ?? []).map(\.date),
            calendar: calendar,
            now: now
        )
    }

    nonisolated static func calendarMarks(
        planned: [Date],
        activities: [Date],
        calendar: Calendar,
        now: Date
    ) -> [Date: SharpitCalendarMark] {
        let today = calendar.startOfDay(for: now)
        var marks: [Date: SharpitCalendarMark] = [:]
        for date in planned {
            let day = calendar.startOfDay(for: date)
            marks[day] = day >= today ? .ring : .muted
        }
        for date in activities {
            marks[calendar.startOfDay(for: date)] = .filled
        }
        return marks
    }

    func load(offset: Int, force: Bool = false) async {
        if !force, freshOffsets.contains(offset) { return }
        if force {
            await activityClient.invalidateActivities()
        }
        // The kept week becomes the week on screen, so an edit made before the answer lands on it.
        if weeks[offset] == nil, let stored = storedEntries(forOffset: offset) {
            weeks[offset] = .loaded(stored)
        }

        let start = weekStart(forOffset: offset)
        guard let end = calendar.date(byAdding: .day, value: 6, to: start),
              let nextWeek = calendar.date(byAdding: .day, value: 7, to: start)
        else { return }

        do {
            let token = try await tokenProvider()
            async let planned = client.plannedSessions(from: start, to: end, token: token)
            // The week's activities carry their own link back to the plan, so the merge
            // needs no extra endpoint. A failure here degrades to the prescription alone
            // rather than emptying the week.
            async let recorded = try? activityClient.activities(from: start, to: nextWeek, token: token)

            let plannedSessions = try await planned
            // The weeks just ahead are what the iPhone's search should find.
            if (0...2).contains(offset) { SpotlightIndex.indexPlan(plannedSessionsAhead(adding: plannedSessions, at: offset)) }
            let entries = PlanEntryBuilder.entries(
                planned: plannedSessions,
                // Filtered again: a server that ignores the window still answers with the week only.
                activities: (await recorded ?? []).filter { $0.date >= start && $0.date < nextWeek },
                calendar: calendar
            )
            freshOffsets.insert(offset)
            // The same week as the one shown is not swapped in: nothing would move, and a list
            // replaced under the finger loses its scroll.
            if case .loaded(let shown) = weeks[offset], shown == entries { return }
            withAnimation(SharpitMotion.fade) {
                weeks[offset] = .loaded(entries)
            }
        } catch is CancellationError {
        } catch let error as SharpitAPIError where error == .unauthorized {
            weeks[offset] = .unauthorized
        } catch {
            // A week already on screen stays; the toast says it could not be read again.
            if case .loaded = weeks[offset] {
                SharpitWriteFailures.shared.reportStaleRead(
                    SharpitErrorGuidance.message(for: error, subject: String(localized: "Le plan"))
                )
                return
            }
            weeks[offset] = .error(error.localizedDescription)
        }
    }
}

extension PlanStore {
    /// The three weeks from this one, each the latest read: the index is replaced whole, so a
    /// week read alone must not drop the others' sessions.
    fileprivate func plannedSessionsAhead(adding sessions: [V1PlannedSessionItem], at offset: Int) -> [V1PlannedSessionItem] {
        spotlightWeeks[offset] = sessions
        return (0...2).flatMap { spotlightWeeks[$0] ?? [] }
    }
}

private extension PlanEntry {
    /// A session still to do (or missed) — the only kind the athlete edits by hand.
    func isPrescription(id: String) -> Bool {
        switch self {
        case .planned(let session), .missed(let session): session.id == id
        default: false
        }
    }
}
