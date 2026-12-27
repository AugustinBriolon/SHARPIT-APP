import Foundation
import Observation
import SwiftData

/// What Santé reads: the web's check-up (`/api/v1/health/overview`), kept whole so the page
/// paints at once, even offline, and refreshes behind (`docs/adr/0038`).
@MainActor
@Observable
final class SanteStore {
    enum Phase: Equatable {
        case loading
        case loaded
        /// The web answered and nothing is measured yet.
        case empty
        case failed(String)
        case unauthorized
    }

    private(set) var phase: Phase = .loading
    private(set) var overview: V1HealthOverview?
    /// A refresh over a painted page failed; the page stays as it was.
    private(set) var refreshFailed = false
    /// « Aujourd'hui »: Energy Bank, stress, target band from the day Résumé also reads.
    private(set) var dayState: SanteDayState?
    /// The day was read, or kept from an earlier read: until then the section holds its place
    /// with its own lines drawn redacted, so nothing below it moves when it arrives.
    private(set) var dayIsKnown = false

    private let client: any HealthOverviewServing
    private let todayClient: any TodayServing
    private let tokenProvider: () async throws -> String
    private let modelContext: ModelContext?

    init(
        client: any HealthOverviewServing = BodyClient(),
        todayClient: any TodayServing = SharpitClient(),
        tokenProvider: @escaping () async throws -> String,
        modelContext: ModelContext? = nil,
        dayReads: DayReadCache = .shared
    ) {
        self.client = client
        self.todayClient = todayClient
        self.tokenProvider = tokenProvider
        self.modelContext = modelContext
        if let cached = ResponseCache.read(V1HealthOverview.self, key: ResponseCacheKey.healthOverview, context: modelContext) {
            adopt(cached)
        }
        // The day Résumé last read, kept on disk: the section paints with the page, not after it.
        if let kept = dayReads.lastKnown(V1TodayResponse.self, day: TrainingDayId.today()) {
            dayState = SanteDayState(kept)
            dayIsKnown = true
        }
    }

    /// One GET /api/v1/today; glossary plate goes to the shared snapshot, tiles stay in memory.
    func loadDay() async {
        do {
            let day = try await todayClient.today(trainingDayId: TrainingDayId.today(), token: try await tokenProvider())
            if let modelContext {
                try? TodaySnapshotRepository.save(TodayFoldMapper.map(day), context: modelContext)
            }
            // Figures change in place; only the gauges move, filling to their new reading.
            dayState = SanteDayState(day)
            dayIsKnown = true
        } catch {
            // The section is secondary to the check-up: no error state of its own. What was
            // kept stays; with nothing kept, the placeholder goes rather than wait forever.
            dayIsKnown = true
        }
    }

    func load() async {
        do {
            let data = try await SharpitRetry.run {
                try await client.healthOverviewData(token: try await tokenProvider())
            }
            let fresh = try JSONDecoder().decode(V1HealthOverview.self, from: data)
            ResponseCache.write(data: data, key: ResponseCacheKey.healthOverview, context: modelContext)
            refreshFailed = false
            SharpitMotion.run { adopt(fresh) }
        } catch is CancellationError {
        } catch SharpitAPIError.unauthorized {
            phase = .unauthorized
        } catch {
            if overview == nil {
                phase = .failed(String(localized: "Lecture de ta santé impossible."))
            } else {
                refreshFailed = true
            }
        }
    }

    private func adopt(_ next: V1HealthOverview) {
        overview = next
        phase = next.isEmpty && next.synthesis.biologicalAge == nil ? .empty : .loaded
    }
}
