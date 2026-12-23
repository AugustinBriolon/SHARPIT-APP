import Foundation
import Observation
import SwiftData

/// What the body is read from, over the clients the shipped pages use.
struct SteelBodyServices {
    var health: any BodyServing & HealthOverviewServing = BodyClient()
    var profile: any AthleteProfileServing & BodyCompositionServing = AthleteProfileClient()
    var recovery: any RecoveryServing
    var today: any TodayServing
    /// Nil where the server's client does not read it.
    var adaptation: (any AdaptationServing)?
    var muscles: any MuscleFreshnessServing = MuscleFreshnessClient()
    var zones: any SensitiveZoneServing = PhysicalNoteClient()
    var blood: any BloodTestServing & BloodTestWriting & BloodTestReading = BloodTestClient()
    var weight: any BodyWeightWriting = BodyWeightClient()
    var healthWriter: (any HealthWriting)? = HealthKitWriter()
}

/// The page open over the body.
enum SteelBodyLeaf: Hashable, Identifiable {
    case sleep, recovery, effort, muscles, zones, hurt, age, blood, bloodImport, share
    case zone(String)
    case marker(V1HealthMarker.Key)

    var id: Self { self }
}

@Observable
final class SteelBodyStore {
    let day: SteelDayStore
    let health: SanteStore
    let corps: CorpsStore
    let muscles: MuscleFreshnessStore
    let zones: SensitiveZonesStore
    let blood: BloodTestsStore
    private(set) var adaptation: V1AdaptationResponse?
    private(set) var profile: V1AthleteProfile?
    /// A year of nights: the six months and the six weeks are cut in it.
    private(set) var heart: [CorpsPoint] = []
    private(set) var course: SteelNightCourse?
    var leaf: SteelBodyLeaf?

    private let services: SteelBodyServices
    let tokenProvider: () async throws -> String

    init(day: SteelDayStore, services: SteelBodyServices, tokenProvider: @escaping () async throws -> String, modelContext: ModelContext?) {
        self.day = day
        self.services = services
        self.tokenProvider = tokenProvider
        health = SanteStore(client: services.health, todayClient: services.today, tokenProvider: tokenProvider, modelContext: modelContext)
        corps = CorpsStore(
            overviewClient: services.health, profileClient: services.profile, bodyClient: services.profile, recoveryClient: services.recovery,
            tokenProvider: tokenProvider, healthWriter: services.healthWriter
        )
        muscles = MuscleFreshnessStore(client: services.muscles, tokenProvider: tokenProvider, modelContext: modelContext)
        zones = SensitiveZonesStore(client: services.zones, profileClient: services.profile, tokenProvider: tokenProvider, modelContext: modelContext)
        blood = BloodTestsStore(client: services.blood, tokenProvider: tokenProvider, modelContext: modelContext)
    }

    func load() async {
        async let overview: Void = health.load()
        async let metrics: Void = corps.load()
        async let fresh: Void = muscles.load()
        async let sore: Void = zones.load()
        async let tests: Void = blood.load()
        async let nights: Void = readHeart()
        async let who: Void = readProfile()
        async let answer: Void = readAdaptation()
        _ = await (overview, metrics, fresh, sore, tests, nights, who, answer)
    }

    private func readHeart() async {
        guard let token = try? await tokenProvider(), let read = try? await services.health.bodySeries(metric: .hrv, range: .year, token: token) else { return }
        heart = CorpsReadout.points(from: read)
    }

    private func readProfile() async {
        guard let token = try? await tokenProvider(), let read = try? await services.profile.athleteProfile(token: token) else { return }
        profile = read
    }

    private func readAdaptation() async {
        guard let client = services.adaptation, let token = try? await tokenProvider() else { return }
        adaptation = try? await client.adaptation(trainingDayId: day.today.dayId, token: token)
    }

    /// The watch's own course when Apple Health has it, else one drawn from the night's totals, and said so.
    func readNight() async {
        guard let sleep = day.sleep, let morning = TrainingDayId.date(sleep.trainingDayId) else { return }
        let reader = HealthKitReader()
        let recorded = reader.isAvailable ? await reader.sleepSegments(nightEndingOn: morning) : []
        course = SteelNightCourse(recorded, isEstimate: false) ?? SleepCourseEstimate.segments(sleep).flatMap { SteelNightCourse($0, isEstimate: true) }
    }

    // MARK: - Read

    var overview: V1HealthOverview? { health.overview }

    func marker(_ key: V1HealthMarker.Key) -> V1HealthMarker? { overview?.marker(key) }

    /// Only what the server keeps: a year of heart, a month of nights, eight weeks of load, nothing of meals.
    func factor(_ kind: SteelGauge.Kind, isLong: Bool) -> SteelFactor? {
        switch kind {
        case .sleep:
            let nights = day.sleep?.history.compactMap { night in
                night.minutes.flatMap { minutes in TrainingDayId.date(night.date).map { CorpsPoint(date: $0, value: minutes) } }
            } ?? []
            return SteelFactor(days: (marker(.sleep)?.series ?? []) + nights, last: 30, floor: 25)
        case .recovery:
            return isLong ? SteelFactor(weeks: heart, last: 26, floor: 3.5) : SteelFactor(days: heart, last: 42, floor: 3.5)
        case .effort: return SteelFactor(named: day.effort?.weeklyTss.map { ($0.label, $0.tss) } ?? [], floor: 40)
        case .fuel: return nil
        }
    }

    /// A marker's whole history the server keeps, else its month.
    func series(of key: V1HealthMarker.Key, range: CorpsRange) async -> [CorpsPoint] {
        guard let metric = SanteReadout.corpsKey(key) else { return marker(key)?.series ?? [] }
        if let token = try? await tokenProvider(), let read = try? await services.health.bodySeries(metric: metric, range: range, token: token) {
            return CorpsReadout.points(from: read)
        }
        return range.filter(marker(key)?.series ?? [])
    }

    /// The muscles that carry a reading, most tired first.
    var tired: [V1MuscleFreshnessEntry] { MuscleFreshnessReadout.ranked(muscles.reading?.muscles ?? []).filter { $0.state == .fatigued || $0.state == .exhausted } }
    var hasMuscles: Bool { muscles.reading?.muscles.contains { $0.state != .calibrating } == true }

    /// The open zones, the sorest first.
    var sore: [V1SensitiveZone] { (zones.zones?.open ?? []).sorted { ($0.severity ?? -1) > ($1.severity ?? -1) } }

    // MARK: - Write

    /// Shown at once and sent behind; put back when the server refuses for good.
    private func patch(_ patch: AthleteProfilePatch) {
        guard let before = profile, !patch.isEmpty else { return }
        profile = before.applying(patch)
        Task {
            do {
                profile = try await SharpitRetry.run { try await self.services.profile.patchAthleteProfile(patch, token: try await self.tokenProvider()) }
                await corps.load()
                await health.load()
            } catch {
                profile = before
                SharpitWriteFailures.shared.report(String(localized: "Ton objectif n’a pas pu être gardé."))
            }
        }
    }

    func aim(sleepMinutes: Int) {
        var change = AthleteProfilePatch()
        change.setIfChanged(.sleepTargetMinutes, int: sleepMinutes, was: profile?.sleepTargetMinutes)
        patch(change)
    }

    func aim(kilograms: Double) {
        var change = AthleteProfilePatch()
        change.setIfChanged(.targetWeightKg, double: kilograms, was: profile?.targetWeightKg)
        patch(change)
    }

    func weighed(_ kilograms: Double) async -> Bool {
        do {
            try await SharpitRetry.run { try await self.services.weight.saveWeight(kilograms: kilograms, on: .now, token: try await self.tokenProvider()) }
            await health.load()
            await corps.load()
            return true
        } catch {
            SharpitWriteFailures.shared.report(String(localized: "Ta pesée n’a pas pu être gardée."))
            return false
        }
    }

    func importStore() -> BloodTestImportStore { BloodTestImportStore(client: services.blood, tokenProvider: tokenProvider) }
    func readingStore() -> BloodTestReadingStore { BloodTestReadingStore(client: services.blood, tokenProvider: tokenProvider) }
}
