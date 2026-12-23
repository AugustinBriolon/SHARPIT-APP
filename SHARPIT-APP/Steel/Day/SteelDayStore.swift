import Foundation
import Observation
import SwiftData

/// Everything Jour reads, over the stores and clients the shipped Résumé already uses. Each measure
/// is read on its own: one that fails leaves its dash and never holds the page.
@Observable
final class SteelDayStore {
    let today: TodayStore
    let nutrition: NutritionTodayStore
    let status: ActivityStatusStore
    private(set) var sleep: V1SleepResponse?
    private(set) var recovery: V1RecoveryResponse?
    private(set) var effort: V1EffortResponse?
    /// This morning's answer, nil until it is known whether there is one.
    private(set) var hasFeeling: Bool?

    private let signals: any SleepServing & RecoveryServing & EffortServing
    private let wellness: any WellnessServing
    private let tokenProvider: () async throws -> String

    init(
        today: any TodayServing,
        signals: any SleepServing & RecoveryServing & EffortServing,
        nutrition: any NutritionServing,
        status: any ActivityStatusServing,
        wellness: any WellnessServing,
        tokenProvider: @escaping () async throws -> String,
        modelContext: ModelContext?
    ) {
        self.today = TodayStore(client: today, tokenProvider: tokenProvider, modelContext: modelContext)
        self.nutrition = NutritionTodayStore(client: nutrition, tokenProvider: tokenProvider, modelContext: modelContext)
        self.status = ActivityStatusStore(client: status, tokenProvider: tokenProvider)
        self.signals = signals
        self.wellness = wellness
        self.tokenProvider = tokenProvider
    }

    func load(force: Bool = false) async {
        let day = today.dayId
        // Never back to loading: a second read asked for as the first one lands (the app coming back)
        // would find the day fresh, read nothing, and leave the page waiting.
        async let fold: Void = today.load(resetToLoading: false, force: force)
        async let food: Void = force ? nutrition.load(trainingDayId: day) : nutrition.loadIfNeeded(trainingDayId: day)
        async let mode: Void = force ? status.load() : status.loadIfNeeded()
        async let body: Void = loadSignals(day: day)
        _ = await (fold, food, mode, body)
    }

    func select(day: Date) async {
        (sleep, recovery, effort) = (nil, nil, nil)
        await today.select(day: day)
        await load(force: true)
    }

    private func loadSignals(day: String) async {
        guard let token = try? await tokenProvider() else { return }
        async let night = try? signals.sleep(trainingDayId: day, token: token)
        async let body = try? signals.recovery(trainingDayId: day, token: token)
        async let strain = try? signals.effort(trainingDayId: day, token: token)
        async let feeling = try? wellness.wellnessCheckinStatus(token: token)
        let (readNight, readBody, readStrain, readFeeling) = await (night, body, strain, feeling)
        // A late answer for a day left since must not stand under another one's date.
        guard day == today.dayId else { return }
        if let readNight { sleep = readNight }
        if let readBody { recovery = readBody }
        if let readStrain { effort = readStrain }
        if let readFeeling { hasFeeling = readFeeling.completed }
    }

    /// The morning was said whole, on its own page.
    func said() { hasFeeling = true }

    /// Sends the one-word morning answer behind the page, as the shipped sheet does.
    func answer(_ feeling: SessionFeeling, onVerdict: @escaping () -> Void) {
        guard let athlete = UserDefaults.standard.string(forKey: LocalAccountData.ownerKey) else { return }
        let checkIn = RessentiDuJourStore(client: wellness, tokenProvider: tokenProvider, athleteId: athlete)
        checkIn.feeling = feeling
        hasFeeling = true
        checkIn.submitOptimistic(onConfirmed: { _ in onVerdict() }, onFailed: { [weak self] in
            self?.hasFeeling = false
            SharpitWriteFailures.shared.report(RessentiDuJourStore.saveFailureMessage)
        })
    }

    // MARK: - Read

    var fold: TodayFold? {
        if case .loaded(let fold) = today.phase, fold.trainingDayId == today.dayId { return fold }
        return nil
    }

    var isWaitingForData: Bool {
        if case .empty = today.phase { return true }
        return false
    }

    func facts(sessions: [SteelSession]) -> SteelDayFacts {
        SteelDayFacts(
            sessions: sessions,
            status: today.isToday ? status.current : .active,
            race: fold?.race.flatMap { $0.result == nil ? $0.title : nil },
            proposal: fold?.morningProposal.map {
                .init(isEasier: $0.direction == .down, minutes: $0.to.durationMin, why: $0.why)
            },
            instruction: fold?.plate.safeInstruction,
            caloriesLeft: caloriesLeft,
            bedtime: (sleep?.tonight?.bedtimeMin ?? sleep?.recommendedBedtimeMin).map { minutes in
                // Minutes after midnight: a bedtime at 00:30 belongs to the evening before.
                minutes / 60 + (minutes < 720 ? 24 : 0)
            },
            wake: sleep?.wakeMin.map { $0 / 60 },
            isWaitingForData: isWaitingForData
        )
    }

    var gauges: [SteelGauge] {
        let eaten: V1NutritionDay? = if case .loaded(let day) = nutrition.phase { day } else { nil }
        return [
            .sleep(minutes: sleep?.durationMin, target: sleep?.targetMin),
            .recovery(hrv: recovery?.today.hrv, low: recovery?.today.hrvBaselineLow, high: recovery?.today.hrvBaselineHigh),
            .fuel(eaten: eaten?.calories, goal: eaten?.goals?.calories.goal),
            .effort(score: effort?.strain.score, low: effort?.targetBand?.low, high: effort?.targetBand?.high),
        ]
    }

    private var caloriesLeft: Int? {
        guard case .loaded(let day) = nutrition.phase, let left = day.goals?.calories.remaining, left.isFinite else { return nil }
        return Int(left.rounded())
    }
}
