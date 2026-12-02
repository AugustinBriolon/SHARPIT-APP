import Foundation

/// An AI assistant reading the athlete's data through the read-only MCP connector (SHARPIT
/// ADR-167, amendment « connected assistants and revocation »): recorded on its first tool call.
nonisolated struct V1ConnectedAssistant: Decodable, Equatable, Sendable, Identifiable {
    let id: String
    let name: String
    let clientHost: String?
    let firstUsedAt: Date
    let lastUsedAt: Date
}

/// Why a revocation did not go through.
nonisolated enum ConnectedAssistantRevokeError: Error, Equatable {
    /// `404`: the row is not (or no longer) the athlete's.
    case notFound
    /// `502 { error: 'revoke_failed' }`: Clerk refused, nothing changed — the assistant still reads.
    case revokeFailed
}

nonisolated protocol ConnectedAssistantServing: Sendable {
    func assistants(token: String) async throws -> [V1ConnectedAssistant]
    func revoke(id: String, token: String) async throws
}

/// `GET /api/v1/connected-assistants`, `DELETE /api/v1/connected-assistants/{id}`.
actor ConnectedAssistantClient: ConnectedAssistantServing {
    private let session: URLSession
    private let baseURL: URL

    init(session: URLSession = .shared, baseURL: URL = APIConfiguration.baseURL) {
        self.session = session
        self.baseURL = baseURL
    }

    private struct ListResponse: Decodable { let assistants: [V1ConnectedAssistant] }

    nonisolated static func decode(_ data: Data) throws -> [V1ConnectedAssistant] {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let text = try decoder.singleValueContainer().decode(String.self)
            guard let date = APIDate.instant(text) else {
                throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "Not an ISO 8601 instant: \(text)"))
            }
            return date
        }
        return try decoder.decode(ListResponse.self, from: data).assistants
    }

    func assistants(token: String) async throws -> [V1ConnectedAssistant] {
        let (data, status) = try await send(path: "/api/v1/connected-assistants", method: "GET", token: token)
        try Self.check(status)
        return try Self.decode(data)
    }

    func revoke(id: String, token: String) async throws {
        let (data, status) = try await send(path: "/api/v1/connected-assistants/\(id)", method: "DELETE", token: token)
        try Self.checkRevoke(status, data)
    }

    /// 204 revoked; 404 not the athlete's; 502 `revoke_failed` when Clerk refused.
    nonisolated static func checkRevoke(_ status: Int, _ data: Data) throws {
        if status == 404 { throw ConnectedAssistantRevokeError.notFound }
        // `isProRequired` only compares the body's `error` code.
        if status == 502, SharpitAPIError.isProRequired(data, code: "revoke_failed") {
            throw ConnectedAssistantRevokeError.revokeFailed
        }
        try check(status)
    }

    private func send(path: String, method: String, token: String) async throws -> (Data, Int) {
        var request = URLRequest(url: baseURL.appending(path: path))
        request.httpMethod = method
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let (data, response) = try await session.sharpitData(for: request)
        return (data, (response as? HTTPURLResponse)?.statusCode ?? 0)
    }

    private nonisolated static func check(_ status: Int) throws {
        switch status {
        case 200...299: return
        case 401, 403: throw SharpitAPIError.unauthorized
        case 429: throw SharpitAPIError.rateLimited
        case 400...499: throw SharpitAPIError.badRequest
        default: throw SharpitAPIError.server
        }
    }
}
