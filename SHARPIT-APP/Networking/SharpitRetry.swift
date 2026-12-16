import Foundation
import Observation

/// How a write reaches the server whatever happens: the screen has already shown the change,
/// so a dropped connection, a timeout or a 5xx is tried again in the background, and only a
/// write that keeps failing — or that the server refuses outright — comes back as an error.
///
/// A refusal (4xx, a session gone, a payload the server rejects) is not retried: sending the
/// same request again would get the same answer.
nonisolated enum SharpitRetry {
    /// The first try plus three more.
    static let attempts = 4

    /// 1 s, 2 s, 4 s between tries: about seven seconds before a failure is said.
    static func pause(beforeRetry retry: Int) -> Duration {
        .seconds(1 << (retry - 1))
    }

    /// No pause under the test host: a stub failing on purpose would hold every such test
    /// for seven seconds. `SharpitRetryTests` passes its own sleep to check the pauses.
    private static let isTestHost = ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil

    static func defaultSleep(_ duration: Duration) async throws {
        guard !isTestHost else { return }
        try await Task.sleep(for: duration)
    }

    static func isTransient(_ error: any Error) -> Bool {
        switch error {
        case let error as SharpitAPIError:
            // 429 is a refusal for this window — retrying burns the quota further.
            error == .transport || error == .server
        case is URLError:
            true
        default:
            false
        }
    }

    /// A write that must not be lost. Tried as below, but written down on the iPhone at the first
    /// failure of the network (the app may be closed between two tries), and left there for
    /// `SharpitOutbox` to send when the last try fails too: `SharpitOutbox.Kept` then tells the
    /// screen to keep the change. What the server answers, a refusal or an error, comes back as is.
    static func run<T>(
        keptAs key: SharpitOutbox.Key,
        outbox: SharpitOutbox = .shared,
        sleep: (Duration) async throws -> Void = defaultSleep,
        _ operation: () async throws -> T
    ) async throws -> T {
        let capture = SharpitOutboxCapture()
        let id = UUID()
        var retry = 0
        while true {
            // An earlier change still waits: this one goes behind it, never past it.
            await outbox.flush()
            let mustWait = outbox.writes.contains { $0.id != id }
            capture.hold(mustWait)
            do {
                let result = try await SharpitOutboxCapture.$current.withValue(capture) { try await operation() }
                outbox.remove(id)
                return result
            } catch {
                let isNetwork = (error as? SharpitAPIError) == .transport || error is URLError
                if isNetwork, let request = capture.request {
                    // Gone from the outbox since the last try: a later write took its place.
                    if retry > 0, !outbox.holds(id) { throw SharpitOutbox.Kept() }
                    outbox.keep(request, as: key, id: id, owned: true)
                }
                retry += 1
                guard !mustWait, retry < attempts, isTransient(error), !Task.isCancelled else {
                    return try leave(error, isKept: isNetwork && outbox.holds(id))
                }
                do { try await sleep(pause(beforeRetry: retry)) } catch {
                    return try leave(error, isKept: outbox.holds(id))
                }
            }
        }

        func leave(_ error: any Error, isKept: Bool) throws -> T {
            guard isKept else {
                outbox.remove(id)
                throw error
            }
            outbox.release(id)
            throw SharpitOutbox.Kept()
        }
    }

    /// Runs `operation`, trying a transient failure again up to `attempts` times. The token is
    /// asked inside the operation, so each try carries a fresh one.
    static func run<T>(
        attempts: Int = attempts,
        sleep: (Duration) async throws -> Void = defaultSleep,
        retryingOn shouldRetry: (any Error) -> Bool = isTransient,
        _ operation: () async throws -> T
    ) async throws -> T {
        var retry = 0
        while true {
            do {
                return try await operation()
            } catch {
                retry += 1
                guard retry < attempts, shouldRetry(error), !Task.isCancelled else { throw error }
                try await sleep(pause(beforeRetry: retry))
            }
        }
    }
}

/// Where a background write that failed for good is said — and a read that failed while the
/// screen kept what it already showed. Stores cannot read the environment, and a form may be
/// closed by the time its write gives up, so the failure goes to this one place and `RootView`
/// shows it in the app's toast slot.
@MainActor
@Observable
final class SharpitWriteFailures {
    static let shared = SharpitWriteFailures()

    struct Failure: Equatable {
        let id = UUID()
        let message: String
    }

    private(set) var latest: Failure?

    func report(_ message: String) {
        latest = Failure(message: message)
    }

    /// Bumped when a change was kept for want of a network. Said once a minute at most: the next
    /// taps of the same outage do not repeat it.
    private(set) var kept = 0
    @ObservationIgnored private var lastKeptAt: Date?

    func reportKept(now: Date = .now) {
        defer { lastKeptAt = now }
        if let lastKeptAt, now.timeIntervalSince(lastKeptAt) < 60 { return }
        kept += 1
    }

    @ObservationIgnored private var lastStaleRead: (message: String, at: Date)?

    /// A refresh that failed under content already on screen (read before, or cached): the
    /// page stays as it is and a toast says why — never an error state in its place. Said once
    /// per outage: the same words within a minute (a pull, a foreground, a tab) are not repeated.
    func reportStaleRead(_ message: String, now: Date = .now) {
        if let lastStaleRead, lastStaleRead.message == message, now.timeIntervalSince(lastStaleRead.at) < 60 { return }
        lastStaleRead = (message, now)
        report(message)
    }
}
