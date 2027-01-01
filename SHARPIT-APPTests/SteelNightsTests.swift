import Foundation
import os
import Testing
@testable import Sharpit

/// The made-up nights, every question to the server counted.
private final class CountedNights: SleepServing, RecoveryServing, EffortServing, SleepNightsServing, BodyDaysServing, SteelHeartReading {
    private let day = SteelDemoBodyDay()
    private let asked = OSAllocatedUnfairLock(initialState: [String]())
    /// Today's answer as an app before this one kept it: without the months behind it.
    let isOld: Bool

    init(isOld: Bool = false) { self.isOld = isOld }

    var calls: [String] { asked.withLock { $0 } }
    private func count(_ call: String) { asked.withLock { $0.append(call) } }

    func sleep(trainingDayId: String, token: String) async throws -> V1SleepResponse {
        count("sleep")
        var night = try await day.sleep(trainingDayId: trainingDayId, token: token)
        if isOld { night.reading = nil }
        return night
    }

    func sleepNights(until: String?, token: String) async throws -> [V1SleepResponse] {
        if SharpitLastAnswer.isRecalling { throw CancellationError() }
        count("nights")
        try await Task.sleep(for: .milliseconds(20))
        return try await day.sleepNights(until: until, token: token)
    }

    func bodyDays(until: String?, token: String) async throws -> [V1BodyDay] {
        if SharpitLastAnswer.isRecalling { throw CancellationError() }
        count("days")
        return try await day.bodyDays(until: until, token: token)
    }

    func recovery(trainingDayId: String, token: String) async throws -> V1RecoveryResponse {
        count("recovery")
        return try await day.recovery(trainingDayId: trainingDayId, token: token)
    }

    func effort(trainingDayId: String, token: String) async throws -> V1EffortResponse {
        count("effort")
        return try await day.effort(trainingDayId: trainingDayId, token: token)
    }

    func beats(on _: Date) async -> [SteelBeat] { [] }
    func moves(on _: Date) async -> [SteelMove] { [] }
}

@MainActor
@Suite("Turning the nights")
struct SteelNightsTests {
    private func store(_ signals: CountedNights) -> SteelBodyStore {
        let day = SteelDemoDay(state: .day)
        return SteelBodyStore(
            day: SteelDayStore(
                today: day, signals: signals, nutrition: day, status: SteelDemoStatus(isSick: false), wellness: SteelDemoWellness(), tokenProvider: { "demo" }, modelContext: nil
            ),
            services: SteelBodyDemo.services, tokenProvider: { "demo" }, modelContext: nil
        )
    }

    private func day(_ back: Int) throws -> String { try #require(SteelDayStore.day(TrainingDayId.today(), moved: -back)) }

    @Test("Three weeks turned one by one ask for one answer, and every page is whole from its first frame")
    func oneCallForThreeWeeks() async throws {
        let signals = CountedNights(), store = store(signals)
        await store.openNight(TrainingDayId.today())
        let opened = signals.calls
        #expect(opened.filter { $0 == "nights" }.count == 1)
        for back in 1...21 {
            let night = try #require(store.day.night(try day(back)))
            #expect(night.reading != nil)
            #expect(store.course(of: night) != nil)
            await store.openNight(try day(back))
        }
        #expect(signals.calls == opened)
    }

    @Test("The month before is asked for ahead, once, and is there before the finger")
    func olderMonth() async throws {
        let signals = CountedNights(), store = store(signals)
        for back in 20...40 {
            await store.openNight(try day(back))
            #expect(store.day.night(try day(back + 1))?.reading != nil)
        }
        #expect(signals.calls.filter { $0 == "nights" }.count <= 3)
        #expect(!signals.calls.contains("sleep"))
    }

    @Test("The app opening and the page touched at once share one answer")
    func joined() async throws {
        let signals = CountedNights(), store = store(signals)
        async let first: Void = store.day.readNights(around: TrainingDayId.today())
        async let second: Void = store.day.readNights(around: TrainingDayId.today())
        _ = await (first, second)
        #expect(signals.calls == ["nights"])
    }

    @Test("Today's night kept without its months borrows them, and never shows without")
    func lentMonths() async throws {
        let signals = CountedNights(isOld: true), store = store(signals)
        await store.openNight(TrainingDayId.today())
        #expect(store.day.night(TrainingDayId.today())?.reading != nil)
    }

    @Test("Pulled down, the month is read again")
    func refreshed() async throws {
        let signals = CountedNights(), store = store(signals)
        await store.openNight(try day(3))
        await store.refreshNight(try day(3))
        #expect(signals.calls.filter { $0 == "nights" }.count == 2)
    }

    @Test("The recovery and the effort of three weeks come in one answer, whole from their first frame")
    func oneCallForThreeWeeksOfBody() async throws {
        let signals = CountedNights(), store = store(signals)
        await store.openBodyDay(TrainingDayId.today())
        let opened = signals.calls
        #expect(opened.filter { $0 == "days" }.count == 1)
        for back in 1...21 {
            let shown = try day(back)
            #expect(store.day.recovery(on: shown)?.readinessScore != nil)
            #expect(store.day.effort(on: shown)?.strain.score != nil)
            #expect(!store.day.battery(on: shown).levels.isEmpty && !store.day.beats(on: shown).isEmpty)
            await store.openBodyDay(shown)
        }
        #expect(signals.calls == opened)
    }

    @Test("The app's own client reads by the month: a conformance forgotten would only show on a phone")
    func realClient() {
        let client: Any = SharpitClient()
        #expect(client is any SleepNightsServing)
        #expect(client is any BodyDaysServing)
    }
}
