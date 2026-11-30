import SwiftUI
import UIKit

/// The only two weights the app uses: regular for prose, semibold for everything that leads.
enum SharpitFontWeight {
    case regular
    case semibold

    var system: Font.Weight {
        switch self {
        case .regular: .regular
        case .semibold: .semibold
        }
    }

    var uiKit: UIFont.Weight {
        switch self {
        case .regular: .regular
        case .semibold: .semibold
        }
    }
}

/// The Ink & Lime type ramp (ADR-085): SF Pro throughout, heavy figures with tabular
/// digits, muted units. Every style scales with Dynamic Type through its text style.
enum SharpitTypography {
    /// `text-verdict` — the plate headline.
    static var verdict: Font { heading(size: 20, weight: .semibold, relativeTo: .title2) }
    static var verdictTracking: CGFloat { tracking(em: -0.02, size: 20) }

    // A title stands out by its size, not only its weight (the athlete's remark, 2026-11-30: section
    // titles at 18 over rows at 17 read as the same text in bold). Each step is at least 3 pt apart.

    /// `text-page-title`
    static var pageTitle: Font { heading(size: 30, weight: .semibold, relativeTo: .title) }
    static var pageTitleTracking: CGFloat { tracking(em: -0.02, size: 30) }

    /// `text-section-title`
    static var sectionTitle: Font { heading(size: 22, weight: .semibold, relativeTo: .title2) }
    static var sectionTitleTracking: CGFloat { tracking(em: -0.015, size: 22) }

    /// `text-card-title`
    static var cardTitle: Font { heading(size: 19, weight: .semibold, relativeTo: .title3) }
    static var cardTitleTracking: CGFloat { tracking(em: -0.01, size: 19) }

    /// Body prose.
    static var body: Font { prose(size: 16, weight: .regular, relativeTo: .body) }
    static var bodyEmphasis: Font { prose(size: 16, weight: .regular, relativeTo: .body) }

    /// `text-meta` — caption tier, the floor for text that is read rather than classified.
    static var meta: Font { prose(size: 12, weight: .regular, relativeTo: .caption) }

    /// `text-label` — uppercase, tracked, muted. Classification, never prose.
    static var label: Font { prose(size: 12, weight: .semibold, relativeTo: .caption2) }
    static var labelTracking: CGFloat { tracking(em: 0.06, size: 12) }

    /// Eyebrow — a label used as a section marker.
    static var eyebrow: Font { label }
    static var eyebrowTracking: CGFloat { labelTracking }

    /// `text-instrument` — a number read at body size.
    static var instrument: Font { instrument(size: 16, weight: .semibold, relativeTo: .body) }

    /// `text-data` — the score tier, the largest figures on a plate.
    static var data: Font { instrument(size: 20, weight: .semibold, relativeTo: .title3) }
    static var dataTracking: CGFloat { tracking(em: -0.02, size: 20) }

    /// The gauge readout — a dial's number is the largest figure on its card.
    static var gaugeScore: Font { instrument(size: 34, weight: .semibold, relativeTo: .title) }
    static var gaugeScoreTracking: CGFloat { tracking(em: -0.03, size: 34) }

    /// A unit beside a figure ("kg", "minutes") — muted, at roughly a third of the hero.
    static var unit: Font { prose(size: 22, weight: .regular, relativeTo: .title3) }

    /// The one number a drill-down screen is about — the night's score, the day's readiness.
    static var heroScore: Font { instrument(size: 64, weight: .semibold, relativeTo: .largeTitle) }
    static var heroScoreTracking: CGFloat { tracking(em: -0.04, size: 64) }

    /// CSS tracking is relative to the font size; SwiftUI's is absolute.
    static func tracking(em: CGFloat, size: CGFloat) -> CGFloat {
        em * size
    }

    // MARK: - Resolution

    /// SF Pro at a fixed design size, scaled with Dynamic Type through `style`.
    /// `digits` switches to tabular figures so numbers do not jitter as they change.
    static func system(
        size: CGFloat,
        weight: SharpitFontWeight,
        relativeTo style: Font.TextStyle = .body,
        digits: Bool = false
    ) -> Font {
        let base = UIFont.systemFont(ofSize: size, weight: weight.uiKit)
        let scaled = UIFontMetrics(forTextStyle: style.uiKit).scaledFont(for: base)
        let font = Font(scaled)
        return digits ? font.monospacedDigit() : font
    }

    private static func heading(
        size: CGFloat,
        weight: SharpitFontWeight,
        relativeTo style: Font.TextStyle
    ) -> Font {
        system(size: size, weight: weight, relativeTo: style)
    }

    private static func prose(
        size: CGFloat,
        weight: SharpitFontWeight,
        relativeTo style: Font.TextStyle
    ) -> Font {
        system(size: size, weight: weight, relativeTo: style)
    }

    private static func instrument(
        size: CGFloat,
        weight: SharpitFontWeight,
        relativeTo style: Font.TextStyle
    ) -> Font {
        system(size: size, weight: weight, relativeTo: style, digits: true)
    }
}

private extension Font.TextStyle {
    var uiKit: UIFont.TextStyle {
        switch self {
        case .largeTitle: .largeTitle
        case .title: .title1
        case .title2: .title2
        case .title3: .title3
        case .headline: .headline
        case .subheadline: .subheadline
        case .callout: .callout
        case .footnote: .footnote
        case .caption: .caption1
        case .caption2: .caption2
        default: .body
        }
    }
}
