import SwiftUI

/// The colours of tempered steel: one tint each on light steel and on dark.
///
/// A tint names a subject — a sport, a pillar — or a lit engraving; it never judges a personal
/// value as good or bad (the athlete's call, 2026-12-23).
nonisolated enum SteelInk: CaseIterable, Sendable {
    case copper, azure, indigo, plum, gold, rose, moss

    var light: UInt32 {
        switch self {
        case .copper: 0xB4562C
        case .azure: 0x2A7DB8
        case .indigo: 0x2F46B8
        case .plum: 0x84406F
        case .gold: 0x9A6B05
        case .rose: 0xB5577A
        case .moss: 0x4F7358
        }
    }

    var dark: UInt32 {
        switch self {
        case .copper: 0xE08350
        case .azure: 0x55A9DC
        case .indigo: 0x8193F2
        case .plum: 0xC67FB0
        case .gold: 0xE6B450
        case .rose: 0xE08CA9
        case .moss: 0x8DB596
        }
    }

    var color: Color { Color(steelLight: light, dark: dark) }
}

nonisolated enum SteelColor {
    /// The one blue of every rail filled by the athlete, whatever the value.
    static let fill = Color(steel: 0x3F63B8)
    /// The needle of a rule, lifted on dark steel so it stays readable.
    static let needle = Color(steelLight: 0x3F63B8, dark: 0x86A0E4)
    /// What an empty field asks for. A plain colour: a prompt draws `.primary` as its own pale grey.
    static let prompt = Color(steelLight: 0x4B525A, dark: 0xB4BABF)
    /// What is engraved on a raised steel ball, in both appearances: the ball itself stays light.
    static let onBall = Color(steel: 0x1B1F24)
    /// A page's plain steel, under the picture and wherever the picture is not wanted.
    static let plate = Color(steelLight: 0xDCE0E4, dark: 0x1C2025)

    /// How warm an effort is, from bare steel (0.34 and under) to blue (1).
    static func heat(_ effort: Double) -> Color {
        line(effort, isDark: false)
    }

    /// The heat of a fine line, lifted on dark steel so it stays readable. Resolved once per scheme: a
    /// curve asks for hundreds of them.
    static func line(_ effort: Double, isDark: Bool) -> Color {
        let stops = isDark ? darkStops : heatStops
        guard effort > stops[0].at else { return Color(steel: stops[0].tint) }
        for (cool, warm) in zip(stops, stops.dropFirst()) where effort <= warm.at {
            return Color(steel: cool.tint).mix(with: Color(steel: warm.tint), by: (effort - cool.at) / (warm.at - cool.at))
        }
        return Color(steel: stops[stops.count - 1].tint)
    }

    /// The heat poured in a metal lane: the lane stays dark in both appearances.
    static func poured(_ effort: Double) -> Color {
        line(effort, isDark: false).mix(with: line(effort, isDark: true), by: 0.4)
    }

    private static let darkStops: [(at: Double, tint: UInt32)] = [
        (0.34, 0x7C848D), (0.46, 0xC9A358), (0.56, 0xE6B04A), (0.68, 0xE08350),
        (0.79, 0xB9698F), (0.88, 0x8193F2), (1, 0x55A9DC),
    ]

    private static let heatStops: [(at: Double, tint: UInt32)] = [
        (0.34, 0x8B939B), (0.46, 0xB28E3E), (0.56, 0xC08A1E), (0.68, 0xB4562C),
        (0.79, 0x84406F), (0.88, 0x33429E), (1, 0x2368B4),
    ]
}

nonisolated extension Color {
    init(steel hex: UInt32) {
        self.init(uiColor: UIColor(steel: hex))
    }

    init(steelLight light: UInt32, dark: UInt32) {
        self.init(uiColor: UIColor { UIColor(steel: $0.userInterfaceStyle == .dark ? dark : light) })
    }
}

nonisolated extension UIColor {
    convenience init(steel hex: UInt32) {
        self.init(
            red: CGFloat(hex >> 16 & 255) / 255,
            green: CGFloat(hex >> 8 & 255) / 255,
            blue: CGFloat(hex & 255) / 255,
            alpha: 1
        )
    }
}
