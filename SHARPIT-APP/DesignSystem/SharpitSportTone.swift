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
        SportHue.hue(for: type)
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
