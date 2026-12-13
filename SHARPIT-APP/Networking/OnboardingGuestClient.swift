import Foundation

/// What the server answered to a sign-up taking its guest athlete's profile.
nonisolated enum GuestClaim: Equatable, Sendable {
    /// The account is the guest's profile now, with everything the first run wrote on it.
    case claimed
    /// The identity already had a profile, or the guest is gone: the answers go to the account
    /// the earlier way, replayed from the draft.
    case refused
}

/// The first run before sign-up (`docs/adr/0061`, SHARPIT-WEBAPP ADR-190): a guest athlete the
/// answers are written to, so the coach can write the week before any account is asked.
nonisolated protocol OnboardingGuestServing: Sendable {
    /// Opens a guest athlete and returns its token — the only copy; the server keeps a hash.
    func openGuest() async throws -> String
    func claim(guestToken: String, token: String) async throws -> GuestClaim
}

/// `/api/v1/onboarding/guest` (no Bearer, limited by address) and `/api/v1/onboarding/claim`.
actor OnboardingGuestClient: OnboardingGuestServing {
    private let session: URLSession
    private let baseURL: URL

    init(session: URLSession = .shared, baseURL: URL = APIConfiguration.baseURL) {
        self.session = session
        self.baseURL = baseURL
    }

    private nonisolated struct Opened: Decodable { let guestToken: String }

    func openGuest() async throws -> String {
        var request = URLRequest(url: baseURL.appending(path: "/api/v1/onboarding/guest"))
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let (data, response) = try await session.sharpitData(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else {
            // 429: this address opened its guests for the day — the account comes first instead.
            throw status == 429 ? SharpitAPIError.rateLimited : SharpitAPIError.server
        }
        return try JSONDecoder().decode(Opened.self, from: data).guestToken
    }

    func claim(guestToken: String, token: String) async throws -> GuestClaim {
        var request = URLRequest(url: baseURL.appending(path: "/api/v1/onboarding/claim"))
        request.httpMethod = "POST"
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.httpBody = try JSONEncoder().encode(["guestToken": guestToken])
        let (_, response) = try await session.sharpitData(for: request)
        switch (response as? HTTPURLResponse)?.statusCode ?? 0 {
        case 200..<300: return .claimed
        case 401: throw SharpitAPIError.unauthorized
        case 400, 404, 409: return .refused
        default: throw SharpitAPIError.server
        }
    }
}
