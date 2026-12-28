import Foundation
import os
import Testing
@testable import Sharpit

/// A server that takes its time, answers each path, and counts what it was asked.
private nonisolated final class SlowServer: URLProtocol, @unchecked Sendable {
    struct State {
        var answers: [String: String] = [:]
        var asked: [String] = []
        var wait = 0.0
    }

    static let state = OSAllocatedUnfairLock(initialState: State())

    static func session(_ answers: [String: String], wait: Double = 0) -> URLSession {
        state.withLock { $0 = State(answers: answers, wait: wait) }
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [SlowServer.self]
        return URLSession(configuration: configuration)
    }

    override class func canInit(with _: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}

    override func startLoading() {
        guard let url = request.url else { return }
        let (body, wait) = Self.state.withLock { state in
            state.asked.append(url.path())
            return (state.answers[url.path()], state.wait)
        }
        DispatchQueue.global().asyncAfter(deadline: .now() + wait) { [self] in
            guard let response = HTTPURLResponse(url: url, statusCode: body == nil ? 503 : 200, httpVersion: nil, headerFields: nil) else { return }
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: Data((body ?? "").utf8))
            client?.urlProtocolDidFinishLoading(self)
        }
    }
}

@MainActor
@Suite(.serialized)
struct SharpitLastAnswerTests {
    private let base = URL(string: "https://api.example.test")!

    /// A year of sessions, as many as an athlete who trains every day.
    private static let year = "[" + (0..<365).map { day in
        #"{"id":"a\#(day)","type":"RUN","date":"\#(Date.now.addingTimeInterval(-Double(day) * 86_400).ISO8601Format(.iso8601.year().month().day().time(includingFractionalSeconds: true).timeZone(separator: .omitted)))","title":"Footing","duration":2700,"load":45}"#
    }.joined(separator: ",") + "]"

    private static let answers = [
        "/api/v1/goals": "[]", "/api/v1/goals/achievements": "[]", "/api/v1/planned-sessions": "[]", "/api/v1/training-plans": "null", "/api/v1/records": "{}",
        "/api/v1/activities": year,
        "/api/v1/coach-memory": #"{"entries":[],"profileContext":"Je cours le matin."}"#,
        "/api/v1/coach/weekly-review": #"{"review":{"id":"r","weekStart":"2026-12-21","content":"Belle semaine."}}"#,
        "/api/v1/coach/check-ins": "[]",
    ]

    /// The iPhone's own copies, in a folder of the test's.
    private func onItsOwnDisk(_ work: () async throws -> Void) async rethrows {
        let folder = URL.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        try await SharpitLastAnswer.$disk.withValue(ActivityDiskCache(directory: folder)) { try await work() }
    }

    /// The stores of three pages, new as after a launch.
    private struct Launch {
        let memory: CoachMemoryStore, review: WeeklyReviewStore, goals: GoalStore

        init(_ session: URLSession, _ base: URL) {
            memory = CoachMemoryStore(client: CoachMemoryClient(session: session, baseURL: base), tokenProvider: { "tok" })
            review = WeeklyReviewStore(client: WeeklyReviewClient(session: session, baseURL: base), tokenProvider: { "tok" })
            goals = GoalStore(
                client: GoalClient(session: session, baseURL: base), plannedSessionClient: PlannedSessionClient(session: session, baseURL: base, disk: nil),
                activityClient: ActivityClient(session: session, baseURL: base, disk: nil), tokenProvider: { "tok" }
            )
        }

        func load() async {
            async let one: Void = SharpitLastAnswer.load(memory) { await memory.load() }
            async let two: Void = SharpitLastAnswer.load(review) { await review.load() }
            async let three: Void = SharpitLastAnswer.load(goals) { await goals.load() }
            _ = await (one, two, three)
        }

        func recall() async {
            async let one: Void = SharpitLastAnswer.recall(memory) { await memory.load() }
            async let two: Void = SharpitLastAnswer.recall(review) { await review.load() }
            async let three: Void = SharpitLastAnswer.recall(goals) { await goals.load() }
            _ = await (one, two, three)
        }

        var stands: Bool {
            guard case .loaded = review.phase else { return false }
            return memory.profileContextText == "Je cours le matin." && goals.activities.count == 365
        }
    }

    @Test func aPageSeenOnceStandsBeforeTheServerIsAsked() async throws {
        try await onItsOwnDisk {
            let session = SlowServer.session(Self.answers, wait: 0.4)
            let clock = ContinuousClock()
            let first = Launch(session, base)
            let waited = await clock.measure { await first.load() }
            #expect(first.stands)
            let asked = SlowServer.state.withLock { $0.asked.count }

            let next = Launch(session, base)
            #expect(!next.stands)
            let recalled = await clock.measure { await next.recall() }
            #expect(next.stands)
            #expect(SlowServer.state.withLock { $0.asked.count } == asked, "recalling asks the server nothing")
            #expect(recalled * 4 < waited)
            print("LASTANSWER server=\(waited / .milliseconds(1)) ms iPhone=\(recalled / .milliseconds(1)) ms")

            // Then read for real, no more often than before.
            await next.load()
            #expect(SlowServer.state.withLock { $0.asked.count } == asked * 2)
        }
    }

    @Test func nothingKeptSaysNothing() async throws {
        await onItsOwnDisk {
            let launch = Launch(SlowServer.session([:]), base)
            await launch.recall()
            #expect(launch.review.phase == .loading)
            #expect(launch.memory.errorMessage == nil && !launch.memory.hasLoaded)
            #expect(launch.goals.errorMessage == nil && !launch.goals.hasAnswer)
        }
    }

    @Test func aFailedReadLeavesWhatWasShown() async throws {
        await onItsOwnDisk {
            await Launch(SlowServer.session(Self.answers), base).load()
            let offline = Launch(SlowServer.session([:]), base)
            await offline.load()
            #expect(offline.stands)
        }
    }

    @Test func theCopyFollowsEveryLaterRead() async throws {
        try await onItsOwnDisk {
            await Launch(SlowServer.session(Self.answers), base).load()
            // Read again by someone who never asked for a copy, after a change.
            let changed = CoachMemoryClient(session: SlowServer.session(["/api/v1/coach-memory": #"{"entries":[],"profileContext":"Je cours le soir."}"#]), baseURL: base)
            _ = try await changed.snapshot(token: "tok")
            let next = Launch(SlowServer.session([:]), base)
            await next.recall()
            #expect(next.memory.profileContextText == "Je cours le soir.")
        }
    }

    @Test func nothingIsWrittenWhileRecalling() async throws {
        await onItsOwnDisk {
            let client = CoachMemoryClient(session: SlowServer.session(["/api/v1/coach-memory": "{}"]), baseURL: base)
            #expect(await SharpitLastAnswer.recalled { try await client.saveProfileContext("x", token: "tok") } == nil)
            #expect(SlowServer.state.withLock { $0.asked.isEmpty })
        }
    }

    @Test func anAnswerAskedForBeforeASignOutIsNotKept() async throws {
        let url = base.appending(path: "/api/v1/goals")
        await onItsOwnDisk {
            await SharpitLastAnswer.keeping {
                let asked = SharpitLastAnswer.generation
                SharpitLastAnswer.forget()
                SharpitLastAnswer.keep(Data("[]".utf8), for: url, generation: asked)
                #expect(SharpitLastAnswer.kept(for: url) == nil)
                SharpitLastAnswer.keep(Data("[]".utf8), for: url, generation: SharpitLastAnswer.generation)
                #expect(SharpitLastAnswer.kept(for: url) != nil)
            }
            await SharpitLastAnswer.prune(now: .now.addingTimeInterval(29 * 86_400))
            #expect(SharpitLastAnswer.kept(for: url) != nil)
            await SharpitLastAnswer.prune(now: .now.addingTimeInterval(31 * 86_400))
            #expect(SharpitLastAnswer.kept(for: url) == nil)
        }
    }

    @Test func theSignOutTakesTheCopies() async throws {
        let folder = URL.temporaryDirectory.appending(path: UUID().uuidString)
        let disk = ActivityDiskCache(directory: folder), url = base.appending(path: "/api/v1/goals")
        await SharpitLastAnswer.$disk.withValue(disk) {
            await SharpitLastAnswer.keeping { SharpitLastAnswer.keep(Data("[]".utf8), for: url, generation: SharpitLastAnswer.generation) }
            #expect(SharpitLastAnswer.kept(for: url) != nil)
            disk.removeAll()
            #expect(SharpitLastAnswer.kept(for: url) == nil)
        }
    }

    @Test func twoReadsNeverShareACopy() throws {
        func key(_ address: String) throws -> String { SharpitLastAnswer.key(try #require(URL(string: "https://a.test" + address))) }
        #expect(try key("/api/v1/body/series?metric=hrv&range=1y") != key("/api/v1/body/series?metric=stress&range=1y"))
        let long = "/api/v1/strength-exercises/progression?name=" + String(repeating: "a", count: 200)
        #expect(try key(long + "b") != key(long + "c"))
        #expect(try key(long).count < 20)
    }

    @Test func theYearIsAskedForTheSameWayAllDay() async throws {
        await onItsOwnDisk {
            let morning = Date(timeIntervalSince1970: 1_798_351_200)
            let client = ActivityClient(session: SlowServer.session(Self.answers), baseURL: base, disk: nil)
            _ = await SharpitLastAnswer.keeping { try? await client.lastYear(token: "tok", now: morning) }
            let evening = await SharpitLastAnswer.recalled { try await client.lastYear(token: "tok", now: morning.addingTimeInterval(40_000)) }
            #expect(evening?.count == 365)
        }
    }
}
