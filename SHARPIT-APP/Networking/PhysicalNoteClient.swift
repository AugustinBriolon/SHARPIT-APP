import Foundation

/// A zone to declare, in the web's `createPhysicalNoteSchema` shape.
nonisolated struct CreatePhysicalNoteInput: Codable, Equatable, Sendable {
    /// `PAIN`, `INJURY`, `MOBILITY`, `POSTURE` or `OTHER` (the web's `PhysicalCategory`).
    let category: String
    let title: String
    let bodyPart: String
    /// `LEFT`, `RIGHT`, `BILATERAL` or `NA`.
    let side: String
    /// 0…10.
    let severity: Int
    /// Injected into the coach's context, so plans work around it.
    let affectsTraining: Bool
    /// `NONE` … `STOPPED` — what the athlete can still do (SHARPIT ADR-068).
    var functionalImpact: String? = nil
    var description: String? = nil
    /// `ACTIVE` (the server's default when absent), `MONITORING` or `RESOLVED`.
    var status: String? = nil
    /// `yyyy-MM-dd`; absent means today.
    var startDate: String? = nil
}

/// What changes on a declared zone; only the fields set are sent.
nonisolated struct PhysicalNotePatch: Encodable, Equatable, Sendable {
    var category: String?
    var title: String?
    var bodyPart: String?
    var side: String?
    var severity: Int?
    var description: String?
    var affectsTraining: Bool?
    /// `ACTIVE`, `MONITORING` or `RESOLVED` — the web records the change on the zone's timeline.
    var status: String?
    var functionalImpact: String?
}

/// One follow-up on a zone: how much it hurts, and what the athlete could still do.
nonisolated struct PhysicalCheckinInput: Encodable, Equatable, Sendable {
    let severity: Int
    let functionalImpact: String?
    let comment: String?
    /// When the pain was felt (SHARPIT ADR-214); left out when the athlete did not say.
    var moment: String? = nil
    var activityId: String? = nil
    var plannedSessionId: String? = nil
}

nonisolated protocol PhysicalNoteCreating: Sendable {
    func createNote(_ input: CreatePhysicalNoteInput, token: String) async throws
    /// The same, with the id the server gave it.
    func recordNote(_ input: CreatePhysicalNoteInput, token: String) async throws -> String?
    /// Takes back a note written a moment ago.
    func withdrawNote(id: String, token: String) async throws
}

nonisolated extension PhysicalNoteCreating {
    func recordNote(_ input: CreatePhysicalNoteInput, token: String) async throws -> String? {
        try await createNote(input, token: token)
        return nil
    }

    func withdrawNote(id _: String, token _: String) async throws {}
}

/// The zones page: read them whole, change one, follow one up.
nonisolated protocol SensitiveZoneServing: PhysicalNoteCreating {
    /// `/api/v1/sensitive-zones` as sent, so the page can keep it and paint it offline.
    func sensitiveZonesData(token: String) async throws -> Data
    func updateNote(id: String, patch: PhysicalNotePatch, token: String) async throws
    func addCheckin(noteId: String, input: PhysicalCheckinInput, token: String) async throws
    /// Deletes the zone, its readings and what the plan derived from it.
    func deleteNote(id: String, token: String) async throws
    /// Starts a programme on a zone, or stops the one followed (nil).
    func followProgramme(_ programmeId: String?, noteId: String, token: String) async throws
    /// The athlete says they can do what the next phase takes.
    func confirmPhase(_ phaseKey: String, noteId: String, token: String) async throws
    /// What a pain written in the athlete's words says; nothing is kept.
    func readPain(_ text: String, token: String) async throws -> V1PainReading
}

nonisolated extension SensitiveZoneServing {
    func followProgramme(_: String?, noteId _: String, token _: String) async throws {}
    func confirmPhase(_: String, noteId _: String, token _: String) async throws {}
    func readPain(_: String, token _: String) async throws -> V1PainReading { throw SharpitAPIError.server }
}

/// A nil that is sent: it stops the programme.
private nonisolated struct ProgrammeChoice: Encodable, Sendable {
    let programmeId: String?

    private enum CodingKeys: String, CodingKey { case programmeId }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(programmeId, forKey: .programmeId)
    }
}

/// `/api/v1/physical-notes` and `/api/v1/sensitive-zones` — the athlete's declared zones, which
/// the coach reads when it plans.
actor PhysicalNoteClient: SensitiveZoneServing {
    private nonisolated struct Refusal: Decodable { let error: String }

    private let session: URLSession
    private let baseURL: URL

    init(session: URLSession = .shared, baseURL: URL = APIConfiguration.baseURL) {
        self.session = session
        self.baseURL = baseURL
    }

    func createNote(_ input: CreatePhysicalNoteInput, token: String) async throws {
        _ = try await send("/api/v1/physical-notes", method: "POST", body: input, token: token)
    }

    func recordNote(_ input: CreatePhysicalNoteInput, token: String) async throws -> String? {
        struct Written: Decodable { let id: String }
        let data = try await send("/api/v1/physical-notes", method: "POST", body: input, token: token)
        return try? JSONDecoder().decode(Written.self, from: data).id
    }

    func withdrawNote(id: String, token: String) async throws { try await deleteNote(id: id, token: token) }

    func sensitiveZonesData(token: String) async throws -> Data {
        try await send("/api/v1/sensitive-zones", method: "GET", body: nil as String?, token: token)
    }

    func updateNote(id: String, patch: PhysicalNotePatch, token: String) async throws {
        _ = try await send("/api/v1/physical-notes/\(id)", method: "PATCH", body: patch, token: token)
    }

    func addCheckin(noteId: String, input: PhysicalCheckinInput, token: String) async throws {
        _ = try await send("/api/v1/physical-notes/\(noteId)/checkins", method: "POST", body: input, token: token)
    }

    func deleteNote(id: String, token: String) async throws {
        _ = try await send("/api/v1/physical-notes/\(id)", method: "DELETE", body: nil as String?, token: token)
    }

    func followProgramme(_ programmeId: String?, noteId: String, token: String) async throws {
        _ = try await send("/api/v1/physical-notes/\(noteId)", method: "PATCH", body: ProgrammeChoice(programmeId: programmeId), token: token)
    }

    func confirmPhase(_ phaseKey: String, noteId: String, token: String) async throws {
        _ = try await send("/api/v1/physical-notes/\(noteId)", method: "PATCH", body: ["programmePhase": phaseKey], token: token)
    }

    func readPain(_ text: String, token: String) async throws -> V1PainReading {
        let data = try await send("/api/v1/sensitive-zones/reading", method: "POST", body: ["text": text], token: token)
        return try JSONDecoder().decode(V1PainReading.self, from: data)
    }

    private func send<Body: Encodable>(_ path: String, method: String, body: Body?, token: String) async throws -> Data {
        var request = URLRequest(url: baseURL.appending(path: path))
        request.httpMethod = method
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        if let body {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try JSONEncoder().encode(body)
        }

        let (data, response) = try await session.sharpitData(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        if status == 401 { throw SharpitAPIError.unauthorized }
        // What the web could not read as a real pain, in its own words (SHARPIT ADR-231).
        if status == 422, let refusal = try? JSONDecoder().decode(Refusal.self, from: data) { throw SharpitAPIError.message(refusal.error) }
        guard (200...299).contains(status) else { throw SharpitAPIError.server }
        return data
    }
}
