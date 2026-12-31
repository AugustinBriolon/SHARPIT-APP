import SwiftUI

/// Spacing on the Apple 4/8 pt grid, named after the web's density tiers.
///
/// `design.md` describes three densities — dense for metrics (12–16), standard for
/// panels (20–24), airy for explanations (32–48). The ladder below is those tiers
/// snapped to the grid the platform already aligns everything else to.
enum SharpitSpacing {
    /// Hairline gaps inside a control.
    static let xxs: CGFloat = 4
    /// Dense — between a figure and its label.
    static let xs: CGFloat = 8
    /// Dense — between rows of metrics.
    static let sm: CGFloat = 12
    /// Standard — panel padding, the default gap.
    static let md: CGFloat = 16
    /// Standard — between sections of a screen.
    static let lg: CGFloat = 24
    /// Airy — around an explanation, or below the last section.
    static let xl: CGFloat = 32
    /// Between the parts of a section that nothing but the gap sets apart (`docs/adr/0113`).
    static let part: CGFloat = 40
    /// Between those sections: half as much again, so that the change of subject shows without a line.
    static let chapter: CGFloat = 60

    /// System layout margin on iPhone; screen content aligns to it.
    static let pageInset: CGFloat = md
    /// Reading width on a wide screen (an iPad, the iPhone Duo open): a phone column, centred.
    static let regularColumn: CGFloat = 680
    /// Gap between the causal-column sections of a screen.
    static let section: CGFloat = lg
    /// Card padding (`--space-card`).
    static let cardPadding: CGFloat = SharpitTokens.cardPadding
    /// Grey inset group padding and the gap between its rows.
    static let insetPadding: CGFloat = SharpitTokens.insetPadding
    static let rowGap: CGFloat = SharpitTokens.rowGap
    /// Horizontal padding inside a row.
    static let rowPaddingX: CGFloat = SharpitTokens.rowPaddingX
    /// The Human Interface Guidelines' smallest tappable size, in points (`docs/adr/0008`).
    static let minimumTouchTarget: CGFloat = 44
    /// Button height (`--size-control`).
    static let controlHeight: CGFloat = SharpitTokens.controlHeight
    /// Row minimum height (`--size-row`).
    static let rowHeight: CGFloat = SharpitTokens.rowHeight

    /// Card / panel corner — matches the ink verdict continuous radius.
    static let cardRadius: CGFloat = SharpitRadius.panel
    /// Radius for neutral chips nested inside a card.
    static let chipRadius: CGFloat = SharpitTokens.radius * 0.75
}

extension View {
    /// Centers a phone-shaped page in a wide window without stretching it.
    /// Fills the available height so the canvas and chrome stay edge-to-edge vertically.
    /// shortcut: one column; a screen gets its own iPad layout when it needs the width.
    func sharpitRegularColumn() -> some View {
        modifier(SharpitRegularColumn())
    }
}

private struct SharpitRegularColumn: ViewModifier {
    // Capped by width, not size class: the iPhone Duo's open screen is wide yet compact, and a
    // phone is narrower than the cap anyway.
    func body(content: Content) -> some View {
        content
            .frame(maxWidth: SharpitSpacing.regularColumn, maxHeight: .infinity)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
