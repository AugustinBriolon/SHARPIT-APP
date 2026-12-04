import Foundation

/// What a set was for (SHARPIT ADR-163). A warm-up counts in no volume, load or record; a set to
/// failure without an effort reads as the hardest; a drop set counts as work.
nonisolated enum StrengthSetKind: String, CaseIterable, Codable, Sendable {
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

    /// The status family the set's ring takes (the athlete's call, 2026-11-30): a warm-up amber, a
    /// set to failure red, a drop set blue — blue so the three stay apart for a colour-blind eye,
    /// amber and red coming close, which is why the letter stays. Nil keeps the ring ink. The ring
    /// and letter use the family's dark tone (≥ 5:1 on its tint, ≥ 3:1 on the card in both
    /// appearances); its `mark` failed 3:1 on white for amber.
    var status: CliniqueStatus? {
        switch self {
        case .working: nil
        case .warmup: .watch
        case .drop: .protect
        case .failure: .alert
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
