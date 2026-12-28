import Foundation
import Observation

/// Which sources feed each data class and which is the primary (SHARPIT ADR-054), changed with
/// the tap: the choice shows at once and goes out behind (`SharpitRetry`); a change the web refuses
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

    func isConnected(_ provider: String) -> Bool { connected.contains(provider) }

    /// After a local link/unlink before the next GET, keep `connected` aligned so resync does not read stale prefs.
    func patchConnected(_ provider: String, linked: Bool) {
        if linked {
            if !connected.contains(provider) { connected.append(provider) }
        } else {
            connected.removeAll { $0 == provider }
        }
    }

    func isEnabled(_ provider: String, in classId: String) -> Bool {
        prefs.sources(for: classId).enabled.contains(provider)
    }

    func isPrimary(_ provider: String, in classId: String) -> Bool {
        prefs.sources(for: classId).primary == provider
    }

    /// Connected providers listed for this class (from the last GET).
    func connectedCount(in classId: String) -> Int {
        classes.first(where: { $0.id == classId })?.providers.filter { connected.contains($0.id) }.count ?? 0
    }

    /// What a source does for a class: one word the athlete chooses, in place of a switch, a pill
    /// and a menu that each said part of it.
    enum Role: Equatable, CaseIterable {
        /// Fait foi: its figures win (ADR-054's primary). A class fed by one source has it there.
        case primary
        /// Fed in, behind the primary: it fills what the primary lacks.
        case backup
        /// Not read for this class.
        case ignored
    }

    func role(of provider: String, in classId: String) -> Role {
        let slot = prefs.sources(for: classId)
        guard slot.enabled.contains(provider) else { return .ignored }
        return slot.primary == provider || slot.enabled.count == 1 ? .primary : .backup
    }

    /// « En renfort » needs another source to lead, already on or able to be.
    func roles(for provider: String, in classId: String) -> [Role] {
        connectedCount(in: classId) > 1 ? Role.allCases : [.primary, .ignored]
    }

    /// The source handed the lead when the primary steps back: another one already on, else the
    /// first other connected one.
    func successor(of provider: String, in classId: String) -> String? {
        let enabled = prefs.sources(for: classId).enabled.filter { $0 != provider }
        if let next = enabled.first { return next }
        return classes.first { $0.id == classId }?.providers
            .map(\.id)
            .first { $0 != provider && connected.contains($0) }
    }

    func setEnabled(_ provider: String, in classId: String, _ on: Bool) async {
        var slot = prefs.sources(for: classId)
        if on {
            if !slot.enabled.contains(provider) { slot.enabled.append(provider) }
            if slot.primary == nil { slot.primary = provider }
        } else {
            slot.enabled.removeAll { $0 == provider }
            if slot.primary == provider { slot.primary = slot.enabled.first }
        }
        await apply(slot, to: classId, action: on ? .enable : .disable, provider: provider)
    }

    func setPrimary(_ provider: String, in classId: String) async {
        guard !isPrimary(provider, in: classId) else { return }
        var slot = prefs.sources(for: classId)
        if !slot.enabled.contains(provider) { slot.enabled.append(provider) }
        slot.primary = provider
        await apply(slot, to: classId, action: .setPrimary, provider: provider)
    }

    private func apply(_ slot: V1ClassSources, to classId: String, action: SourcePrefsAction, provider: String) async {
        let before = prefs
        prefs.classes[classId] = slot
        pendingWrites += 1
        // One at a time, in the order tapped: a first write retried must not land after the second.
        let previous = lastWrite
        let write = Task {
            await previous?.value
            await self.send(action, classId: classId, provider: provider, before: before)
        }
        lastWrite = write
        await write.value
        pendingWrites -= 1
    }

    private func send(_ action: SourcePrefsAction, classId: String, provider: String, before: V1SourcePrefs) async {
        do {
            let saved = try await SharpitRetry.run {
                try await client.updateSourcePrefs(action, dataClass: classId, provider: provider, token: try await tokenProvider())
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

/// A source's role in words, and what it does.
enum SourceRoleReadout {
    static func name(of role: SourcePrefsStore.Role) -> String {
        switch role {
        case .primary: String(localized: "Principale")
        case .backup: String(localized: "En renfort")
        case .ignored: String(localized: "Ignorée")
        }
    }

    /// The role said as what it does; an agenda's primary receives the sessions instead.
    static func effect(of role: SourcePrefsStore.Role, in classId: String) -> String {
        let isCalendar = classId == "calendar"
        switch role {
        case .primary: return isCalendar ? String(localized: "Reçoit tes séances") : String(localized: "Fait foi")
        case .backup: return isCalendar ? String(localized: "Créneaux lus") : String(localized: "Comble les trous")
        case .ignored: return String(localized: "Non lue")
        }
    }
}
