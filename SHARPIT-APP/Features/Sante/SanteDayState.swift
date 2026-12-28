import SwiftUI

/// Santé's « Aujourd'hui »: Energy Bank, stress and the target strain band (ADR-079), read from
/// GET /api/v1/today. Moved here from Résumé's « État du jour » strip.
struct SanteDayState: Equatable {
    struct Tile: Equatable {
        var caption: String
        var value: String
        var unit: String?
        var note: String?
        /// The ring: how full, in which pillar's hue, around which glyph.
        var fraction: Double?
        var pillar: CliniquePillar
        var symbol: String
        /// Where the athlete usually stands, 0…1: a tick on the gauge.
        var baseline: Double? = nil
        /// Read as a status rather than on a gauge — the target band, reached or not.
        var status: CliniqueStatus? = nil
    }

    var tiles: [Tile]

    init(tiles: [Tile]) { self.tiles = tiles }

    /// The section's shape while the day is read: its three lines with stand-in figures, drawn
    /// redacted — never grey blocks of guessed sizes.
    static let placeholder = SanteDayState(tiles: [
        Tile(caption: String(localized: "Énergie"), value: "00", unit: "/100", note: "D'habitude 00",
             fraction: 0, pillar: .recovery, symbol: "bolt.fill"),
        Tile(caption: String(localized: "Stress"), value: "00", unit: "/100", note: "Calme",
             fraction: 0, pillar: .sleep, symbol: "waveform.path.ecg"),
        Tile(caption: String(localized: "Effort visé"), value: "00–00", unit: nil, note: "Encore à faire",
             fraction: 0, pillar: .nutrition, symbol: "flame.fill", status: .unknown),
    ])

    /// Nil when the day carries none of the three readings.
    init?(_ response: V1TodayResponse) {
        var tiles: [Tile] = []
        if let bank = response.energyBank, let value = bank.value {
            tiles.append(Tile(
                caption: String(localized: "Énergie"),
                value: "\(Int(value.rounded()))",
                unit: "/100",
                note: bank.typicalBaseline.map { String(localized: "D'habitude \(Int($0.rounded()))") },
                fraction: value / 100, pillar: .recovery, symbol: "bolt.fill",
                baseline: bank.typicalBaseline.map { $0 / 100 }
            ))
        }
        if let stress = response.stress {
            tiles.append(Tile(
                caption: String(localized: "Stress"),
                value: "\(Int(stress.value.rounded()))",
                unit: "/100",
                note: Self.stressCaption(stress.value),
                fraction: stress.value / 100, pillar: .sleep, symbol: "waveform.path.ecg"
            ))
        }
        if let band = response.targetBand {
            tiles.append(Tile(
                caption: String(localized: "Effort visé"),
                value: String(format: "%.0f–%.0f", band.low, band.high),
                unit: nil,
                note: Self.statusLabel(band.status),
                // The day's strain is not in the payload: the ring closes once the band is reached.
                fraction: band.status == "within" || band.status == "above" ? 1 : 0,
                pillar: .nutrition, symbol: "flame.fill",
                status: Self.bandStatus(band.status)
            ))
        }
        guard !tiles.isEmpty else { return nil }
        self.tiles = tiles
    }

    static func stressCaption(_ value: Double) -> String {
        if value >= 75 { return String(localized: "Élevé") }
        if value >= 50 { return String(localized: "Modéré") }
        return String(localized: "Calme")
    }

    static func bandStatus(_ status: String?) -> CliniqueStatus {
        switch status {
        case "within": .good
        case "above": .watch
        default: .unknown
        }
    }

    static func statusLabel(_ status: String?) -> String? {
        switch status {
        case "below": String(localized: "Encore à faire")
        case "within": String(localized: "Atteint")
        case "above": String(localized: "Dépassé")
        default: nil
        }
    }
}
