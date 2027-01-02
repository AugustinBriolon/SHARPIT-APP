import Foundation
import Testing
@testable import Sharpit

private func utcDate(_ value: String) -> Date {
    let formatter = ISO8601DateFormatter()
    formatter.formatOptions = [.withInternetDateTime]
    return formatter.date(from: value)!
}

private var utcCalendar: Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "UTC")!
    return calendar
}

// MARK: - Disconnecting a source

@Test func eachDisconnectableSourcePostsToItsOwnV1Route() {
    #expect(DisconnectableSource.strava.path == "/api/v1/strava/disconnect")
    #expect(DisconnectableSource.withings.path == "/api/v1/withings/disconnect")
    #expect(DisconnectableSource.google.path == "/api/v1/google/disconnect")
    #expect(DisconnectableSource.garmin.path == "/api/v1/garmin/disconnect")
    #expect(DisconnectableSource.google.confirmationTitle == "Déconnecter Google Agenda ?")
}

@Test func theSourcesFooterSaysSourcesConnectInApp() {
    #expect(DisconnectableSource.oauthConnectable == [.withings, .google, .strava, .garmin])
}

@Test func aFailedDisconnectionSaysTheServersReasonOrTheFix() {
    #expect(ConnectionsReadout.disconnectFailure(.withings, error: SharpitAPIError.message("Déconnexion échouée")) == "Déconnexion échouée")
    #expect(ConnectionsReadout.disconnectFailure(.google, error: SharpitAPIError.transport) == "Hors ligne : Google Agenda reste relié")
    #expect(ConnectionsReadout.disconnectFailure(.strava, error: SharpitAPIError.server).hasPrefix("Déconnexion de Strava impossible"))
}

private nonisolated final class SourcesStubURLProtocol: URLProtocol, @unchecked Sendable {
    nonisolated(unsafe) static var status = 200
    nonisolated(unsafe) static var responseData = Data()
    nonisolated(unsafe) static var lastRequest: URLRequest?

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        Self.lastRequest = request
        let response = HTTPURLResponse(url: request.url!, statusCode: Self.status, httpVersion: nil, headerFields: nil)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Self.responseData)
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}

@Suite(.serialized)
struct SourcesNetworkTests {
    private func session(status: Int, response: String) -> URLSession {
        SourcesStubURLProtocol.status = status
        SourcesStubURLProtocol.responseData = Data(response.utf8)
        SourcesStubURLProtocol.lastRequest = nil
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [SourcesStubURLProtocol.self]
        return URLSession(configuration: configuration)
    }

    private let base = URL(string: "https://api.example.test")!

    @Test func disconnectingPostsWithTheBearer() async throws {
        let client = SourceDisconnectClient(session: session(status: 200, response: #"{"ok":true}"#), baseURL: base)
        try await client.disconnect(.withings, token: "tok")
        let request = try #require(SourcesStubURLProtocol.lastRequest)
        #expect(request.httpMethod == "POST")
        #expect(request.url?.absoluteString == "https://api.example.test/api/v1/withings/disconnect")
        #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer tok")
    }

    @Test func aServerFailureOnDisconnectIsRetryable() async {
        let client = SourceDisconnectClient(session: session(status: 500, response: #"{"error":"Déconnexion échouée"}"#), baseURL: base)
        await #expect(throws: SharpitAPIError.server) {
            try await client.disconnect(.google, token: "tok")
        }
    }

    @Test func theExportIsTheServersJSONObject() async throws {
        let client = PrivacyExportClient(session: session(status: 200, response: #"{"profile":{"id":"a1"}}"#), baseURL: base)
        let data = try await client.exportData(token: "tok")
        #expect(PrivacyExport.isJSONObject(data))
        #expect(SourcesStubURLProtocol.lastRequest?.url?.absoluteString == "https://api.example.test/api/v1/privacy/export")
        #expect(SourcesStubURLProtocol.lastRequest?.httpMethod == "GET")
    }

    @Test func anExportThatIsNotJSONIsAServerFailure() async {
        let client = PrivacyExportClient(session: session(status: 200, response: "<html></html>"), baseURL: base)
        await #expect(throws: SharpitAPIError.server) {
            try await client.exportData(token: "tok")
        }
    }
}

// MARK: - Data export

@Test func theExportFileIsNamedByItsDayNeverByTheAthlete() {
    let name = PrivacyExport.fileName(on: utcDate("2026-10-05T09:30:00Z"), calendar: utcCalendar)
    #expect(name == "sharpit-export-2026-10-05.json")
}

@Test func theExportIsWrittenToATemporaryFile() throws {
    let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: directory) }
    let data = Data(#"{"a":1}"#.utf8)
    let url = try PrivacyExport.write(data, on: .now, in: directory)
    #expect(try Data(contentsOf: url) == data)
    #expect(url.pathExtension == "json")
}
