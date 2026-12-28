import Foundation

/// How a request leaves the app, for every client.
///
/// Two things used to read as « Pas de connexion » with the network up. A request cancelled with
/// the screen that asked for it (a tab left, a day turned, a pull let go) came back as a
/// transport failure, so the screen it returned to opened on an error. And the first read after
/// the app comes back from the background often dies on a connection iOS closed meanwhile
/// (`networkConnectionLost`): asked again a moment later, it answers.
///
/// So a cancellation is thrown as `CancellationError`, which stores read as nothing, and a read
/// (GET) that fails in transit is asked twice more before it is said. A read that timed out is
/// not: it already waited its minute. A write is not repeated here: `SharpitRetry` owns that,
/// with the screen already showing the change.
nonisolated extension URLSession {
    /// The tries a read gets: the first, then two more.
    static let sharpitReadAttempts = 3

    /// 0.4 s, then 1.2 s: long enough for the radio to wake, short enough to stay a loading state.
    static func sharpitReadPause(beforeRetry retry: Int) -> Duration {
        .milliseconds(retry == 1 ? 400 : 1200)
    }

    /// Reads go through `reads`, which joins and briefly remembers them; anything else empties it
    /// first, so the reads that follow a write see it. Without `reads`, only the app's own session
    /// shares: a session made for a test answers what that test set up, every time.
    ///
    /// `isFresh` for a read that asks whether something moved, again and again: answered from
    /// memory, a week being written stood still for fifteen seconds at a time.
    func sharpitData(
        for request: URLRequest,
        reads: SharpitReadShare? = nil,
        isFresh: Bool = false,
        sleep: @escaping @Sendable (Duration) async throws -> Void = SharpitRetry.defaultSleep
    ) async throws -> (Data, URLResponse) {
        let isRead = (request.httpMethod ?? "GET").uppercased() == "GET"
        if SharpitLastAnswer.isRecalling {
            guard isRead, let url = request.url, let kept = SharpitLastAnswer.kept(for: url),
                  let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)
            else { throw CancellationError() }
            return (kept, response)
        }
        if isRead, self === URLSession.shared { await SharpitOutbox.shared.flushBeforeRead() }
        let generation = SharpitLastAnswer.generation
        guard let reads = reads ?? (self === URLSession.shared ? SharpitReadShare.shared : nil) else {
            let answer = try await send(request, isRead: isRead, sleep: sleep)
            if isRead { keepLast(answer, of: request, askedIn: generation) }
            return answer
        }
        guard isRead, let key = SharpitReadShare.key(for: request, in: self) else {
            await reads.forget()
            return try await send(request, isRead: isRead, sleep: sleep)
        }
        let result = try await reads.read(key: key, isFresh: isFresh) { [self] in
            try await send(request, isRead: true, sleep: sleep)
        }
        keepLast(result, of: request, askedIn: generation)
        // The shared read outlives a screen that left; that screen still hears it left.
        try Task.checkCancellation()
        return result
    }

    private func keepLast(_ answer: (Data, URLResponse), of request: URLRequest, askedIn generation: Int) {
        guard let url = request.url, let http = answer.1 as? HTTPURLResponse, (200..<300).contains(http.statusCode) else { return }
        SharpitLastAnswer.keep(answer.0, for: url, generation: generation)
    }

    private func send(
        _ request: URLRequest,
        isRead: Bool,
        sleep: (Duration) async throws -> Void
    ) async throws -> (Data, URLResponse) {
        if !isRead, let capture = SharpitOutboxCapture.current, !capture.note(request) {
            throw SharpitAPIError.transport
        }
        var retry = 0
        while true {
            do {
                return try await data(for: request)
            } catch {
                if Task.isCancelled || (error as? URLError)?.code == .cancelled || error is CancellationError {
                    throw CancellationError()
                }
                retry += 1
                let timedOut = (error as? URLError)?.code == .timedOut
                guard isRead, !timedOut, retry < Self.sharpitReadAttempts else { throw SharpitAPIError.transport }
                try await sleep(Self.sharpitReadPause(beforeRetry: retry))
            }
        }
    }
}
