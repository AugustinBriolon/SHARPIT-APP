import SwiftUI

/// A settings row's label: its glyph on a tile in the hue of what the row governs, the title, and
/// what the row holds right now at the trailing edge (`docs/adr/0049`). Inside a `NavigationLink`,
/// a `Toggle` or a `Button` of a grouped list — the list draws the chevron, the switch and the
/// hairlines (`docs/adr/0008`).
struct SharpitSettingsLabel: View {
    let title: String
    var detail: String?
    /// The page's glyph, so a row is told at a glance before its title is read.
    var symbol: String?
    var tone: SharpitSettingsTone = .neutral

    var body: some View {
        HStack(spacing: SharpitSpacing.sm) {
            if let symbol { SharpitSettingsGlyph(symbol: symbol, tone: tone) }
            Text(title)
                .font(SharpitTypography.system(size: 17, weight: .regular, relativeTo: .body))
                .foregroundStyle(SharpitColor.foreground)
                .layoutPriority(1)
            Spacer(minLength: 0)
            if let detail {
                Text(detail)
                    .font(SharpitTypography.system(size: 17, weight: .regular, relativeTo: .body, digits: true))
                    .foregroundStyle(SharpitColor.slate)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .contentTransition(.opacity)
            }
        }
        .padding(.vertical, 3)
    }
}

/// What a settings row governs, which gives its tile a hue (`docs/adr/0049`). A hue names a
/// subject, as everywhere in the app: the pillars' and the sports' own, never a decoration. The
/// title beside it stays ink.
enum SharpitSettingsTone: Equatable {
    /// The app's own chrome — language, appearance, privacy: no subject, no hue.
    case neutral
    /// Training set-up, in the hue of the sport the athlete practises first; neutral without one.
    case training(V1ActivityType?)
    case coach
    case goals
    case nutrition
    case sleep
    /// Where the data comes from and where it shows.
    case data
    /// What SharpIt sends.
    case alerts
    case risk

    /// The subject's hue, as its pillar or sport defines it.
    var hue: Color {
        switch self {
        case .neutral: SharpitColor.slate
        case .training(let sport): sport.map(SharpitSportTone.hue(for:)) ?? SharpitColor.slate
        case .coach: SharpitColor.pillarCoach
        case .goals: SharpitColor.pillarRecovery
        case .nutrition: SharpitColor.pillarNutrition
        case .sleep: SharpitColor.pillarSleep
        case .data: Self.dataHue
        case .alerts: Self.alertsHue
        case .risk: SharpitColor.signalRisk
        }
    }

    /// The glyph: the hue with a quarter of ink, since lime, orange and the bike's amber alone
    /// read under 3:1 on their own tile in light mode (2.1–2.5; 3.4 and more with the ink).
    var glyph: Color {
        switch self {
        case .neutral, .training(nil): SharpitColor.slate
        default: hue.mix(with: SharpitColor.foreground, by: 0.25)
        }
    }

    /// The tile under the glyph: the hue at the sport tiles' 14 %, or the neutral tile.
    var fill: Color {
        switch self {
        case .neutral, .training(nil): SharpitColor.tile
        default: hue.opacity(0.14)
        }
    }

    // Two subjects no pillar or sport names. Kept here, as the sports' hues are in
    // `SharpitSportTone`, until the web's tokens carry them.
    private static let dataHue = SharpitColor.dynamic(
        light: SharpitRGBA(red: 0.039, green: 0.553, blue: 0.557, alpha: 1),
        dark: SharpitRGBA(red: 0.251, green: 0.796, blue: 0.784, alpha: 1)
    )
    private static let alertsHue = SharpitColor.dynamic(
        light: SharpitRGBA(red: 0.878, green: 0.365, blue: 0.180, alpha: 1),
        dark: SharpitRGBA(red: 0.980, green: 0.537, blue: 0.369, alpha: 1)
    )
}

/// A settings row's glyph on its tile: a fixed squircle, so every title starts on the same line
/// and a wide symbol (`bicycle`) sits inside it as a narrow one does. Dropped at the accessibility
/// text sizes, as `SharpitCardHeader` drops its tile: there it doubled and broke the titles beside it.
struct SharpitSettingsGlyph: View {
    let symbol: String
    var tone: SharpitSettingsTone = .neutral

    @ScaledMetric(relativeTo: .body) private var side: CGFloat = 30
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        if !typeSize.isAccessibilitySize { tile }
    }

    private var tile: some View {
        Image(systemName: symbol)
            .font(.system(size: side * 0.5, weight: .medium))
            .foregroundStyle(tone.glyph)
            .frame(width: side, height: side)
            .background(tone.fill, in: RoundedRectangle(cornerRadius: side * 0.28, style: .continuous))
            .accessibilityHidden(true)
    }
}

/// An emoji on the settings tile, for a row whose subject already has one (a notification's own,
/// `docs/adr/0044`).
struct SharpitSettingsEmoji: View {
    let emoji: String

    @ScaledMetric(relativeTo: .body) private var side: CGFloat = 30
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        if !typeSize.isAccessibilitySize { tile }
    }

    private var tile: some View {
        Text(emoji)
            .font(.system(size: side * 0.5))
            .frame(width: side, height: side)
            .background(SharpitColor.tile, in: RoundedRectangle(cornerRadius: side * 0.28, style: .continuous))
            .accessibilityHidden(true)
    }
}

extension SharpitRowIcon {
    /// A settings sub-page's row icon: the same tile as the menu's rows.
    static func tile(_ symbol: String, tone: SharpitSettingsTone = .neutral) -> SharpitSettingsGlyph {
        SharpitSettingsGlyph(symbol: symbol, tone: tone)
    }
}
