import Foundation
import Observation

/// Which sources feed each data class, in the athlete's order (SHARPIT-WEBAPP ADR-247), changed as a row
/// is dropped: the order shows at once and goes out behind (`SharpitRetry`); a change the web refuses
/// or that fails for good is said in the app's toast, and the page reads the web's prefs again.
@MainActor
@Observable
final class SourcePrefsStore {
    enum Phase: Equatable {
        case loading
        case loaded
        case failed(String)
    }

    private(set) var phase: Phase = .loading
    private var lastWrite: Task<Void, Never>?
    private(set) var prefs = V1SourcePrefs(classes: [:])
    private(set) var connected: [String] = []
    /// The classes where a choice exists: at least one connected provider can feed them.
    private(set) var classes: [V1SourceClass] = []

    private let client: any SourcePrefsServing
    private let tokenProvider: () async throws -> String
    private let failures: SharpitWriteFailures
    /// Writes still out: an echo only lands when no newer tap is waiting on its own.
    @ObservationIgnored private var pendingWrites = 0

    init(
        client: any SourcePrefsServing,
        tokenProvider: @escaping () async throws -> String,
        failures: SharpitWriteFailures = .shared
    ) {
        self.client = client
        self.tokenProvider = tokenProvider
        self.failures = failures
    }

    func load() async {
        do {
            let answer = try await SharpitRetry.run {
                try await client.sourcePrefs(token: try await tokenProvider())
            }
            connected = answer.connected
            classes = answer.classes.filter { sourceClass in
                sourceClass.providers.contains { answer.connected.contains($0.id) }
            }
            prefs = answer.prefs
            phase = .loaded
        } catch is CancellationError {
        } catch {
            if phase != .loaded { phase = .failed(String(localized: "Lecture de tes sources impossible.")) }
        }
    }

    /// The classes worth an order: two linked sources can feed them.
    var orderable: [V1SourceClass] { classes.filter { linked(in: $0).count > 1 } }

    /// The nights and the recovery are read from Garmin first.
    var readsGarmin: Bool {
        classes.first { $0.id == "wearable_health" }.flatMap { ranking(in: $0).read.first } == "garmin"
    }

    private func linked(in sourceClass: V1SourceClass) -> [String] {
        sourceClass.providers.map(\.id).filter(connected.contains)
    }

    /// The linked sources read for a class, first to last, then those left out of it.
    func ranking(in sourceClass: V1SourceClass) -> SourceRanking {
        let slot = prefs.sources(for: sourceClass.id)
        let linked = linked(in: sourceClass)
        let first = [slot.primary].compactMap(\.self).filter(slot.enabled.contains)
        let read = (first + slot.enabled.filter { $0 != slot.primary }).filter(linked.contains)
        return SourceRanking(read: read, unread: linked.filter { !read.contains($0) })
    }

    func setOrder(_ order: [String], in classId: String) async {
        let slot = V1ClassSources(primary: order.first, enabled: order)
        guard slot != prefs.sources(for: classId) else { return }
        await apply(slot, to: classId)
    }

    private func apply(_ slot: V1ClassSources, to classId: String) async {
        let before = prefs
        prefs.classes[classId] = slot
        pendingWrites += 1
        // One at a time, in the order tapped: a first write retried must not land after the second.
        let previous = lastWrite
        let write = Task {
            await previous?.value
            await self.send(slot.enabled, classId: classId, before: before)
        }
        lastWrite = write
        await write.value
        pendingWrites -= 1
    }

    private func send(_ order: [String], classId: String, before: V1SourcePrefs) async {
        do {
            let saved = try await SharpitRetry.run {
                try await client.setSourceOrder(order, dataClass: classId, token: try await tokenProvider())
            }
            if pendingWrites == 1 { prefs = saved }
        } catch {
            failures.report(String(localized: "Source non enregistrée. Réessaie plus tard."))
            // Back to what the server holds; the read corrects it further when it answers.
            prefs = before
            await load()
        }
    }
}

/// One class's linked sources: read in order, or left out.
nonisolated struct SourceRanking: Equatable, Sendable {
    /// Stands between the sources read and the others while they are put in order.
    static let cut = "cut"

    var read: [String]
    var unread: [String]

    init(read: [String], unread: [String]) { (self.read, self.unread) = (read, unread) }

    /// From rows as they were dropped: what stands under the cut is left out.
    init(rows: [String]) {
        let at = rows.firstIndex(of: Self.cut) ?? rows.endIndex
        self.init(read: Array(rows[..<at]), unread: Array(rows[at...].dropFirst()))
    }

    var rows: [String] { read + [Self.cut] + unread }
}

/// What a source does for a class from its place.
nonisolated enum SourceRankReadout {
    /// `place` counts from 0; nil is a source left out.
    static func effect(of provider: String, at place: Int?, in classId: String) -> String {
        guard let place else { return String(localized: "Non lue") }
        if classId == "calendar" { return place == 0 ? String(localized: "Reçoit tes séances") : String(localized: "Créneaux lus") }
        guard place == 0 else { return String(localized: "Comble les trous") }
        // Strava never takes the place of a watch's measures (SHARPIT-WEBAPP ADR-247).
        return provider == "strava" && classId == "activities" ? String(localized: "Fait foi si elle arrive d’abord") : String(localized: "Fait foi")
    }

    /// « Garmin, Withings d’abord »: who comes first, said once each.
    static func summary(_ firsts: [String]) -> String? {
        var seen = Set<String>()
        let names = firsts.filter { seen.insert($0).inserted }
        return names.isEmpty ? nil : String(localized: "\(names.joined(separator: ", ")) d’abord")
    }
}
