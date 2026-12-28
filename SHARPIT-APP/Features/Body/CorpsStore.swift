import Foundation
import Observation

/// What Corps reads: the weigh-ins, the recovery nights, the profile's thresholds and their
/// history — four reads made together, each allowed to fail on its own.
///
/// A missing scale costs the Composition section, not the screen: only when nothing at all
/// answers is Corps a failure. The values come from the web's `/api/v1/body/overview`; the
/// resources the app already reads are fetched alongside for the tiles' small trends, and
/// stand in for the overview on a server that does not serve it yet.
@MainActor
@Observable
final class CorpsStore {
    enum Phase: Equatable {
        case loading
        case loaded
        /// Everything answered and nothing was measured yet.
        case empty
        case failed(String)
        case unauthorized
    }

    /// A year of weigh-ins: the drawer's longest range.
    static let bodyWindowDays = 365

    private(set) var phase: Phase = .loading
    private(set) var metrics: [CorpsMetric] = []
    /// The athlete's weight target, drawn on the weight's hero and chart.
    private(set) var targetWeightKg: Double?
    /// The web's training estimate from VO₂max (SHARPIT ADR-045); nil without the data it needs.
    private(set) var biologicalAge: V1BiologicalAge?
    /// True below SharpIt Pro: Corps then offers Pro where the biological age would be.
    private(set) var biologicalAgeRequiresPro = false
    /// The web's overview answered: only then does an absent biological age mean missing data.
    private(set) var hasOverview = false

    private let overviewClient: any BodyServing
    private let profileClient: any AthleteProfileServing
    private let bodyClient: any BodyCompositionServing
    private let recoveryClient: any RecoveryServing
    private let tokenProvider: () async throws -> String
    private let healthWriter: (any HealthWriting)?
    /// Last weigh-in pushed to Santé this session — skips a duplicate write on every Corps load.
    private var lastMirroredWeight: (measuredAt: Date, kg: Double)?

    init(
        overviewClient: any BodyServing = BodyClient(),
        profileClient: any AthleteProfileServing,
        bodyClient: any BodyCompositionServing,
        recoveryClient: any RecoveryServing,
        tokenProvider: @escaping () async throws -> String,
        healthWriter: (any HealthWriting)? = HealthKitWriter()
    ) {
        self.overviewClient = overviewClient
        self.profileClient = profileClient
        self.bodyClient = bodyClient
        self.recoveryClient = recoveryClient
        self.tokenProvider = tokenProvider
        self.healthWriter = healthWriter
    }

    func metrics(in section: CorpsSection) -> [CorpsMetric] {
        metrics.filter { $0.key.section == section }
    }

    func metric(_ key: CorpsMetricKey) -> CorpsMetric? {
        metrics.first { $0.key == key }
    }

    func load() async {
        let token: String
        do {
            token = try await tokenProvider()
        } catch {
            phase = .unauthorized
            return
        }

        // Captured before the concurrent reads: the clients are Sendable, the store is not
        // theirs to reach into from another executor.
        let overviewClient = overviewClient
        let profileClient = profileClient
        let bodyClient = bodyClient
        let recoveryClient = recoveryClient
        let today = TrainingDayId.today()
        let window = Self.bodyWindowDays

        async let profile = corpsAttempt { try await profileClient.athleteProfile(token: token) }
        async let measurements = corpsAttempt {
            try await bodyClient.bodyComposition(days: window, token: token)
        }
        async let recovery = corpsAttempt {
            try await recoveryClient.recovery(trainingDayId: today, token: token)
        }
        async let thresholds = corpsAttempt { try await profileClient.thresholdHistory(token: token) }
        async let overview = corpsAttempt { try await overviewClient.bodyOverview(token: token) }

        let results = await (profile, measurements, recovery, thresholds)
        let web = await overview
        let outcomes: [CorpsReadOutcome] = [
            results.0.outcome, results.1.outcome, results.2.outcome, results.3.outcome, web.outcome,
        ]

        if outcomes.contains(.unauthorized) {
            phase = .unauthorized
            return
        }
        if outcomes.allSatisfy({ $0 == .failed }) {
            if SharpitLastAnswer.isRecalling { return }
            if metrics.isEmpty { phase = .failed(String(localized: "Lecture de ton corps impossible.")) }
            return
        }

        let local = CorpsReadout.metrics(
            profile: results.0.value,
            measurements: results.1.value ?? [],
            recovery: results.2.value,
            thresholds: results.3.value ?? []
        )
        let assembled = web.value.map { CorpsReadout.merging(overview: $0, localSeries: local) } ?? local
        targetWeightKg = results.0.value?.targetWeightKg
        if let web = web.value {
            WidgetSnapshotPublisher.publish(web, targetKilograms: targetWeightKg)
            biologicalAge = web.biologicalAge
            biologicalAgeRequiresPro = web.biologicalAgeRequiresPro
            hasOverview = true
        }
        SharpitMotion.run {
            metrics = assembled
            phase = assembled.isEmpty ? .empty : .loaded
        }
        // Only what the server says now goes to Santé.
        if !SharpitLastAnswer.isRecalling { await mirrorLatestWeightToAppleHealth(results.1.value ?? []) }
    }

    /// Pushes the latest weigh-in that did not come from Apple Santé into Santé, so Withings /
    /// manual stay visible there too. Failures stay quiet. Idempotent: the same measuredAt+kg
    /// is not written again on every Corps load.
    private func mirrorLatestWeightToAppleHealth(_ measurements: [V1BodyMeasurement]) async {
        guard let healthWriter else { return }
        let fromElsewhere = measurements.filter { measurement in
            guard measurement.weightKg != nil else { return false }
            let source = (measurement.source ?? "").lowercased()
            return source != "apple-health" && source != "apple_health"
        }
        guard let latest = fromElsewhere.max(by: { $0.measuredAt < $1.measuredAt }),
              let kg = latest.weightKg
        else { return }
        if let last = lastMirroredWeight,
           BodyMassMirror.alreadyMirrored(
               kg: kg,
               at: latest.measuredAt,
               existingOwn: [(last.kg, last.measuredAt)]
           ) {
            return
        }
        do {
            try await healthWriter.saveBodyMass(kg: kg, at: latest.measuredAt)
            lastMirroredWeight = (latest.measuredAt, kg)
        } catch {
            // Santé write is best-effort; Corps still shows the web's weigh-in.
        }
    }

    /// One metric over a range, from the web; the series already on the tile when the web
    /// cannot answer, cut to the range.
    func series(for metric: CorpsMetric, range: CorpsRange) async -> [CorpsPoint] {
        let overviewClient = overviewClient
        let key = metric.key
        if let token = try? await tokenProvider(),
           let series = try? await overviewClient.bodySeries(metric: key, range: range, token: token) {
            return CorpsReadout.points(from: series)
        }
        return range.filter(metric.series)
    }
}

nonisolated enum CorpsReadOutcome: Equatable, Sendable {
    case ok
    case failed
    case unauthorized
}

nonisolated struct CorpsRead<Value: Sendable>: Sendable {
    let value: Value?
    let outcome: CorpsReadOutcome
}

/// One of Corps' reads, turned into a value or the reason there is none.
nonisolated func corpsAttempt<Value: Sendable>(
    _ work: @Sendable () async throws -> Value
) async -> CorpsRead<Value> {
    do {
        return CorpsRead(value: try await work(), outcome: .ok)
    } catch SharpitAPIError.unauthorized {
        return CorpsRead(value: nil, outcome: .unauthorized)
    } catch {
        return CorpsRead(value: nil, outcome: .failed)
    }
}
