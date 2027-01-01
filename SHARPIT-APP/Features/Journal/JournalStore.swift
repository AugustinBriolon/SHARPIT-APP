import Foundation
import Observation
import SwiftData

/// One day's answers as a page draws them: the row, what the devices measured, the check-in's mood.
struct JournalDayRead {
    var entry: V1DayJournalEntry
    var checklist: [V1JournalAutoChecklistItem] = []
    var checkinMoodLabel: String?

    var moodLabel: String? { entry.moodLabel ?? checkinMoodLabel }
}

/// The day's journal and the preferences that decide what it asks for.
///
/// The athlete never saves: a tap is the answer. Writes are debounced so cycling a
/// signal through its three states costs one request instead of three.
@MainActor
@Observable
final class JournalStore {
    enum Phase: Equatable {
        case loading
        case ready
        case failed(String)
    }

    private(set) var phase: Phase = .loading
    /// The preferences are known, so the rows the journal shows are too: a day not read yet
    /// is drawn as those rows with only their values pending, never the whole skeleton again.
    private(set) var hasReadPrefs = false
    /// The day's answers are on their way: the rows stand, their values are drawn redacted.
    private(set) var isReadingDay = false
    /// The shown day is still being read or refreshed: a seal that appears meanwhile was earned
    /// before, so it is drawn without its arrival.
    private(set) var isSettlingDay = false
    /// The days read this launch, so a day turned back to opens at once, like Résumé's.
    @ObservationIgnored private var dayReads: [String: JournalDayRead] = [:]
    private(set) var entry: V1DayJournalEntry
    private(set) var prefs: JournalPrefs = .empty
    private(set) var isPro = false
    /// The derived lines, read-only and possibly empty: the checklist is a reading of the
    /// day's devices, so its absence never stops the athlete recording their own answers.
    private(set) var checklist: [V1JournalAutoChecklistItem] = []
    /// Set when a write did not land. The answer stays on screen either way — losing
    /// what the athlete just tapped would be worse than showing it unsaved.
    private(set) var saveFailure: String?
    private(set) var selectedDate: Date
    private(set) var completedDayIds: Set<String> = []
    /// The answers this iPhone kept of the days before, as the page opened: what is taken together is read in them.
    @ObservationIgnored private(set) var keptAnswers: [[String: JournalFactorState]] = []
    /// Which days hold an answer, read across the picker's history; nil without a data-days reader.
    private let answeredDays: DataDaysMarker?
    /// The mood of the day's morning check-in, where the journal's mood actually lives: the
    /// journal row only echoes it when the check-in was made from the journal.
    private(set) var checkinMoodLabel: String?
    private let fetchCheckinMood: (@Sendable (_ trainingDayId: String, _ token: String) async throws -> String?)?

    private let client: any JournalServing
    private let tokenProvider: () async throws -> String
    private let saveDelay: Duration
    /// Optional so a preview or a test can run without a store, as `TodayStore` does.
    private let modelContext: ModelContext?
    @ObservationIgnored private var pendingSave: Task<Void, Never>?
    @ObservationIgnored private var saveChain: Task<Void, Never>?
    /// Bumped on every local edit, so a save can tell whether the athlete tapped again
    /// while its request was in flight.
    @ObservationIgnored private var localRevision = 0

    init(
        client: any JournalServing,
        tokenProvider: @escaping () async throws -> String,
        trainingDayId: String = TrainingDayId.today(),
        saveDelay: Duration = .milliseconds(700),
        modelContext: ModelContext? = nil,
        journalDays: (@Sendable (_ from: String, _ to: String, _ token: String) async throws -> [String])? = nil,
        checkinMood: (@Sendable (_ trainingDayId: String, _ token: String) async throws -> String?)? = nil
    ) {
        self.fetchCheckinMood = checkinMood
        self.answeredDays = journalDays.map { DataDaysMarker(tokenProvider: tokenProvider, fetch: $0) }
        self.client = client
        self.tokenProvider = tokenProvider
        self.saveDelay = saveDelay
        self.modelContext = modelContext
        self.selectedDate = TrainingDayId.date(trainingDayId) ?? .now
        entry = V1DayJournalEntry(trainingDayId: trainingDayId)
        loadCompletedDayIds()
    }

    // MARK: Reading

    func load() async {
        // Paint the last day the app saw before asking the network, so the journal opens on
        // content. The cache is never the truth — every answer still goes to the server — it
        // only decides what fills the screen while the request is in flight.
        let hadCache = hydrateFromCache()
        if !hadCache, phase != .ready { phase = .loading }
        isSettlingDay = true
        defer { isSettlingDay = false }
        // What the journal asks for hardly changes: its rows stand at once.
        if !hasReadPrefs, let kept = await SharpitLastAnswer.recalled({ try await client.journalPrefs(token: "") }) {
            (prefs, isPro) = kept
            hasReadPrefs = true
        }
        do {
            let token = try await tokenProvider()
            async let prefsResult = SharpitLastAnswer.keeping { [client] in try await client.journalPrefs(token: token) }
            async let entryResult = client.dayJournal(
                trainingDayId: entry.trainingDayId,
                token: token
            )
            let (loadedPrefs, loadedIsPro) = try await prefsResult
            entry = try await entryResult
            prefs = loadedPrefs
            isPro = loadedIsPro
            hasReadPrefs = true
            phase = .ready
            // After the preferences, because they decide whether it is worth asking.
            await loadDerived(token: token)
            persistCache()
            prefetchNeighbors(of: entry.trainingDayId, token: token)
        } catch is CancellationError {
        } catch {
            let message = Self.message(for: error, fallback: String(localized: "Ton journal n'a pas pu être chargé."))
            // A painted cache survives a failed refresh: replacing yesterday's answers with a
            // full-screen error would lose what the athlete already recorded from view.
            if hadCache {
                saveFailure = message
            } else {
                phase = .failed(message)
            }
        }
    }

    /// The open day as a page draws it.
    var openDay: JournalDayRead {
        JournalDayRead(entry: entry, checklist: checklist, checkinMoodLabel: checkinMoodLabel)
    }

    /// A day already read — this launch, or kept on the iPhone — as the page drawn beside the
    /// open one while a swipe moves it. Nil while unknown.
    func knownDay(on date: Date) -> JournalDayRead? {
        knownDay(id: TrainingDayId.today(now: date))
    }

    private func knownDay(id: String) -> JournalDayRead? {
        if let read = dayReads[id] { return read }
        guard let modelContext,
              let cached = try? JournalSnapshotRepository.load(trainingDayId: id, context: modelContext),
              let cachedEntry = cached.entry
        else { return nil }
        let read = JournalDayRead(entry: cachedEntry, checklist: cached.signals?.checklist ?? [])
        dayReads[id] = read
        return read
    }

    @discardableResult
    private func hydrateFromCache() -> Bool {
        // The preferences are the same every day: a day's copy only stands in until the server's
        // are read, and never replaces them — an old day would bring back an old list of signals.
        if !hasReadPrefs, let modelContext,
           let cachedPrefs = try? JournalSnapshotRepository.load(
               trainingDayId: entry.trainingDayId, context: modelContext
           ).prefs {
            prefs = cachedPrefs
            hasReadPrefs = true
        }
        guard hasReadPrefs, let read = knownDay(id: entry.trainingDayId) else { return false }
        entry = read.entry
        checklist = read.checklist
        checkinMoodLabel = read.checkinMoodLabel
        phase = .ready
        return true
    }

    private func persistCache() {
        keep(openDay)
    }

    private func keep(_ read: JournalDayRead) {
        let dayId = read.entry.trainingDayId
        dayReads[dayId] = read
        guard let modelContext else { return }
        // Persistence failure must not break a journal that is already on screen.
        try? JournalSnapshotRepository.save(
            trainingDayId: dayId,
            entry: read.entry,
            prefs: prefs,
            signals: V1JournalDaySignals(trainingDayId: dayId, checklist: read.checklist),
            context: modelContext
        )
    }

    /// Reads the days on either side of the one shown, so a swipe brings in a filled page.
    private func prefetchNeighbors(of dayId: String, token: String) {
        guard let shown = TrainingDayId.date(dayId) else { return }
        Task { [weak self] in
            for step in [DaySwipe.Step.previous, .next] {
                guard let self, let day = DaySwipe.day(after: step, from: shown) else { continue }
                let id = TrainingDayId.today(now: day)
                guard self.knownDay(id: id) == nil,
                      let read = try? await self.client.dayJournal(trainingDayId: id, token: token),
                      read.trainingDayId == id, self.dayReads[id] == nil
                else { continue }
                self.dayReads[id] = JournalDayRead(entry: read)
            }
        }
    }

    /// The checklist and the check-in's mood, asked together: neither waits for the other.
    private func loadDerived(token: String) async {
        async let checklistRead: Void = loadChecklist(token: token)
        async let moodRead: Void = loadCheckinMood(token: token)
        _ = await (checklistRead, moodRead)
    }

    /// Reads the derived lines, and only when the athlete turned one on.
    ///
    /// Never throws onward: a failed read leaves the checklist empty and the journal usable.
    /// It is the one part of the screen the athlete cannot act on, so it is also the one part
    /// whose absence is not worth an error.
    private func loadChecklist(token: String) async {
        guard prefs.hasAnyAutoItem else {
            // Nothing enabled: the section is gone, so whatever was cached is stale.
            checklist = []
            return
        }
        let requested = entry.trainingDayId
        guard let signals = try? await client.journalDaySignals(
            trainingDayId: requested,
            token: token
        ), requested == entry.trainingDayId else {
            // Keep what is on screen. Clearing here would erase a checklist the cache had
            // already painted, and the next `persistCache` would write that emptiness back.
            return
        }
        checklist = signals.checklist
    }

    /// Reads the morning check-in's mood when the journal row carries none. A failed read
    /// leaves the row as it was: the check-in is shown, never required.
    private func loadCheckinMood(token: String) async {
        guard entry.moodLabel == nil, let fetchCheckinMood else { return }
        let requested = entry.trainingDayId
        let label = try? await fetchCheckinMood(requested, token)
        guard requested == entry.trainingDayId else { return }
        checkinMoodLabel = label ?? nil
        updateCompletionState()
    }

    /// Something was noted on the open day — on the journal row or in the morning check-in.
    private var openDayHasAnswer: Bool { entry.hasAnyAnswer || checkinMoodLabel != nil }

    /// The trackables the athlete turned on, in catalogue order, then their own items.
    var visibleTrackables: [JournalTrackable] {
        JournalCatalogue.all.filter { prefs.isEnabled($0.id) }
    }

    /// The signals that describe the night ending this morning, as the web's "Nuit dernière"
    /// section shows them.
    var priorNightTrackables: [JournalTrackable] {
        factorTrackables(in: .priorNight)
    }

    /// The signals that describe the day itself. The three day metrics are excluded: they are
    /// values with their own section, not yes / no answers.
    var dayTrackables: [JournalTrackable] {
        factorTrackables(in: .calendarDay)
    }

    private func factorTrackables(in window: JournalDayWindow) -> [JournalTrackable] {
        visibleTrackables
            .filter { $0.kind == .factor && $0.window == window }
            .enumerated()
            .sorted { lhs, rhs in
                if lhs.element.category.sortOrder != rhs.element.category.sortOrder {
                    return lhs.element.category.sortOrder < rhs.element.category.sortOrder
                }
                return lhs.offset < rhs.offset
            }
            .map(\.element)
    }

    var visibleCustomItems: [JournalCustomItem] {
        prefs.customItems.filter(\.enabled)
    }

    /// True when there is nothing on screen at all. The checklist counts: an athlete who
    /// enabled only derived lines has a journal to read, even with nothing to answer. A diet
    /// draws no row on the day, so it does not count.
    var hasNothingToShow: Bool {
        !visibleTrackables.contains { $0.kind != .diet } && visibleCustomItems.isEmpty && checklist.isEmpty
    }

    var moodLabel: String? {
        entry.moodLabel ?? checkinMoodLabel
    }

    var trainingDayId: String { entry.trainingDayId }

    // MARK: Date Navigation & Completion

    private func loadCompletedDayIds() {
        guard let modelContext else { return }
        let descriptor = FetchDescriptor<JournalDaySnapshot>()
        guard let snapshots = try? modelContext.fetch(descriptor) else { return }
        var ids: Set<String> = []
        for snapshot in snapshots {
            guard let data = snapshot.entryJSON,
                  let cachedEntry = try? JSONDecoder().decode(V1DayJournalEntry.self, from: data) else { continue }
            if cachedEntry.hasAnyAnswer {
                ids.insert(snapshot.trainingDayId)
                keptAnswers.append(cachedEntry.factors)
            }
        }
        completedDayIds = ids
    }

    /// Whether something was noted on `date`: the open day as it stands, then what the server
    /// said, then what this iPhone saw. Nil while the day is unknown — the picker marks nothing
    /// rather than claiming it empty.
    func hasAnswer(on date: Date) -> Bool? {
        let id = TrainingDayId.today(now: date)
        // While the day is read its row is blank: what is already known of it stands instead.
        if id == entry.trainingDayId, phase == .ready, !isReadingDay { return openDayHasAnswer }
        if completedDayIds.contains(id) { return true }
        return answeredDays?[id]
    }

    /// Reads the marks around `day` now, and the rest of the history on its own.
    func markAnsweredDays(around day: Date = .now) async {
        await answeredDays?.ensure(around: day)
    }

    private func updateCompletionState() {
        answeredDays?.note(entry.trainingDayId, hasData: openDayHasAnswer)
        if openDayHasAnswer {
            completedDayIds.insert(entry.trainingDayId)
        } else {
            completedDayIds.remove(entry.trainingDayId)
        }
    }

    func selectDate(_ date: Date) async {
        guard !Calendar.current.isDate(date, inSameDayAs: selectedDate) else { return }
        // The day left keeps what it shows, and its pending tap is sent behind: the date turns
        // at once instead of waiting for that write.
        if phase == .ready, !isReadingDay { dayReads[entry.trainingDayId] = openDay }
        var leavingSave: Task<Void, Never>?
        if pendingSave != nil {
            pendingSave?.cancel()
            pendingSave = nil
            let leaving = entry
            leavingSave = Task { [weak self] in await self?.saveEntry(leaving) }
        }
        selectedDate = date
        let newDayId = TrainingDayId.today(now: date)
        entry = V1DayJournalEntry(trainingDayId: newDayId)
        checkinMoodLabel = nil
        checklist = []
        saveFailure = nil

        let hadCache = hydrateFromCache()
        if !hadCache {
            if hasReadPrefs, phase == .ready {
                isReadingDay = true
            } else {
                phase = .loading
            }
        }
        isSettlingDay = true
        await readDay(newDayId, hadCache: hadCache)
        // Only the day still shown settles the rows: a later pick owns them now.
        if entry.trainingDayId == newDayId {
            isReadingDay = false
            isSettlingDay = false
        }
        await leavingSave?.value
    }

    private func readDay(_ newDayId: String, hadCache: Bool) async {
        do {
            let token = try await tokenProvider()
            let read = try await client.dayJournal(trainingDayId: newDayId, token: token)
            // The athlete may have moved on while the day was read.
            guard entry.trainingDayId == newDayId else { return }
            // A tap made on the painted day while it was read is newer than this answer.
            if pendingSave == nil { entry = read }
            isReadingDay = false
            phase = .ready
            await loadDerived(token: token)
            guard entry.trainingDayId == newDayId else { return }
            persistCache()
            updateCompletionState()
            prefetchNeighbors(of: newDayId, token: token)
        } catch is CancellationError {
        } catch {
            guard entry.trainingDayId == newDayId else { return }
            let message = Self.message(for: error, fallback: String(localized: "Impossible de charger le journal pour ce jour."))
            if hadCache {
                saveFailure = message
            } else {
                phase = .failed(message)
            }
        }
    }

    // MARK: Writing the day

    func cycle(factorId: String) {
        entry.factors[factorId] = entry.state(of: factorId).next
        updateCompletionState()
        scheduleSave()
    }

    func set(factorId: String, to state: JournalFactorState) {
        guard entry.state(of: factorId) != state else { return }
        entry.factors[factorId] = state
        updateCompletionState()
        scheduleSave()
    }

    /// Echoes the morning check-in's mood onto the day, as the web does. The journal
    /// does not own the value — the check-in does — it only shows what was answered.
    func applyMoodLabel(_ label: String) {
        entry.moodLabel = label
        updateCompletionState()
        scheduleSave()
    }

    /// Steps match the web's: one cup of coffee, one large glass.
    func adjustCaffeine(by delta: Int) {
        setCaffeine((entry.caffeineMg ?? 0) + delta)
    }

    func setCaffeine(_ mg: Int) {
        let previous = entry.caffeineMg ?? 0
        let clamped = max(0, mg)
        guard previous != clamped else { return }
        entry.caffeineMg = clamped
        entry.caffeineMinute = Self.caffeineMinute(
            previousMg: previous, newMg: clamped, kept: entry.caffeineMinute,
            isToday: entry.trainingDayId == TrainingDayId.today(),
            nowMinute: FoodEatenTime.minuteOfDay(.now)
        )
        updateCompletionState()
        scheduleSave()
    }

    /// When the last coffee was had, set by hand: a coffee noted late keeps its real hour.
    func setCaffeineMinute(_ minute: Int) {
        guard (entry.caffeineMg ?? 0) > 0, entry.caffeineMinute != minute else { return }
        entry.caffeineMinute = minute
        scheduleSave()
    }

    /// The last coffee's time after a change of total (SHARPIT ADR-138): a coffee added today is
    /// had now — the default, changed in the sheet when it was earlier; added to another day it
    /// has no hour to assume. A lower total keeps the time; none left has none.
    nonisolated static func caffeineMinute(
        previousMg: Int, newMg: Int, kept: Int?, isToday: Bool, nowMinute: Int
    ) -> Int? {
        guard newMg > 0 else { return nil }
        guard newMg > previousMg else { return kept }
        return isToday ? nowMinute : kept
    }

    func adjustHydration(by delta: Int) {
        entry.hydrationMl = max(0, (entry.hydrationMl ?? 0) + delta)
        updateCompletionState()
        scheduleSave()
    }

    func setHydration(_ ml: Int) {
        let clamped = max(0, ml)
        guard (entry.hydrationMl ?? 0) != clamped else { return }
        entry.hydrationMl = clamped
        updateCompletionState()
        scheduleSave()
    }

    func adjustDriving(by delta: Int) {
        setDriving((entry.drivingMinutes ?? 0) + delta)
    }

    func setDriving(_ minutes: Int) {
        let clamped = min(max(0, minutes), 1_440)
        guard entry.drivingMinutes != clamped else { return }
        entry.drivingMinutes = clamped
        updateCompletionState()
        scheduleSave()
    }

    private func scheduleSave() {
        localRevision += 1
        if saveFailure != nil {
            saveFailure = nil
        }
        pendingSave?.cancel()
        pendingSave = Task { [weak self, saveDelay] in
            try? await Task.sleep(for: saveDelay)
            guard !Task.isCancelled else { return }
            await self?.saveEntry()
        }
    }

    /// Writes anything still pending. Called when the screen goes away, so a tap made
    /// a moment before leaving is not lost with the view.
    func flushPendingSave() async {
        guard pendingSave != nil else { return }
        pendingSave?.cancel()
        pendingSave = nil
        await saveEntry()
    }

    /// One write at a time: a save that started while another was still being tried again would
    /// race it, and the server could keep the older of the two.
    /// `fixed` is a day already left, sent as it stood when the athlete turned away.
    private func saveEntry(_ fixed: V1DayJournalEntry? = nil) async {
        let previous = saveChain
        let next = Task { [weak self] in
            await previous?.value
            await self?.sendEntry(fixed)
        }
        saveChain = next
        await next.value
    }

    private func sendEntry(_ fixed: V1DayJournalEntry?) async {
        let sentRevision = localRevision
        let sent = fixed ?? entry
        do {
            let saved = try await SharpitRetry.run(keptAs: .whole("journal:\(sent.trainingDayId)")) {
                try await client.saveDayJournal(sent, token: try await tokenProvider())
            }
            // A tap made during the request is newer than the server's echo: adopting the
            // echo would flip that answer back on screen, and the next save would send the
            // reverted value.
            let isOpenDay = saved.trainingDayId == entry.trainingDayId
            if isOpenDay, localRevision == sentRevision {
                entry = saved
            }
            saveFailure = nil
            // Written from the server's echo, so the cache holds what was accepted rather
            // than what was tapped.
            if isOpenDay {
                persistCache()
            } else {
                var left = dayReads[saved.trainingDayId] ?? JournalDayRead(entry: saved)
                left.entry = saved
                keep(left)
            }
            // What the day now holds is not asked for again today.
            DayCheckInReminderScheduler.shared.cancelLogged(in: saved)
        } catch is SharpitOutbox.Kept {
            // Safe on the iPhone: the day stands as tapped, and opens so after a relaunch too.
            saveFailure = nil
            if sent.trainingDayId == entry.trainingDayId {
                persistCache()
            } else {
                var left = dayReads[sent.trainingDayId] ?? JournalDayRead(entry: sent)
                left.entry = sent
                keep(left)
            }
            DayCheckInReminderScheduler.shared.cancelLogged(in: sent)
        } catch is CancellationError {
        } catch {
            saveFailure = Self.message(for: error, fallback: String(localized: "Journal non enregistré. Réessaie."))
        }
    }

    // MARK: Writing the preferences

    func setTrackableEnabled(_ id: String, _ enabled: Bool) async {
        guard !enabled || prefs.canEnableAnother(isPro: isPro) else { return }
        var next = prefs
        next.setEnabled(id, enabled)
        await savePrefs(next)
    }

    func addCustomItem(label: String) async {
        let trimmed = label.trimmingCharacters(in: .whitespacesAndNewlines)
        guard isPro, (1...48).contains(trimmed.count), prefs.canEnableAnother(isPro: isPro) else {
            return
        }
        var next = prefs
        next.setCustomItems(
            prefs.customItems + [
                JournalCustomItem(id: JournalPrefs.makeCustomId(), label: trimmed, enabled: true)
            ]
        )
        await savePrefs(next)
    }

    func setCustomItemEnabled(_ id: String, _ enabled: Bool) async {
        guard !enabled || prefs.canEnableAnother(isPro: isPro) else { return }
        var next = prefs
        next.setCustomItems(
            prefs.customItems.map { $0.id == id ? JournalCustomItem(id: $0.id, label: $0.label, enabled: enabled) : $0 }
        )
        await savePrefs(next)
    }

    func removeCustomItem(_ id: String) async {
        var next = prefs
        next.setCustomItems(prefs.customItems.filter { $0.id != id })
        await savePrefs(next)
    }

    private func savePrefs(_ next: JournalPrefs) async {
        let previous = prefs
        prefs = next
        do {
            // The server caps a free plan and strips custom items, so its answer wins.
            let result = try await SharpitRetry.run {
                try await client.saveJournalPrefs(next, token: try await tokenProvider())
            }
            let token = try await tokenProvider()
            prefs = result.prefs
            isPro = result.isPro
            saveFailure = nil
            // Turning a derived line on or off changes what the checklist should show.
            await loadChecklist(token: token)
            persistCache()
        } catch {
            prefs = previous
            saveFailure = Self.message(for: error, fallback: String(localized: "Préférences non enregistrées. Réessaie."))
        }
    }

    private static func message(for error: Error, fallback: String) -> String {
        switch error as? SharpitAPIError {
        case .unauthorized?:
            return String(localized: "Session expirée. Reconnecte-toi.")
        case .rateLimited?:
            return String(localized: "Trop de requêtes d'affilée. Réessaie dans un instant.")
        case .message(let text)?:
            return text
        default:
            return fallback
        }
    }
}
