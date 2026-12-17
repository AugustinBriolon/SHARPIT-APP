import Foundation

/// One figure of a session before and after a morning change, worded by the server: the blocks,
/// their target, the length, the load.
nonisolated struct V1SessionChangeRow: Codable, Sendable, Hashable {
    var label: String
    var from: String
    var to: String
}

/// A figure the body gave that morning, against the athlete's own range: the proof of a change.
nonisolated struct V1BodySignal: Codable, Sendable, Hashable {
    enum Status: String, Codable, Sendable { case good = "GOOD", low = "LOW", high = "HIGH" }

    var label: String
    var value: String
    var reference: String
    var status: Status
}
