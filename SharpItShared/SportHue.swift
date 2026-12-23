import SwiftUI

/// Each sport's own hue (`docs/adr/0043`), shared so the Live Activities draw a sport as the app does.
/// Light and dark values, darker on white so a glyph keeps its contrast.
nonisolated enum SportHue {
    /// The sport's hue; slate for a sport without one.
    static func hue(for type: V1ActivityType) -> Color {
        switch type {
        case .run: run
        case .bike: bike
        case .swim: swim
        case .strength: strength
        case .hike: hike
        case .triathlon: triathlon
        case .other: SharpitColor.slate
        }
    }

    static let run = SharpitColor.dynamic(
        light: SharpitRGBA(red: 0.906, green: 0.298, blue: 0.267, alpha: 1),
        dark: SharpitRGBA(red: 1.000, green: 0.447, blue: 0.408, alpha: 1)
    )
    static let bike = SharpitColor.dynamic(
        light: SharpitRGBA(red: 0.808, green: 0.553, blue: 0.000, alpha: 1),
        dark: SharpitRGBA(red: 0.976, green: 0.749, blue: 0.180, alpha: 1)
    )
    static let swim = SharpitColor.dynamic(
        light: SharpitRGBA(red: 0.020, green: 0.580, blue: 0.663, alpha: 1),
        dark: SharpitRGBA(red: 0.200, green: 0.788, blue: 0.851, alpha: 1)
    )
    static let strength = SharpitColor.dynamic(
        light: SharpitRGBA(red: 0.839, green: 0.231, blue: 0.494, alpha: 1),
        dark: SharpitRGBA(red: 0.965, green: 0.412, blue: 0.639, alpha: 1)
    )
    static let hike = SharpitColor.dynamic(
        light: SharpitRGBA(red: 0.208, green: 0.561, blue: 0.318, alpha: 1),
        dark: SharpitRGBA(red: 0.369, green: 0.757, blue: 0.478, alpha: 1)
    )
    static let triathlon = SharpitColor.dynamic(
        light: SharpitRGBA(red: 0.353, green: 0.396, blue: 0.890, alpha: 1),
        dark: SharpitRGBA(red: 0.545, green: 0.580, blue: 0.976, alpha: 1)
    )
}
