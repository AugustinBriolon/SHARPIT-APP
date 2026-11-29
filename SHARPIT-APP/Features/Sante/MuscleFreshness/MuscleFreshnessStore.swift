import Foundation
import Observation
import SwiftData

/// How recovered each muscle is (`/api/v1/muscle-freshness`, SHARPIT ADR-151), on today or a day
/// the athlete turns to. Today's answer is kept so Santé paints it offline.
@MainActor
@Observable
final class MuscleFreshnessStore {
    enum Phase: Equatable {
        case loading
        case loaded
        case failed(String)
        case unauthorized
    }

    private(set) var phase: Phase = .loading
    private(set) var reading: V1MuscleFreshness?
    private(set) var trainingDayId: String

    private let client: any MuscleFreshnessServing
    private let tokenProvider: () async throws -> String
    private let modelContext: ModelContext?

    init(
        client: any MuscleFreshnessServing = MuscleFreshnessClient(),
        tokenProvider: @escaping () async throws -> String,
        modelContext: ModelContext? = nil,
        today: String = TrainingDayId.today()
    ) {
        self.client = client
        self.tokenProvider = tokenProvider
        self.modelContext = modelContext
        trainingDayId = today
        if let cached = ResponseCache.read(V1MuscleFreshness.self, key: ResponseCacheKey.muscleFreshness, context: modelContext),
           cached.trainingDayId == today {
            reading = cached
            phase = .loaded
        }
    }

    var isToday: Bool { trainingDayId == TrainingDayId.today() }

    func show(day: String) async {
        guard day != trainingDayId else { return }
        trainingDayId = day
        await load()
    }

    func load() async {
        let day = trainingDayId
        do {
            let data = try await SharpitRetry.run {
                try await client.muscleFreshnessData(trainingDayId: day, token: try await tokenProvider())
            }
            let fresh = try JSONDecoder().decode(V1MuscleFreshness.self, from: data)
            // A day turned to while this one was read wins.
            guard day == trainingDayId else { return }
            if isToday {
                ResponseCache.write(data: data, key: ResponseCacheKey.muscleFreshness, context: modelContext)
            }
            reading = fresh
            phase = .loaded
        } catch SharpitAPIError.unauthorized {
            phase = .unauthorized
        } catch is CancellationError {
            return
        } catch {
            if reading?.trainingDayId != day {
                phase = .failed(String(localized: "Lecture de ta fraîcheur musculaire impossible."))
            }
        }
    }
}
