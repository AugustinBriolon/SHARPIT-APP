import Foundation
import Testing
@testable import Sharpit

/// A server that can be cut off: answers `status` and remembers what reached it, in order.
private nonisolated final class CutURLProtocol: URLProtocol, @unchecked Sendable {
    nonisolated(unsafe) static var isOnline = false
    nonisolated(unsafe) static var status = 200
    nonisolated(unsafe) static var received: [String] = []
    nonisolated(unsafe) static var tokens: [String?] = []

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard Self.isOnline else {
            client?.urlProtocol(self, didFailWithError: URLError(.notConnectedToInternet))
            return
        }
        Self.received.append("\(request.httpMethod ?? "") \(request.url?.path() ?? "")\(request.url?.query().map { "?\($0)" } ?? "")")
        Self.tokens.append(request.value(forHTTPHeaderField: "Authorization"))
        let response = HTTPURLResponse(url: request.url!, statusCode: Self.status, httpVersion: nil, headerFields: nil)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data("{}".utf8))
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}

@Suite(.serialized)
struct SharpitOutboxTests {
    private let file = FileManager.default.temporaryDirectory.appending(path: "outbox-\(UUID().uuidString).json")
    private let session: URLSession

    init() {
        CutURLProtocol.isOnline = false
        CutURLProtocol.status = 200
        CutURLProtocol.received = []
        CutURLProtocol.tokens = []
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [CutURLProtocol.self]
        session = URLSession(configuration: configuration)
    }

    private func outbox(now: @escaping @Sendable () -> Date = Date.init) -> SharpitOutbox {
        SharpitOutbox(fileURL: file, session: session, now: now)
    }

    private func request(_ method: String, _ path: String, token: String = "old") -> URLRequest {
        var request = URLRequest(url: URL(string: "https://api.sharpit.app\(path)")!)
        request.httpMethod = method
        request.httpBody = Data("{}".utf8)
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        return request
    }

    private func write(_ method: String, _ path: String, as key: SharpitOutbox.Key, in outbox: SharpitOutbox, token: String = "old") async throws {
        try await SharpitRetry.run(keptAs: key, outbox: outbox, sleep: { _ in }) {
            let (_, response) = try await session.sharpitData(for: request(method, path, token: token))
            guard (200..<300).contains((response as? HTTPURLResponse)?.statusCode ?? 0) else { throw SharpitAPIError.server }
        }
    }

    @Test func aWriteMadeOfflineIsKeptThenSentInOrderWithAFreshToken() async throws {
        let outbox = outbox()
        await #expect(throws: SharpitOutbox.Kept.self) { try await write("POST", "/food", as: .change("food:1"), in: outbox) }
        await #expect(throws: SharpitOutbox.Kept.self) { try await write("DELETE", "/food/1", as: .change("food:1"), in: outbox) }

        CutURLProtocol.isOnline = true
        let outcomes = Outcomes()
        outbox.connect(token: { "fresh" }, onKept: {}, onOutcome: { outcomes.add($0) })
        await outbox.flush()

        #expect(CutURLProtocol.received == ["POST /food", "DELETE /food/1"])
        #expect(CutURLProtocol.tokens == ["Bearer fresh", "Bearer fresh"])
        #expect(outcomes.all == [.init(sent: 2, refused: 0)])
        #expect(outbox.isEmpty)
    }

    /// The app closed while offline: the next launch reads the same file.
    @Test func whatIsKeptSurvivesARelaunch() async throws {
        await #expect(throws: SharpitOutbox.Kept.self) { try await write("PUT", "/journal", as: .whole("journal"), in: outbox()) }
        #expect(outbox().writes.map(\.url.path) == ["/journal"])
    }

    /// The token is a credential: it never reaches the disk.
    @Test func theTokenIsNeverWrittenDown() async throws {
        await #expect(throws: SharpitOutbox.Kept.self) {
            try await write("PUT", "/journal", as: .whole("journal"), in: outbox(), token: "secret-token")
        }
        let kept = try String(decoding: Data(contentsOf: file), as: UTF8.self)
        #expect(!kept.contains("secret-token"))
    }

    @Test func aWholeWriteReplacesTheOneBeforeItAndAChangeDoesNot() async {
        let outbox = outbox()
        for _ in 0..<3 { try? await write("PUT", "/journal", as: .whole("journal"), in: outbox) }
        for _ in 0..<2 { try? await write("PATCH", "/session", as: .change("session"), in: outbox) }
        #expect(outbox.writes.map(\.method) == ["PUT", "PATCH", "PATCH"])
    }

    /// Clerk cannot renew a token offline: the write is still written down, and nothing is sent.
    @Test func aWriteWithoutATokenIsKeptUnsent() async {
        CutURLProtocol.isOnline = true
        let outbox = outbox()
        await #expect(throws: SharpitOutbox.Kept.self) {
            try await write("PUT", "/journal", as: .whole("journal"), in: outbox, token: SharpitOutboxCapture.offlineToken)
        }
        #expect(CutURLProtocol.received.isEmpty)
        #expect(outbox.writes.count == 1)
    }

    /// Back online with one still waiting: the new one goes behind it, never past it.
    @Test func aNewWriteNeverOvertakesOneThatWaits() async {
        let outbox = outbox()
        try? await write("POST", "/food", as: .change("food:1"), in: outbox)
        CutURLProtocol.isOnline = true
        try? await write("PATCH", "/food/1", as: .change("food:1"), in: outbox)
        #expect(CutURLProtocol.received.isEmpty)
        outbox.connect(token: { "fresh" }, onKept: {}, onOutcome: { _ in })
        await outbox.flush()
        #expect(CutURLProtocol.received == ["POST /food", "PATCH /food/1"])
    }

    /// A blip: the next try lands, and nothing is left behind to send twice.
    @Test func aBlipLeavesNothingInTheOutbox() async throws {
        let outbox = outbox()
        try await SharpitRetry.run(keptAs: .change("x"), outbox: outbox, sleep: { _ in
            #expect(outbox.writes.count == 1)
            CutURLProtocol.isOnline = true
        }) {
            _ = try await session.sharpitData(for: request("POST", "/food"))
        }
        #expect(CutURLProtocol.received == ["POST /food"])
        #expect(outbox.isEmpty)
    }

    /// The server answered: its word is final for the caller, and the outbox stays out of it.
    @Test func aRefusalIsNotKept() async {
        CutURLProtocol.isOnline = true
        CutURLProtocol.status = 500
        let outbox = outbox()
        await #expect(throws: SharpitAPIError.server) { try await write("POST", "/food", as: .change("food"), in: outbox) }
        #expect(outbox.isEmpty)
    }

    @Test func aServerDownKeepsTheWritesAndARefusalDropsOne() async {
        let outbox = outbox()
        try? await write("POST", "/food", as: .change("food"), in: outbox)
        outbox.connect(token: { "fresh" }, onKept: {}, onOutcome: { _ in })
        CutURLProtocol.isOnline = true
        CutURLProtocol.status = 503
        await outbox.flush()
        #expect(outbox.writes.count == 1)
        CutURLProtocol.status = 400
        let outcome = await outbox.flush()
        #expect(outcome == .init(sent: 0, refused: 1))
        #expect(outbox.isEmpty)
    }

    @Test func aChangeOlderThanTwoWeeksIsNotSent() async {
        let outbox = outbox()
        try? await write("POST", "/food", as: .change("food"), in: outbox)
        let later = self.outbox(now: { Date.now.addingTimeInterval(SharpitOutbox.lifetime + 60) })
        later.connect(token: { "fresh" }, onKept: {}, onOutcome: { _ in })
        CutURLProtocol.isOnline = true
        await later.flush()
        #expect(CutURLProtocol.received.isEmpty)
        #expect(later.isEmpty)
    }
}

private nonisolated final class Outcomes: @unchecked Sendable {
    private let lock = NSLock()
    private var stored: [SharpitOutbox.Outcome] = []
    func add(_ outcome: SharpitOutbox.Outcome) { lock.withLock { stored.append(outcome) } }
    var all: [SharpitOutbox.Outcome] { lock.withLock { stored } }
}
