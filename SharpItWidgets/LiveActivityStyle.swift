import AppIntents
import SwiftUI
import WidgetKit

/// The Live Activities' look: Clinique, as the app and the widgets (`docs/adr/0035`, 0052).
/// The lock screen is the card in the phone's own appearance — ink figures, slate words — the
/// subject's hue only on its glyph and tile (a sport's, the coach's purple), the good status
/// for what went well, ink for the controls. The Dynamic Island is always dark: the same dynamic
/// tokens resolve to their dark values there. Dimmed (Always-On), the hue and the fills step back
/// and the buttons go, since nothing is tapped on a sleeping screen.
enum LiveActivityStyle {
    static let ground = SharpitColor.card
    static let ink = SharpitColor.foreground
    static let slate = SharpitColor.slate
    static let tile = SharpitColor.tile
    static let track = SharpitColor.divider
    static let good = SharpitColor.statusGoodMark
    static let goodFill = SharpitColor.statusGood
    static let goodText = SharpitColor.statusGoodForeground
    static let caution = SharpitColor.signalCaution
    static let coach = SharpitColor.pillarCoach
    /// Apple's lock-screen margin for an activity's content: 16 at the sides, a little less above
    /// and below so a state with buttons stays inside the 160 pt the system keeps.
    static let margin: CGFloat = 16
    static let insets = EdgeInsets(top: 14, leading: margin, bottom: 14, trailing: margin)
    /// Between the blocks of an activity (header, figures, bar, buttons).
    static let blockGap: CGFloat = 8
    /// Inside a block, between a name and its figure.
    static let lineGap: CGFloat = 2
    /// What the system keeps of an activity on the lock screen; past it the content is cut.
    static let maxHeight: CGFloat = 160
}

extension View {
    /// The lock-screen card, drawn by the activity itself rather than handed to the system as
    /// `activityBackgroundTint`: the system kept the tint it resolved once while the words were
    /// resolved again on each draw, so after an appearance change the card stayed white under white
    /// words (seen on the athlete's iPhone, 2026-12-05). Drawn here, both read the same appearance.
    func liveActivityGround() -> some View {
        frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(LiveActivityStyle.ground)
            .activityBackgroundTint(.clear)
            .activitySystemActionForegroundColor(LiveActivityStyle.ink)
    }
}

/// The subject's mark: its glyph in its hue on a round tile of that hue — an outline when dimmed.
struct LiveActivityTile: View {
    let symbol: String
    let hue: Color
    var size: CGFloat = 28
    @Environment(\.isLuminanceReduced) private var dimmed

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.5, weight: .semibold))
            .foregroundStyle(dimmed ? LiveActivityStyle.slate : hue)
            .frame(width: size, height: size)
            .background {
                if dimmed {
                    Circle().strokeBorder(LiveActivityStyle.track, lineWidth: 1)
                } else {
                    Circle().fill(hue.opacity(0.14))
                }
            }
            .accessibilityHidden(true)
    }
}

/// The top line of every activity: the tile, what is happening in slate, and a trailing detail —
/// set flush right (a running timer reserves the width of its longest form and draws inside it).
struct LiveActivityHeader<Trailing: View>: View {
    let symbol: String
    let hue: Color
    let label: String
    var labelTint: Color = LiveActivityStyle.slate
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(spacing: 8) {
            LiveActivityTile(symbol: symbol, hue: hue, size: 24)
            Text(label)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(labelTint)
                .lineLimit(1)
            Spacer(minLength: 6)
            trailing
                .font(.system(size: 13, weight: .regular).monospacedDigit())
                .foregroundStyle(LiveActivityStyle.slate)
                .multilineTextAlignment(.trailing)
                .lineLimit(1)
        }
    }
}

extension LiveActivityHeader where Trailing == EmptyView {
    init(symbol: String, hue: Color, label: String, labelTint: Color = LiveActivityStyle.slate) {
        self.init(symbol: symbol, hue: hue, label: label, labelTint: labelTint) { EmptyView() }
    }
}

/// A capsule button: ink for the one action that moves on, a neutral tile for the others.
/// Dimmed, both turn to an outline in slate — kept, not removed, as Apple's Timer keeps its
/// buttons: the system holds the bright layout's height, so a removed row left a hole.
struct LiveActivityButtonStyle: ButtonStyle {
    var prominent = false

    func makeBody(configuration: Configuration) -> some View {
        LiveActivityButtonBody(configuration: configuration, prominent: prominent)
    }
}

private struct LiveActivityButtonBody: View {
    let configuration: ButtonStyleConfiguration
    let prominent: Bool
    @Environment(\.isLuminanceReduced) private var dimmed

    var body: some View {
        let filled = prominent && !dimmed
        configuration.label
            .font(.system(size: 15, weight: .semibold))
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .frame(maxWidth: .infinity, minHeight: 34)
            .padding(.horizontal, 12)
            .foregroundStyle(filled ? SharpitColor.primaryForeground : (dimmed ? LiveActivityStyle.slate : LiveActivityStyle.ink))
            .background {
                if dimmed {
                    Capsule().strokeBorder(LiveActivityStyle.track, lineWidth: 1)
                } else {
                    Capsule().fill(filled ? LiveActivityStyle.ink : LiveActivityStyle.tile)
                }
            }
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}

/// The row of buttons, equal widths, `blockGap` apart.
struct LiveActivityActions<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        HStack(spacing: LiveActivityStyle.blockGap) { content }
    }
}

/// A thin track and its ink share; slate when dimmed.
struct LiveActivityBar: View {
    let fraction: Double
    @Environment(\.isLuminanceReduced) private var dimmed

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(LiveActivityStyle.track)
                Capsule()
                    .fill(dimmed ? LiveActivityStyle.slate : LiveActivityStyle.ink)
                    .frame(width: proxy.size.width * min(max(fraction, 0), 1))
            }
        }
        .frame(height: 4)
        .accessibilityHidden(true)
    }
}

/// One pip per set of the exercise: the good status for those done, ink for the one in hand.
struct LiveActivitySetPips: View {
    let done: Int
    let count: Int
    @Environment(\.isLuminanceReduced) private var dimmed

    var body: some View {
        HStack(spacing: 3) {
            ForEach(0..<min(max(count, 0), 12), id: \.self) { index in
                Capsule()
                    .fill(color(index))
                    .frame(width: 14, height: 4)
            }
        }
        .accessibilityHidden(true)
    }

    private func color(_ index: Int) -> Color {
        if index < done { return dimmed ? LiveActivityStyle.slate : LiveActivityStyle.good }
        if index == done { return LiveActivityStyle.ink }
        return LiveActivityStyle.track
    }
}
