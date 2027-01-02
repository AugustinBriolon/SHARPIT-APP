import SwiftUI

/// Sport identity: a sport is told by its glyph in its own hue (`docs/adr/0043`, superseding
/// ADR-085's monochrome sports, the athlete's call 2026-11-29). Text stays ink: the hue marks a
/// glyph, a tile, a course or a wash. This is the one place feature views ask.
enum SharpitSportTone {
    /// The sport's own hue (`docs/adr/0043`): a glyph, a tile, a course, a wash — never text.
    /// Chosen apart from the pillars (sleep blue, recovery lime, nutrition orange, coach purple).
    static func hue(for type: V1ActivityType) -> Color {
        SportHue.hue(for: type)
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
