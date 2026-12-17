import Foundation

/// What rewrote a planned session: the morning recalibration the athlete accepted, with the session
/// before and after as the proposal froze them (SHARPIT `session-change.ts`). The session itself is
/// overwritten in place, so this is the only trace of what it was.
nonisolated struct V1PlannedSessionChange: Decodable, Sendable, Hashable {
    enum Direction: String, Decodable, Sendable { case down = "DOWN", up = "UP" }

    struct Side: Decodable, Sendable, Hashable {
        var intensity: String?
        var durationMin: Double?
        var load: Double?
        var description: String?
    }

    /// When the athlete accepted it.
    let at: Date
    let direction: Direction
    /// « Endurance 45 min → Tempo 40 min », as the proposal worded it.
    let summary: String
    let why: String
    let from: Side
    let to: Side
    /// What moved, figure by figure; empty on a change accepted before the server sent them.
    let changes: [V1SessionChangeRow]
    /// What the body said that morning.
    let evidence: [V1BodySignal]
    /// Both versions as they are drawn; nil for strength and on an older change.
    let shapes: V1SessionShapes?

    private enum CodingKeys: String, CodingKey { case at, direction, summary, why, from, to, changes, evidence, shapes }

    init(
        at: Date, direction: Direction, summary: String, why: String, from: Side, to: Side,
        changes: [V1SessionChangeRow] = [], evidence: [V1BodySignal] = [],
        shapes: V1SessionShapes? = nil
    ) {
        self.at = at
        self.direction = direction
        self.summary = summary
        self.why = why
        self.from = from
        self.to = to
        self.changes = changes
        self.evidence = evidence
        self.shapes = shapes
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let stamp = try container.decode(String.self, forKey: .at)
        guard let at = Self.isoDate(stamp) else {
            throw DecodingError.dataCorruptedError(forKey: .at, in: container, debugDescription: "Not an ISO date")
        }
        self.at = at
        direction = try container.decode(Direction.self, forKey: .direction)
        summary = try container.decode(String.self, forKey: .summary)
        why = (try? container.decodeIfPresent(String.self, forKey: .why)) ?? ""
        from = (try? container.decode(Side.self, forKey: .from)) ?? Side()
        to = (try? container.decode(Side.self, forKey: .to)) ?? Side()
        changes = (try? container.decode([V1SessionChangeRow].self, forKey: .changes)) ?? []
        evidence = (try? container.decode([V1BodySignal].self, forKey: .evidence)) ?? []
        shapes = try? container.decodeIfPresent(V1SessionShapes.self, forKey: .shapes)
    }

    private static func isoDate(_ text: String) -> Date? {
        (try? Date(text, strategy: .iso8601.year().month().day().time(includingFractionalSeconds: true)))
            ?? (try? Date(text, strategy: .iso8601))
    }
}
