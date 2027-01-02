import simd
import SwiftUI

/// The hues of the app's own design tokens, by subject: a sport, a pillar, a lit glyph. A hue never
/// judges a personal value as good or bad (the athlete's call, 2026-12-23).
nonisolated enum SteelInk: CaseIterable, Sendable {
    /// Running and what strains.
    case copper
    /// Swimming.
    case azure
    /// The coach, a race, a paper to read.
    case indigo
    /// Strength.
    case plum
    /// Riding.
    case gold
    /// The heart and what hurts.
    case rose
    /// Recovery, and what is done.
    case moss
    /// Sleep.
    case sky
    /// Food.
    case flame
    /// A posture: the blue of sleep without its night, whose stars are its own.
    case posture
    case hike, slate

    var color: Color {
        switch self {
        case .copper: SportHue.run
        case .azure: SportHue.swim
        case .indigo: SharpitColor.pillarCoach
        case .plum: SportHue.strength
        case .gold: SportHue.bike
        case .rose: SharpitColor.zone5
        case .moss: SharpitColor.pillarRecovery
        case .sky, .posture: SharpitColor.pillarSleep
        case .flame: SharpitColor.pillarNutrition
        case .hike: SportHue.hike
        case .slate: SharpitColor.slate
        }
    }
}

nonisolated enum SteelColor {
    /// The one colour of every rail filled by the athlete, whatever the value.
    static let fill = SharpitColor.pillarRecovery
    /// What an empty field asks for. A plain colour: a prompt draws `.primary` as its own pale grey.
    static let prompt = SharpitColor.slate
    static let plate = SharpitColor.card

    /// The colour of an effort, through the five training zones: blue at rest (0.34 and under), red at 1.
    static func heat(_ effort: Double) -> Color {
        line(effort, isDark: false)
    }

    /// Resolved once per scheme: a curve asks for hundreds of them.
    static func line(_ effort: Double, isDark: Bool) -> Color {
        let stops = isDark ? darkStops : heatStops
        guard effort > stops[0].at else { return Color(steel: stops[0].tint) }
        for (cool, warm) in zip(stops, stops.dropFirst()) where effort <= warm.at {
            return Color(steel: cool.tint).mix(with: Color(steel: warm.tint), by: (effort - cool.at) / (warm.at - cool.at))
        }
        return Color(steel: stops[stops.count - 1].tint)
    }

    /// The same, for the GPU.
    static func rgb(_ effort: Double, isDark: Bool) -> SIMD4<Float> {
        func parts(_ hex: UInt32) -> SIMD4<Float> { [Float(hex >> 16 & 255) / 255, Float(hex >> 8 & 255) / 255, Float(hex & 255) / 255, 1] }
        let stops = isDark ? darkStops : heatStops
        guard effort > stops[0].at else { return parts(stops[0].tint) }
        for (cool, warm) in zip(stops, stops.dropFirst()) where effort <= warm.at {
            return simd_mix(parts(cool.tint), parts(warm.tint), SIMD4(repeating: Float((effort - cool.at) / (warm.at - cool.at))))
        }
        return parts(stops[stops.count - 1].tint)
    }

    // `SharpitColor.zone1` … `zone5`.
    private static let darkStops: [(at: Double, tint: UInt32)] = [(0.36, 0x4DB2F5), (0.52, 0xB4DB2A), (0.68, 0xF5C24A), (0.8, 0xF59B3D), (0.94, 0xF2686C)]
    private static let heatStops: [(at: Double, tint: UInt32)] = [(0.36, 0x2E9BE6), (0.52, 0x8DB600), (0.68, 0xF0B429), (0.8, 0xF08A24), (0.94, 0xE5484D)]
}

nonisolated extension Color {
    init(steel hex: UInt32) {
        self.init(uiColor: UIColor(steel: hex))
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
