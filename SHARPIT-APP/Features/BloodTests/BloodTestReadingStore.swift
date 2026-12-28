import SwiftUI

/// One test's athlete reading, fetched when its detail opens (SHARPIT ADR-129).
@MainActor
@Observable
final class BloodTestReadingStore {
    enum Phase: Equatable {
        case loading
        case loaded(V1BloodTestReading)
        case proRequired
        case failed
    }

    private(set) var phase: Phase = .loading
    private let client: any BloodTestReading
    private let tokenProvider: () async throws -> String

    init(client: any BloodTestReading = BloodTestClient(), tokenProvider: @escaping () async throws -> String) {
        self.client = client
        self.tokenProvider = tokenProvider
    }

    func load(testId: String) async {
        do {
            let reading = try await SharpitRetry.run {
                try await client.reading(testId: testId, token: try await tokenProvider())
            }
            phase = .loaded(reading)
        } catch SharpitAPIError.proRequired {
            phase = .proRequired
        } catch {
            phase = .failed
        }
    }
}
