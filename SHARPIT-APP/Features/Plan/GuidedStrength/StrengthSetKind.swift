import Foundation

/// What a set was for (SHARPIT ADR-163). A warm-up counts in no volume, load or record; a set to
/// failure without an effort reads as the hardest; a drop set counts as work.
nonisolated enum StrengthSetKind: String, CaseIterable, Sendable {
    case working = ""
    case warmup = "WARMUP"
    case drop = "DROP"
    case failure = "FAILURE"

    /// What the server stores; nil for a working set.
    init(server: String?) {
        self = server.flatMap(Self.init(rawValue:)) ?? .working
    }

    var serverValue: String? { self == .working ? nil : rawValue }

    /// In the set's menu.
    var label: String {
        switch self {
        case .working: String(localized: "Série normale")
        case .warmup: String(localized: "Échauffement")
        case .drop: String(localized: "Série dégressive")
        case .failure: String(localized: "Jusqu’à l’échec")
        }
    }

    /// In the set's circle, in place of its number; nil keeps the number.
    var badge: String? {
        switch self {
        case .working: nil
        case .warmup: String(localized: "É", comment: "Badge of a warm-up set, one letter")
        case .drop: String(localized: "D", comment: "Badge of a drop set, one letter")
        case .failure: String(localized: "F", comment: "Badge of a set to failure, one letter")
        }
    }
}
