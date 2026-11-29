import SwiftUI

/// Sport identity: a sport is told by its glyph in its own hue (`docs/adr/0043`, superseding
/// ADR-085's monochrome sports, the athlete's call 2026-11-29). Text stays ink: the hue marks a
/// glyph, a tile, a course or a wash. This is the one place feature views ask.
enum SharpitSportTone {
    /// Line, stroke and glyph colour — ink on light, near-white on dark.
    static func accent(for type: V1ActivityType) -> Color {
        hue(for: type)
    }

    /// Text in the sport's slot — same as any foreground text.
    static func label(for type: V1ActivityType) -> Color {
        SharpitColor.foreground
    }

    /// Chip fill — the neutral chip.
    static func background(for type: V1ActivityType) -> Color {
        hue(for: type).opacity(0.14)
    }

    /// Chips carry no outline.
    static func border(for type: V1ActivityType) -> Color {
        .clear
    }

    /// Icon tile fill — the neutral tile.
    static func tile(for type: V1ActivityType) -> Color {
        hue(for: type).opacity(0.14)
    }

    /// Glyph on the icon tile — ink.
    static func tileGlyph(for type: V1ActivityType) -> Color {
        hue(for: type)
    }

    /// The sport's own hue (`docs/adr/0043`): a glyph, a tile, a course, a wash — never text.
    /// Chosen apart from the pillars (sleep blue, recovery lime, nutrition orange, coach purple).
    static func hue(for type: V1ActivityType) -> Color {
        switch type {
        case .run: SportHue.run
        case .bike: SportHue.bike
        case .swim: SportHue.swim
        case .strength: SportHue.strength
        case .hike: SportHue.hike
        case .triathlon: SportHue.triathlon
        case .other: SharpitColor.slate
        }
    }

    // MARK: - String-keyed entry point

    /// Some payloads carry the sport as free text (`SessionCardModel.sport`) rather than
    /// as a typed enum, so the label is matched before falling back to `.other`.
    static func accent(for sport: String) -> Color {
        accent(for: type(forLabel: sport))
    }

    static func label(for sport: String) -> Color {
        label(for: type(forLabel: sport))
    }

    static func background(for sport: String) -> Color {
        background(for: type(forLabel: sport))
    }

    static func border(for sport: String) -> Color {
        border(for: type(forLabel: sport))
    }

    /// The glyph for a sport named in prose, resolved through the same mapping as its
    /// colour so a card cannot show one sport's icon in another's hue.
    static func symbolName(for sport: String) -> String {
        type(forLabel: sport).symbolName
    }

    // MARK: - Mapping

    private static func type(forLabel sport: String) -> V1ActivityType {
        V1ActivityType(sportLabel: sport)
    }
}

/// Light and dark values of each sport's hue, darker on white so a glyph keeps its contrast.
private enum SportHue {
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
