import Foundation

/// The five heart-rate zones a method draws, as the server bounds them (SHARPIT ADR-165): four
/// bounds, Z1 below the first, Z5 from the last. Shown under the method in Seuils et repères;
/// the server alone computes the zones of a session.
enum HrZoneBounds {
    /// The bounds as percentages of the method's reference: LTHR, max HR, or the reserve.
    static func percents(_ method: HrZoneMethod) -> [Int] {
        method == .lthr ? [81, 89, 93, 100] : [60, 70, 80, 90]
    }

    /// The bounds in bpm, or nil when the method's reference is missing.
    static func bpm(_ method: HrZoneMethod, maxHr: Int?, lthr: Int?, restingHr: Int?) -> [Int]? {
        let pcts = percents(method).map { Double($0) / 100 }
        switch method {
        case .lthr:
            guard let lthr else { return nil }
            return pcts.map { Int((Double(lthr) * $0).rounded()) }
        case .maxHr:
            guard let maxHr else { return nil }
            return pcts.map { Int((Double(maxHr) * $0).rounded()) }
        case .hrReserve:
            guard let maxHr, let restingHr, restingHr < maxHr else { return nil }
            return pcts.map { Int((Double(restingHr) + $0 * Double(maxHr - restingHr)).rounded()) }
        }
    }
}
