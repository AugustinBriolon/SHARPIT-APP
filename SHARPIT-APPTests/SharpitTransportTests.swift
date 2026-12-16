import Foundation
import Testing
@testable import Sharpit

/// Fails the first `failures` requests with `error`, then answers 200.
private nonisolated final class FlakyURLProtocol: URLProtocol, @unchecked Sendable {
    nonisolated(unsafe) static var hits = 0
    nonisolated(unsafe) static var failures = 0
    nonisolated(unsafe) static var error = URLError(.networkConnectionLost)

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        Self.hits += 1
        if Self.hits <= Self.failures {
            client?.urlProtocol(self, didFailWithError: Self.error)
            return
        }
        let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data("{}".utf8))
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}

@Suite(.serialized)
struct SharpitTransportTests {
    private func session(failing failures: Int, with error: URLError = URLError(.networkConnectionLost)) -> URLSession {
        FlakyURLProtocol.hits = 0
        FlakyURLProtocol.failures = failures
        FlakyURLProtocol.error = error
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [FlakyURLProtocol.self]
        return URLSession(configuration: configuration)
    }

    private func request(_ method: String) -> URLRequest {
        var request = URLRequest(url: URL(string: "https://sharpit.app/api/v1/today")!)
        request.httpMethod = method
        return request
    }

    /// The first read after the app comes back often dies on a connection iOS closed.
    @Test func aReadDroppedInTransitIsAskedAgain() async throws {
        let session = session(failing: 2)
        let (data, _) = try await session.sharpitData(for: request("GET"), sleep: { _ in })
        #expect(data == Data("{}".utf8))
        #expect(FlakyURLProtocol.hits == 3)
    }

    @Test func aReadThatKeepsFailingIsATransportFailure() async {
        let session = session(failing: 10)
        await #expect(throws: SharpitAPIError.transport) {
            _ = try await session.sharpitData(for: request("GET"), sleep: { _ in })
        }
        #expect(FlakyURLProtocol.hits == URLSession.sharpitReadAttempts)
    }

    /// `SharpitRetry` owns a write's retries: sent twice here, it could be applied twice.
    @Test func aWriteIsSentOnce() async {
        let session = session(failing: 1)
        await #expect(throws: SharpitAPIError.transport) {
            _ = try await session.sharpitData(for: request("POST"), sleep: { _ in })
        }
        #expect(FlakyURLProtocol.hits == 1)
    }

    /// A screen left mid-read is not a network failure.
    @Test func aCancelledRequestIsACancellationNotAnOutage() async {
        let session = session(failing: 1, with: URLError(.cancelled))
        await #expect(throws: CancellationError.self) {
            _ = try await session.sharpitData(for: request("GET"), sleep: { _ in })
        }
        #expect(FlakyURLProtocol.hits == 1)
    }

    @Test func aReadThatTimedOutIsNotAskedAgain() async {
        let session = session(failing: 1, with: URLError(.timedOut))
        await #expect(throws: SharpitAPIError.transport) {
            _ = try await session.sharpitData(for: request("GET"), sleep: { _ in })
        }
        #expect(FlakyURLProtocol.hits == 1)
    }
}

// MARK: - Shared reads

/// Answers 200 with a counter, after a short wait so concurrent reads overlap.
private nonisolated final class CountingURLProtocol: URLProtocol, @unchecked Sendable {
    nonisolated(unsafe) static var hits = 0

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        Self.hits += 1
        let hit = Self.hits
        DispatchQueue.global().asyncAfter(deadline: .now() + 0.05) { [self] in
            let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: Data("\(hit)".utf8))
            client?.urlProtocolDidFinishLoading(self)
        }
    }

    override func stopLoading() {}
}

private nonisolated final class Clock: @unchecked Sendable {
    var now = Date(timeIntervalSince1970: 0)
}

@Suite(.serialized)
struct SharpitReadShareTests {
    private func session() -> URLSession {
        CountingURLProtocol.hits = 0
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [CountingURLProtocol.self]
        return URLSession(configuration: configuration)
    }

    private func request(_ method: String, path: String = "/api/v1/athlete-profile", token: String = "a") -> URLRequest {
        var request = URLRequest(url: URL(string: "https://sharpit.app\(path)")!)
        request.httpMethod = method
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        return request
    }

    /// Ten places ask for the profile at launch: the server hears it once.
    @Test func readsAskedTogetherAreSentOnce() async throws {
        let session = session()
        let reads = SharpitReadShare()
        let request = request("GET")
        try await withThrowingTaskGroup(of: Data.self) { group in
            for _ in 0..<10 {
                group.addTask { try await session.sharpitData(for: request, reads: reads, sleep: { _ in }).0 }
            }
            for try await data in group { #expect(data == Data("1".utf8)) }
        }
        #expect(CountingURLProtocol.hits == 1)
    }

    /// A week being written is asked about every second: memory froze it fifteen seconds at a time.
    @Test func aFreshReadIsNeverAnsweredFromMemory() async throws {
        let session = session()
        let reads = SharpitReadShare()
        _ = try await session.sharpitData(for: request("GET"), reads: reads, sleep: { _ in })
        let (data, _) = try await session.sharpitData(for: request("GET"), reads: reads, isFresh: true, sleep: { _ in })
        #expect(data == Data("2".utf8))
        #expect(CountingURLProtocol.hits == 2)
    }

    @Test func aReadAnsweredAMomentAgoIsAnsweredFromMemory() async throws {
        let session = session()
        let clock = Clock()
        let reads = SharpitReadShare(now: { clock.now })
        _ = try await session.sharpitData(for: request("GET"), reads: reads, sleep: { _ in })
        clock.now += SharpitReadShare.reuseFor - 1
        _ = try await session.sharpitData(for: request("GET"), reads: reads, sleep: { _ in })
        #expect(CountingURLProtocol.hits == 1)

        clock.now += 2
        let (data, _) = try await session.sharpitData(for: request("GET"), reads: reads, sleep: { _ in })
        #expect(data == Data("2".utf8))
        #expect(CountingURLProtocol.hits == 2)
    }

    /// After a change, the next read must show it.
    @Test func aWriteSendsTheNextReadToTheServer() async throws {
        let session = session()
        let reads = SharpitReadShare()
        _ = try await session.sharpitData(for: request("GET"), reads: reads, sleep: { _ in })
        _ = try await session.sharpitData(for: request("PATCH"), reads: reads, sleep: { _ in })
        _ = try await session.sharpitData(for: request("GET"), reads: reads, sleep: { _ in })
        #expect(CountingURLProtocol.hits == 3)
    }

    @Test func anotherAddressOrAccountIsItsOwnRead() async throws {
        let session = session()
        let reads = SharpitReadShare()
        _ = try await session.sharpitData(for: request("GET"), reads: reads, sleep: { _ in })
        _ = try await session.sharpitData(for: request("GET", path: "/api/v1/today"), reads: reads, sleep: { _ in })
        _ = try await session.sharpitData(for: request("GET", token: "b"), reads: reads, sleep: { _ in })
        #expect(CountingURLProtocol.hits == 3)
    }
}
