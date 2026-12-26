import Foundation
import SwiftData
import Testing
@testable import Sharpit

private actor StubThresholdTests: ThresholdTestServing {
    var answer: V1ThresholdTestStatus
    var applyFails: ThresholdTestFailure?
    private(set) var scheduled: [(String, String)] = []
    private(set) var replaced: [String?] = []
    private(set) var reads = 0
    var scheduleFails = false
    func failSchedule() { scheduleFails = true }
    private(set) var applied: [(String, Int?, Int?)] = []

    init(_ answer: V1ThresholdTestStatus) { self.answer = answer }
    func failApply(_ failure: ThresholdTestFailure?) { applyFails = failure }

    func status(token: String) async throws -> V1ThresholdTestStatus {
        reads += 1
        return answer
    }
    func schedule(testId: String, date: String, replacing sessionId: String?, token: String) async throws {
        if scheduleFails { throw SharpitAPIError.server }
        scheduled.append((testId, date))
        replaced.append(sessionId)
    }
    func apply(sessionId: String, seconds400: Int?, seconds200: Int?, token: String) async throws {
        if let applyFails { throw applyFails }
        applied.append((sessionId, seconds400, seconds200))
    }
}

private let statusJSON = #"""
{"apiVersion":1,
 "due":[{"sport":"RUN","testId":"run-threshold-30","title":"Test seuil · 30 min","summary":"30 minutes au maximum."}],
 "scheduled":[{"sessionId":"s2","testId":"bike-ftp-20","date":"2026-12-02"}],
 "results":[
   {"sessionId":"s1","testId":"bike-ftp-20","date":"2026-11-28","measured":{"ftpW":247},"current":{"ftpW":230},"needsSwimTimes":false},
   {"sessionId":"s3","testId":"swim-css","date":"2026-11-29","measured":null,"current":{"swimCssSecPer100m":null},"needsSwimTimes":true}
 ]}
"""#

@MainActor
@Suite struct ThresholdTestsTests {
    private func status() throws -> V1ThresholdTestStatus {
        try JSONDecoder().decode(V1ThresholdTestStatus.self, from: Data(statusJSON.utf8))
    }

    @Test func theStatusDecodesTheServersAnswer() throws {
        let decoded = try status()
        #expect(decoded.due.map(\.testId) == ["run-threshold-30"])
        #expect(decoded.scheduled.first?.date == "2026-12-02")
        #expect(decoded.results.first?.measured?.ftpW == 247)
        #expect(decoded.results.last?.needsSwimTimes == true)
        #expect(decoded.results.last?.measured == nil)
    }

    @Test func theSectionOpensOnTheAnswerKeptOnTheIPhone() async throws {
        let context = ModelContext(try SharpitPersistence.makeContainer(inMemory: true))
        let first = ThresholdTestStore(client: StubThresholdTests(try status()), tokenProvider: { "t" }, modelContext: context)
        #expect(first.status == nil)
        await first.load()

        let reopened = ThresholdTestStore(client: StubThresholdTests(try status()), tokenProvider: { "t" }, modelContext: context)
        #expect(reopened.status == first.status)
        #expect(reopened.status?.due.map(\.testId) == ["run-threshold-30"])
    }

    @Test func aTestIsPlannedOnTheDayPicked() async throws {
        let client = StubThresholdTests(try status())
        let store = ThresholdTestStore(client: client, tokenProvider: { "t" })
        await store.load()
        let due = try #require(store.status?.due.first)

        #expect(await store.schedule(due, on: "2026-12-03"))
        #expect(await client.scheduled.map(\.0) == ["run-threshold-30"])
        #expect(await client.scheduled.map(\.1) == ["2026-12-03"])
    }

    @Test func aSwimResultIsAppliedWithItsTwoTimes() async throws {
        let client = StubThresholdTests(try status())
        let store = ThresholdTestStore(client: client, tokenProvider: { "t" })
        await store.load()
        let swim = try #require(store.status?.results.last)

        #expect(await store.apply(swim, seconds400: 360, seconds200: 168))
        let applied = await client.applied
        #expect(applied.first?.0 == "s3")
        #expect(applied.first?.1 == 360)
        #expect(applied.first?.2 == 168)
    }

    @Test func anUnreadableResultSaysWhy() async throws {
        let client = StubThresholdTests(try status())
        await client.failApply(.unreadable)
        let store = ThresholdTestStore(client: client, tokenProvider: { "t" })
        await store.load()
        let bike = try #require(store.status?.results.first)

        #expect(await store.apply(bike) == false)
        #expect(store.error?.contains("puissance") == true)
    }

    @Test func valuesReadAsTheAthleteKnowsThem() {
        #expect(ThresholdTestReadout.values(.init(ftpW: 247)) == "247 W")
        #expect(ThresholdTestReadout.values(.init(runThresholdPaceSecPerKm: 250, lthr: 172)) == "4:10 /km · 172 bpm")
        #expect(ThresholdTestReadout.values(.init(swimCssSecPer100m: 96)) == "1:36 /100 m")
        #expect(ThresholdTestReadout.values(.init()) == nil)
    }

    @Test func aTypedTimeIsMinutesAndSeconds() {
        #expect(ThresholdTestReadout.seconds(from: "6:00") == 360)
        #expect(ThresholdTestReadout.seconds(from: " 2:48 ") == 168)
        #expect(ThresholdTestReadout.seconds(from: "2:75") == nil)
        #expect(ThresholdTestReadout.seconds(from: "168") == nil)
    }

    @Test func theDaysOfferedAreTheNextSeven() throws {
        let calendar = Calendar(identifier: .gregorian)
        let now = try #require(calendar.date(from: DateComponents(year: 2026, month: 11, day: 30, hour: 9)))
        let days = ThresholdTestReadout.days(from: now, calendar: calendar)
        #expect(days.count == 7)
        #expect(days.first?.id == "2026-11-30")
        #expect(days.last?.id == "2026-12-06")
    }
}

// MARK: - The proposal (SHARPIT ADR-237)

private let proposalJSON = #"""
{"apiVersion":1,"due":[],"scheduled":[],"results":[],
 "proposal":{"sport":"BIKE","testId":"bike-ftp-20","title":"Test FTP · 20 min","reason":"estimated","date":"2027-01-07","replaces":{"sessionId":"s9","title":"Seuil"}}}
"""#

@Test func aProposalIsReadAndAnOlderAnswerHasNone() throws {
    let status = try JSONDecoder().decode(V1ThresholdTestStatus.self, from: Data(proposalJSON.utf8))
    let proposal = try #require(status.proposal)
    #expect(proposal.replaces == .init(sessionId: "s9", title: "Seuil"))
    #expect(SteelTestWords.offer(proposal) == "Jeudi, test vélo au lieu de « Seuil »,")
    #expect(try JSONDecoder().decode(V1ThresholdTestStatus.self, from: Data(statusJSON.utf8)).proposal == nil)
}

@MainActor
@Test func aYesTurnsTheSessionIntoTheTest() async throws {
    let stub = StubThresholdTests(try JSONDecoder().decode(V1ThresholdTestStatus.self, from: Data(proposalJSON.utf8)))
    let store = ThresholdTestStore(client: stub, tokenProvider: { "t" })
    await store.load()
    let proposal = try #require(store.status?.proposal)
    #expect(await store.accept(proposal))
    #expect(await stub.scheduled.first?.1 == "2027-01-07")
    #expect(await stub.replaced == ["s9"])
    // The session moved meanwhile: said, and the plan's answer read again.
    await stub.failSchedule()
    let before = await stub.reads
    #expect(await store.accept(proposal) == false)
    #expect(store.error != nil)
    #expect(await stub.reads == before + 1)
}

@Test func aTestPutOffComesBackAMonthLater() {
    let now = Date(timeIntervalSince1970: 1_800_000_000)
    let kept = SteelTestLater.puttingOff("bike-ftp-20", in: "", now: now)
    #expect(SteelTestLater.isPutOff("bike-ftp-20", in: kept, now: now.addingTimeInterval(27 * 86_400)))
    #expect(!SteelTestLater.isPutOff("bike-ftp-20", in: kept, now: now.addingTimeInterval(29 * 86_400)))
    #expect(!SteelTestLater.isPutOff("swim-css", in: kept, now: now))
    let both = SteelTestLater.puttingOff("swim-css", in: kept, now: now)
    #expect(SteelTestLater.isPutOff("bike-ftp-20", in: both, now: now) && SteelTestLater.isPutOff("swim-css", in: both, now: now))
    #expect(!SteelTestLater.isPutOff("bike-ftp-20", in: "n’importe quoi", now: now))
}
