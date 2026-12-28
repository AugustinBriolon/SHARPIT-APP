import Foundation
import Observation
import SwiftData

/// The athlete's blood tests, read from `/api/v1/blood-tests`: the history, each test, each marker.
@MainActor
@Observable
final class BloodTestsStore {
    enum Phase: Equatable {
        case loading, loaded, failed(String), unauthorized
    }

    private(set) var phase: Phase = .loading
    /// Kept on every change, a deletion's included: the next launch paints them before the
    /// server answers, offline too (`docs/adr/0038`).
    private(set) var tests: [V1BloodTest] = [] {
        didSet {
            guard tests != oldValue else { return }
            ResponseCache.write(tests, key: ResponseCacheKey.bloodTests, context: modelContext)
        }
    }

    private let client: any BloodTestServing
    private let tokenProvider: () async throws -> String
    private let modelContext: ModelContext?

    init(
        client: any BloodTestServing = BloodTestClient(),
        tokenProvider: @escaping () async throws -> String,
        modelContext: ModelContext? = nil
    ) {
        self.client = client
        self.tokenProvider = tokenProvider
        self.modelContext = modelContext
        if let kept = ResponseCache.read([V1BloodTest].self, key: ResponseCacheKey.bloodTests, context: modelContext) {
            tests = kept
            phase = .loaded
        }
    }

    func load() async {
        do {
            let fresh = try await SharpitRetry.run {
                try await client.bloodTests(token: try await tokenProvider())
            }
            tests = fresh
            phase = .loaded
            // An athlete with no test yet is kept too: an empty history is an answer.
            if fresh.isEmpty { ResponseCache.write(fresh, key: ResponseCacheKey.bloodTests, context: modelContext) }
        } catch is CancellationError {
        } catch SharpitAPIError.unauthorized {
            phase = .unauthorized
        } catch {
            if phase == .loaded {
                SharpitWriteFailures.shared.reportStaleRead(String(localized: "Analyses non actualisées."))
            } else {
                phase = .failed(String(localized: "Lecture de tes analyses impossible."))
            }
        }
    }

    func test(_ id: String) -> V1BloodTest? {
        tests.first { $0.id == id }
    }

    var followedMarkers: [BloodMarkerHistory] {
        BloodMarkerHistory.followed(in: tests)
    }

    /// A test's athlete reading, under the same session.
    func makeReadingStore() -> BloodTestReadingStore {
        BloodTestReadingStore(tokenProvider: tokenProvider)
    }

    func history(of markerKey: String) -> BloodMarkerHistory {
        BloodMarkerHistory(markerKey: markerKey, tests: tests)
    }

    /// Gone on the tap; put back and said when the server refuses for good.
    func delete(_ id: String) async {
        guard let index = tests.firstIndex(where: { $0.id == id }) else { return }
        let removed = tests.remove(at: index)
        do {
            try await SharpitRetry.run {
                try await client.deleteBloodTest(id: id, token: try await tokenProvider())
            }
        } catch {
            tests.insert(removed, at: min(index, tests.count))
            SharpitWriteFailures.shared.report(String(localized: "Suppression de l'analyse impossible."))
        }
    }
}
