import Foundation
import Testing
@testable import Sharpit

/// The made-up day, with an Apple Health of the test's own.
private struct DayWithHealth: SleepServing, RecoveryServing, EffortServing, SteelHeartReading {
    let isSilent: Bool
    private let day = SteelDemoDay(state: .day)

    init(isSilent: Bool) { self.isSilent = isSilent }

    func sleep(trainingDayId: String, token: String) async throws -> V1SleepResponse { try await day.sleep(trainingDayId: trainingDayId, token: token) }
    func recovery(trainingDayId: String, token: String) async throws -> V1RecoveryResponse { try await day.recovery(trainingDayId: trainingDayId, token: token) }
    func effort(trainingDayId: String, token: String) async throws -> V1EffortResponse { try await day.effort(trainingDayId: trainingDayId, token: token) }

    func beats(on _: Date) async -> [SteelBeat] {
        if isSilent { try? await Task.sleep(for: .seconds(3_600)) }
        return [SteelBeat(hour: 8, bpm: 61)]
    }

    func moves(on _: Date) async -> [SteelMove] {
        if isSilent { try? await Task.sleep(for: .seconds(3_600)) }
        return [SteelMove(hour: 8, steps: 420)]
    }
}

@MainActor
struct SteelDayStoreHealthTests {
    private func store(isSilent: Bool) -> SteelDayStore {
        let day = SteelDemoDay(state: .day)
        return SteelDayStore(
            today: day, signals: DayWithHealth(isSilent: isSilent), nutrition: day, status: SteelDemoStatus(isSick: false),
            wellness: SteelDemoWellness(), tokenProvider: { "demo" }, modelContext: nil
        )
    }

    /// Pages stayed blank, and the season and the sync were never read, while Apple Health kept silent.
    @Test(.timeLimit(.minutes(1))) func theDayIsReadWhileAppleHealthKeepsSilent() async {
        let store = store(isSilent: true)
        await store.load()
        #expect(store.sleep != nil)
        #expect(store.recovery != nil)
        #expect(store.effort != nil)
    }

    @Test(.timeLimit(.minutes(1))) func whatAppleHealthSaysComesWhenItAnswers() async throws {
        let store = store(isSilent: false)
        await store.load()
        while store.reads[TrainingDayId.today()]?.moves.isEmpty != false { try await Task.sleep(for: .milliseconds(10)) }
        #expect(store.reads[TrainingDayId.today()]?.moves.first?.steps == 420)
        #expect(store.reads[TrainingDayId.today()]?.beats.isEmpty == false)
    }
}
