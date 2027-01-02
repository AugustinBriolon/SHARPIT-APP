import Foundation
import Observation

/// Activité → Records: the athlete's best performances, read from `/api/v1/records`.
///
/// Kept by the season, so reopening the page shows the records at once and refreshes them
/// quietly — a refresh that fails keeps what is on screen. Built, it holds the last answer kept on
/// the iPhone, so a relaunch shows the records on Activité's first frame.
@MainActor
@Observable
final class RecordsStore {
    enum Phase: Equatable {
        case loading
        case loaded(V1Records)
        case failed(String)
        case unauthorized
    }

    private(set) var phase: Phase = .loading
    private(set) var isRefreshing = false

    private let client: any RecordsServing
    private let tokenProvider: () async throws -> String

    init(client: any RecordsServing = RecordsClient(), tokenProvider: @escaping () async throws -> String) {
        self.client = client
        self.tokenProvider = tokenProvider
        if let stored = client.storedRecords() { phase = .loaded(stored) }
    }

    var records: V1Records? {
        if case .loaded(let records) = phase { return records }
        return nil
    }

    func load() async {
        guard !isRefreshing else { return }
        isRefreshing = true
        defer { isRefreshing = false }
        do {
            let token = try await tokenProvider()
            let fresh = try await client.records(token: token)
            if records != fresh { phase = .loaded(fresh) }
        } catch is CancellationError {
            return
        } catch SharpitAPIError.unauthorized {
            phase = .unauthorized
        } catch {
            // Records already shown stay; only a page with nothing yet says it failed.
            if records == nil {
                phase = .failed(SharpitErrorGuidance.message(for: error, subject: String(localized: "Le tableau des records")))
            }
        }
    }
}

/// How a record reads, in the web's words (`records-panel.tsx`).
nonisolated enum RecordsReadout {
    /// « 312 W ».
    static func watts(_ value: Double) -> String {
        "\(Int(value.rounded())) W"
    }
}
