import Foundation
import Testing
@testable import Sharpit

private nonisolated final class FreshReadURLProtocol: URLProtocol, @unchecked Sendable {
    nonisolated(unsafe) static var responseData = Data()
    nonisolated(unsafe) static var requests = 0

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        Self.requests += 1
        let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Self.responseData)
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}

/// A swim's lengths reached the server after its detail was kept: opening the session showed the
/// old copy for 12 h (the athlete's remark, 2026-11-30). The page now always asks the server.
@Test func openingASessionReadsTheServerPastAFreshKeptCopy() async throws {
    let disk = ActivityDiskCache(directory: FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory))
    disk.write(Data(#"{"id":"s1","type":"SWIM","date":"2026-11-24T18:10:00Z","swimMetrics":{"distanceM":2050}}"#.utf8), .detail, id: "s1")
    FreshReadURLProtocol.responseData = Data(#"""
    {"id":"s1","type":"SWIM","date":"2026-11-24T18:10:00Z","swimMetrics":{"distanceM":2050,"sets":6,
     "lengths":[{"startSec":0,"durationSec":49,"distanceM":50,"active":true,"strokes":11,"stroke":"freestyle"}]}}
    """#.utf8)
    FreshReadURLProtocol.requests = 0
    let configuration = URLSessionConfiguration.ephemeral
    configuration.protocolClasses = [FreshReadURLProtocol.self]
    let client = ActivityClient(session: URLSession(configuration: configuration), baseURL: URL(string: "https://api.example.test")!, disk: disk)

    let kept = try await client.activity(id: "s1", token: "t")
    #expect(kept.swimLengths.isEmpty)
    #expect(FreshReadURLProtocol.requests == 0)

    let fresh = try await client.freshActivity(id: "s1", token: "t")
    #expect(FreshReadURLProtocol.requests == 1)
    #expect(fresh.swimLengths.count == 1)
    #expect(fresh.swimSets == 6)
}
