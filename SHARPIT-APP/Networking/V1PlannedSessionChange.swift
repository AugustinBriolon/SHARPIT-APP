import Foundation

/// The morning recalibration that rewrote a planned session, once the athlete accepted it (SHARPIT
/// `session-change.ts`). Only its moment is read: what changed is shown before the answer, on the
/// proposal, and the session's page then shows the session as it is (`docs/adr/0074`).
nonisolated struct V1PlannedSessionChange: Decodable, Sendable, Hashable {
    /// When the athlete accepted it.
    let at: Date

    private enum CodingKeys: String, CodingKey { case at }

    init(at: Date) { self.at = at }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let stamp = try container.decode(String.self, forKey: .at)
        guard let at = Self.isoDate(stamp) else {
            throw DecodingError.dataCorruptedError(forKey: .at, in: container, debugDescription: "Not an ISO date")
        }
        self.at = at
    }

    private static func isoDate(_ text: String) -> Date? {
        (try? Date(text, strategy: .iso8601.year().month().day().time(includingFractionalSeconds: true)))
            ?? (try? Date(text, strategy: .iso8601))
    }
}
