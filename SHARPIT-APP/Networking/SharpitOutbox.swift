import Foundation
import os

/// The writes the server has not had yet, kept on the iPhone until it does (`docs/adr/0070`).
///
/// A write shows on the tap and goes out behind it. `SharpitRetry` tried for seven seconds, then
/// the change was lost: a check-in filled in on a plane, a food logged in a basement, any tap when
/// the app was closed within those seconds. A write run with `keptAs:` that the network stops is
/// written down here and sent again, in order: when the network is back, when the app comes to the
/// front, and before the next read — so a screen never reads the server as it was before the
/// athlete's own change.
///
/// Only a write that can be sent twice without harm may be kept: a lost answer looks like a lost
/// request. The token is never stored; a fresh one is asked for at each sending.
nonisolated final class SharpitOutbox: Sendable {
    static let shared = SharpitOutbox(fileURL: (
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
    ).appending(path: "Outbox.json"))

    /// What a write is about.
    struct Key: Codable, Hashable, Sendable {
        let name: String
        let isWhole: Bool

        /// It carries all there is to say (a day's journal): only the last one is sent.
        static func whole(_ name: String) -> Key { Key(name: name, isWhole: true) }
        /// It changes a part: each one counts, in the order they were made.
        static func change(_ name: String) -> Key { Key(name: name, isWhole: false) }
    }

    struct Write: Codable, Sendable, Equatable {
        let id: UUID
        let key: Key
        let method: String
        let url: URL
        let contentType: String?
        let body: Data?
        let madeAt: Date
    }

    /// Thrown in place of the network's failure once the write is safe: the screen keeps the change.
    struct Kept: Error {}

    /// What a pass did, for the app to say it and read its screens again.
    struct Outcome: Sendable, Equatable {
        var sent = 0
        var refused = 0
    }

    /// Past this, the change says nothing true any more.
    static let lifetime: TimeInterval = 14 * 24 * 3600
    /// After a pass the network stopped, the reads go ahead without trying again for a while.
    static let pauseAfterFailure: TimeInterval = 5

    private struct State {
        var writes: [Write]?
        /// Writes `SharpitRetry` is still trying itself: a pass stops at them.
        var owned: Set<UUID> = []
        var flushing: Task<Outcome, Never>?
        var failedAt: Date?
        var token: (@Sendable () async throws -> String)?
        var onOutcome: (@Sendable (Outcome) -> Void)?
        var onKept: (@Sendable () -> Void)?
        var retrying: Task<Void, Never>?
    }

    private let state = OSAllocatedUnfairLock(initialState: State())
    private let fileURL: URL
    private let session: URLSession
    private let now: @Sendable () -> Date

    init(fileURL: URL, session: URLSession = .shared, now: @escaping @Sendable () -> Date = Date.init) {
        self.fileURL = fileURL
        self.session = session
        self.now = now
    }

    /// Who signs the sendings and who hears of them. Until then, writes are only kept.
    func connect(
        token: @escaping @Sendable () async throws -> String,
        onKept: @escaping @Sendable () -> Void,
        onOutcome: @escaping @Sendable (Outcome) -> Void
    ) {
        state.withLock {
            $0.token = token
            $0.onKept = onKept
            $0.onOutcome = onOutcome
        }
    }

    var writes: [Write] { state.withLock { loaded(&$0) } }
    var isEmpty: Bool { writes.isEmpty }
    func holds(_ id: UUID) -> Bool { writes.contains { $0.id == id } }

    /// Writes it down. `owned` while the caller goes on trying: `release` hands it over.
    func keep(_ request: URLRequest, as key: Key, id: UUID, owned: Bool = false) {
        guard let url = request.url else { return }
        let write = Write(
            id: id, key: key, method: request.httpMethod ?? "POST", url: url,
            contentType: request.value(forHTTPHeaderField: "Content-Type"), body: request.httpBody, madeAt: now()
        )
        change { state, writes in
            if owned { state.owned.insert(id) }
            // Tried again by its owner: already down, at its place in the order.
            guard !writes.contains(where: { $0.id == id }) else { return }
            if key.isWhole { writes.removeAll { $0.key == key } }
            writes.append(write)
        }
    }

    /// Its owner gave up: the outbox has it from here, and tries a few times on its own — a network
    /// that only flickered never changes state, so nothing else would wake it.
    func release(_ id: UUID) {
        let onKept = state.withLock { state in
            state.owned.remove(id)
            if state.retrying == nil, state.token != nil {
                state.retrying = Task {
                    for pause in [3, 15, 60] {
                        try? await Task.sleep(for: .seconds(pause))
                        await self.flush()
                        if self.isEmpty { break }
                    }
                    self.state.withLock { $0.retrying = nil }
                }
            }
            return state.onKept
        }
        onKept?()
    }

    func remove(_ id: UUID) {
        change { state, writes in
            state.owned.remove(id)
            writes.removeAll { $0.id == id }
        }
    }

    /// Another athlete may sign in next.
    func erase() {
        state.withLock {
            $0.writes = []
            $0.owned = []
            $0.failedAt = nil
            try? FileManager.default.removeItem(at: fileURL)
        }
    }

    /// Before a read: sends what waits, unless the network refused a moment ago.
    func flushBeforeRead() async {
        let isPaused = state.withLock { state in
            state.failedAt.map { now().timeIntervalSince($0) < Self.pauseAfterFailure } ?? false
        }
        if !isPaused { await flush() }
    }

    /// Sends what is kept, oldest first, one at a time. Stops at the first the network or the server
    /// stops, since what follows may build on it; one the server refuses is dropped and counted.
    /// Callers at the same moment share one pass.
    @discardableResult
    func flush() async -> Outcome {
        guard !isEmpty else { return Outcome() }
        let (task, isMine) = state.withLock { state -> (Task<Outcome, Never>?, Bool) in
            if let running = state.flushing { return (running, false) }
            guard let token = state.token else { return (nil, false) }
            let task = Task { await self.sendAll(token: token) }
            state.flushing = task
            return (task, true)
        }
        guard let task else { return Outcome() }
        let outcome = await task.value
        if isMine {
            let report = state.withLock { state in
                state.flushing = nil
                return state.onOutcome
            }
            if outcome != Outcome() { report?(outcome) }
        }
        return outcome
    }

    private func sendAll(token: @Sendable () async throws -> String) async -> Outcome {
        var outcome = Outcome()
        while let write = state.withLock({ state in
            loaded(&state).first.flatMap { state.owned.contains($0.id) ? nil : $0 }
        }) {
            if now().timeIntervalSince(write.madeAt) > Self.lifetime {
                remove(write.id)
                outcome.refused += 1
                continue
            }
            guard let bearer = try? await token(), let status = await send(write, token: bearer) else {
                state.withLock { $0.failedAt = now() }
                return outcome
            }
            switch status {
            case 200..<300:
                outcome.sent += 1
            // Already gone: what a deletion asked for is true.
            case 404 where write.method == "DELETE":
                outcome.sent += 1
            // The session, the pace or the server: it will pass.
            case 401, 408, 429, 500...:
                state.withLock { $0.failedAt = now() }
                return outcome
            default:
                outcome.refused += 1
            }
            remove(write.id)
            await SharpitReadShare.shared.forget()
        }
        return outcome
    }

    private func send(_ write: Write, token: String) async -> Int? {
        var request = URLRequest(url: write.url, timeoutInterval: 15)
        request.httpMethod = write.method
        request.httpBody = write.body
        request.setValue(write.contentType, forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        return (try? await session.data(for: request)).flatMap { ($0.1 as? HTTPURLResponse)?.statusCode }
    }

    /// Under the lock to the disk, so two changes cannot land there in the wrong order.
    private func change(_ edit: @Sendable (inout State, inout [Write]) -> Void) {
        state.withLock { state in
            let before = loaded(&state)
            var writes = before
            edit(&state, &writes)
            guard writes != before else { return }
            state.writes = writes
            guard let data = try? JSONEncoder().encode(writes) else { return }
            try? FileManager.default.createDirectory(
                at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true
            )
            try? data.write(to: fileURL, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            BackupExclusion.exclude(fileURL)
        }
    }

    private func loaded(_ state: inout State) -> [Write] {
        if let writes = state.writes { return writes }
        let writes = (try? Data(contentsOf: fileURL))
            .flatMap { try? JSONDecoder().decode([Write].self, from: $0) } ?? []
        state.writes = writes
        return writes
    }
}

/// The request a `keptAs:` write sends, noted by the transport as it leaves.
nonisolated final class SharpitOutboxCapture: Sendable {
    @TaskLocal static var current: SharpitOutboxCapture?

    /// Stands for the athlete's token when no network could renew it: the request is built and
    /// noted, never sent.
    static let offlineToken = "offline"

    private let state = OSAllocatedUnfairLock<(request: URLRequest?, isHeld: Bool)>(initialState: (nil, false))

    var request: URLRequest? { state.withLock { $0.request } }

    /// The next request is noted without being sent: an earlier write still waits.
    func hold(_ isHeld: Bool) { state.withLock { $0.isHeld = isHeld } }

    /// True when the request may leave.
    func note(_ request: URLRequest) -> Bool {
        state.withLock {
            $0.request = request
            return !$0.isHeld
        } && request.value(forHTTPHeaderField: "Authorization") != "Bearer \(Self.offlineToken)"
    }
}
