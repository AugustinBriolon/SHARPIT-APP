import SwiftUI

/// Turning a weigh-in into what Corps shows.
///
/// Apart from the view so the choices can be tested: which metrics a scale actually wrote,
/// which way the weight moved, and whether a move is worth naming.
nonisolated enum BodyCompositionReadout {
    struct Tile: Identifiable, Equatable {
        let caption: String
        let value: String
        let unit: String?

        var id: String { caption }
    }

    /// One tile per metric the scale wrote, in the web's words and order. A metric the scale
    /// does not measure is absent, never shown as a dash: an empty tile reads as a broken
    /// scale rather than a scale that does not weigh body fat.
    static func tiles(_ measurement: V1BodyMeasurement) -> [Tile] {
        var tiles: [Tile] = []
        if let bodyFatPct = measurement.bodyFatPct {
            tiles.append(Tile(caption: String(localized: "Masse grasse"), value: percent(bodyFatPct), unit: "%"))
        }
        if let musclePct = measurement.musclePct {
            tiles.append(Tile(caption: String(localized: "Muscle"), value: percent(musclePct), unit: "%"))
        }
        if let waterPct = measurement.waterPct {
            tiles.append(Tile(caption: String(localized: "Eau corporelle"), value: percent(waterPct), unit: "%"))
        }
        if let boneKg = measurement.boneKg {
            tiles.append(Tile(caption: String(localized: "Masse osseuse"), value: percent(boneKg), unit: "kg"))
        }
        if let bmi = measurement.bmi {
            tiles.append(Tile(caption: "IMC", value: percent(bmi), unit: nil))
        }
        return tiles
    }

    /// Which scale wrote it, in the athlete's words. Nil when the source means nothing to
    /// them — naming an unknown provider explains less than saying nothing.
    static func scaleLabel(_ source: String?) -> String? {
        switch source?.uppercased() {
        case "WITHINGS": String(localized: "Withings")
        case "RENPHO": String(localized: "Renpho")
        case "GARMIN": String(localized: "Ta balance")
        default: nil
        }
    }

    private static func percent(_ value: Double) -> String {
        ProfileFieldFormat.decimal(value)
    }
}
