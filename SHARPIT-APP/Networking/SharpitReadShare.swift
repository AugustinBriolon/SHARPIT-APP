import Foundation

/// One network read for many askers (`docs/adr/0048`).
///
/// About ten places ask for the athlete's profile on their own — the root, the account gate, the
/// display mode, the features, the reminders, several pages — and they all ask at launch. Each
/// store's `LoadGate` stops it from repeating itself, not from repeating its neighbours, so one
/// athlete cost the API thousands of identical reads a week.
///
/// So a read (GET) already on its way is joined rather than sent again, and a read that answered
/// 2xx a moment ago is answered again from memory. Any write empties the memory: after a change,
/// the next read goes to the server.
actor SharpitReadShare {
    static let shared = SharpitReadShare()

    /// Long enough to absorb the burst of a launch or a tab change; short enough that a pull to
    /// refresh a few seconds later still reaches the server.
    static let reuseFor: TimeInterval = 15

    private struct Answer {
        let data: Data
        let response: URLResponse
        let at: Date
    }

    private var answers: [String: Answer] = [:]
    private var inFlight: [String: Task<(Data, URLResponse), Error>] = [:]
    /// Bumped by every `forget`: a read sent before a write must not refill the memory after it.
    private var generation = 0
    private let now: @Sendable () -> Date

    init(now: @escaping @Sendable () -> Date = Date.init) {
        self.now = now
    }

    /// The answer for `key`: remembered, joined, or fetched by `fetch`.
    /// `isFresh` is never answered from memory, but still joins a read on its way.
    func read(
        key: String,
        isFresh: Bool = false,
        fetch: @escaping @Sendable () async throws -> (Data, URLResponse)
    ) async throws -> (Data, URLResponse) {
        if !isFresh, let answer = answers[key], now().timeIntervalSince(answer.at) < Self.reuseFor {
            return (answer.data, answer.response)
        }
        if let task = inFlight[key] {
            return try await task.value
        }
        let sentIn = generation
        let task = Task { try await fetch() }
        inFlight[key] = task
        defer { if sentIn == generation { inFlight[key] = nil } }
        let result = try await task.value
        if sentIn == generation, let http = result.1 as? HTTPURLResponse, (200..<300).contains(http.statusCode) {
            answers[key] = Answer(data: result.0, response: result.1, at: now())
        }
        return result
    }

    /// Drops every remembered and joinable read: something on the server may have changed.
    func forget() {
        answers.removeAll()
        inFlight.removeAll()
        generation += 1
    }

    /// What tells two reads apart: the session, the address, and whose token asked.
    static func key(for request: URLRequest, in session: URLSession) -> String? {
        guard let url = request.url?.absoluteString else { return nil }
        let token = request.value(forHTTPHeaderField: "Authorization") ?? ""
        return "\(ObjectIdentifier(session).hashValue)|\(url)|\(token)"
    }
}
