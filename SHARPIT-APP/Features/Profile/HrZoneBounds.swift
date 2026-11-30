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

    /// « Z1 < 114 · Z2 114–133 · Z3 133–152 · Z4 152–171 · Z5 ≥ 171 bpm », in percentages of
    /// the reference when its value is missing.
    static func line(_ method: HrZoneMethod, maxHr: Int?, lthr: Int?, restingHr: Int?) -> String {
        let bpm = bpm(method, maxHr: maxHr, lthr: lthr, restingHr: restingHr)
        let b = bpm ?? percents(method)
        let ranges = "Z1 < \(b[0]) · Z2 \(b[0])–\(b[1]) · Z3 \(b[1])–\(b[2]) · Z4 \(b[2])–\(b[3]) · Z5 ≥ \(b[3])"
        return ranges + " " + (bpm != nil ? "bpm" : unit(method))
    }

    private static func unit(_ method: HrZoneMethod) -> String {
        switch method {
        case .lthr: String(localized: "% du seuil")
        case .maxHr: String(localized: "% de la FC max")
        case .hrReserve: String(localized: "% de la réserve")
        }
    }

    /// « Depuis le 30 novembre 2026 · avant : Seuil lactique (LTHR) »; nil when the method holds
    /// for the whole history.
    static func sinceLine(since: String?, before: HrZoneMethod?) -> String? {
        guard let since,
              let day = try? Date(since, strategy: Date.ISO8601FormatStyle().year().month().day())
        else { return nil }
        var style = Date.FormatStyle.dateTime.day().month(.wide).year()
        style.timeZone = .gmt
        let date = day.sharpitFormatted(style)
        let previous = (before ?? .lthr).label
        return String(localized: "Depuis le \(date) · avant : \(previous)")
    }
}
