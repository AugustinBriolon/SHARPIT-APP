import ActivityKit
import SwiftUI
import WidgetKit

/// « Séance du jour »: the session an hour ahead — its sport's hue on the glyph and the profile,
/// when it starts, what it is, and the way to it (`docs/adr/0052`). Started by the server.
struct SessionDayLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: SessionDayAttributes.self) { context in
            SessionDayFace(attributes: context.attributes, state: context.state)
                .activityBackgroundTint(LiveActivityStyle.ground)
                .activitySystemActionForegroundColor(LiveActivityStyle.ink)
                .widgetURL(SessionDayLink.url(context.attributes))
        } dynamicIsland: { context in
            let attributes = context.attributes
            let hue = SportHue.hue(for: attributes.activityType)
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    LiveActivityTile(symbol: attributes.activityType.symbolName, hue: hue, size: 36)
                        .padding(.leading, 4)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    SessionDayCountdown(start: attributes.startDate)
                        .font(.system(size: 22, weight: .bold).monospacedDigit())
                        .foregroundStyle(LiveActivityStyle.ink)
                        .multilineTextAlignment(.trailing)
                        .frame(maxWidth: 90, alignment: .trailing)
                        .padding(.trailing, 4)
                }
                DynamicIslandExpandedRegion(.center) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(SessionDayCopy.label(attributes))
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(LiveActivityStyle.slate)
                        Text(attributes.title)
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(LiveActivityStyle.ink)
                    }
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(alignment: .leading, spacing: LiveActivityStyle.blockGap) {
                        Text(attributes.detail)
                            .font(.system(size: 14).monospacedDigit())
                            .foregroundStyle(LiveActivityStyle.slate)
                            .lineLimit(1)
                        SessionDayProfile(blocks: attributes.blocks, hue: hue)
                    }
                    .padding(.horizontal, 4)
                }
            } compactLeading: {
                Image(systemName: attributes.activityType.symbolName)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(hue)
            } compactTrailing: {
                SessionDayCountdown(start: attributes.startDate)
                    .font(.system(size: 14, weight: .semibold).monospacedDigit())
                    .foregroundStyle(LiveActivityStyle.ink)
                    .multilineTextAlignment(.trailing)
                    .frame(width: 48, alignment: .trailing)
            } minimal: {
                Image(systemName: attributes.activityType.symbolName)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(hue)
            }
            .keylineTint(hue)
            .widgetURL(SessionDayLink.url(attributes))
        }
        .supplementalActivityFamilies([.small])
    }
}

private enum SessionDayLink {
    static func url(_ attributes: SessionDayAttributes) -> URL {
        WidgetSnapshot.link("/plan/session/\(attributes.sessionId)")
    }
}

private enum SessionDayCopy {
    /// « Séance à 18:30 », « Séance clé à 18:30 »
    static func label(_ attributes: SessionDayAttributes) -> String {
        let time = attributes.startDate.formatted(date: .omitted, time: .shortened)
        return attributes.isKey
            ? String(localized: "Séance clé à \(time)")
            : String(localized: "Séance à \(time)")
    }
}

/// Time left before the start, counting down; « C'est l'heure » once there.
private struct SessionDayCountdown: View {
    let start: Date

    var body: some View {
        if start > .now {
            SharpitLiveTimerText(interval: Date.now..<start, countsDown: true)
        } else {
            Text("C'est l'heure").lineLimit(1).minimumScaleFactor(0.6)
        }
    }
}

private struct SessionDayFace: View {
    let attributes: SessionDayAttributes
    let state: SessionDayAttributes.ContentState
    @Environment(\.activityFamily) private var family

    var body: some View {
        let hue = SportHue.hue(for: attributes.activityType)
        if family == .small {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    LiveActivityTile(symbol: attributes.activityType.symbolName, hue: hue, size: 20)
                    SessionDayCountdown(start: attributes.startDate)
                        .font(.system(size: 13, weight: .semibold).monospacedDigit())
                        .foregroundStyle(LiveActivityStyle.slate)
                }
                Text(attributes.title)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(LiveActivityStyle.ink)
                    .lineLimit(2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(10)
        } else {
            VStack(alignment: .leading, spacing: LiveActivityStyle.blockGap) {
                LiveActivityHeader(symbol: attributes.activityType.symbolName, hue: hue, label: SessionDayCopy.label(attributes)) {
                    SessionDayCountdown(start: attributes.startDate)
                        .frame(maxWidth: 70, alignment: .trailing)
                }
                VStack(alignment: .leading, spacing: LiveActivityStyle.lineGap) {
                    Text(attributes.title)
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(LiveActivityStyle.ink)
                    Text(state.note ?? attributes.detail)
                        .font(.system(size: 14).monospacedDigit())
                        .foregroundStyle(LiveActivityStyle.slate)
                }
                .lineLimit(1)
                // No « Voir la séance » button: the whole card opens the session already.
                SessionDayProfile(blocks: attributes.blocks, hue: hue)
            }
            .padding(LiveActivityStyle.insets)
            .frame(maxHeight: LiveActivityStyle.maxHeight)
        }
    }
}

/// The session's shape: work steps tall in the sport's hue, the easy ones low and neutral.
private struct SessionDayProfile: View {
    let blocks: [SessionDayAttributes.Block]
    let hue: Color
    @Environment(\.isLuminanceReduced) private var dimmed

    var body: some View {
        let shares = PlanDayLiveCopy.shares(blocks)
        if !shares.isEmpty {
            GeometryReader { proxy in
                let gap: CGFloat = 2
                let width = proxy.size.width - gap * CGFloat(max(shares.count - 1, 0))
                HStack(alignment: .bottom, spacing: gap) {
                    ForEach(Array(zip(blocks, shares).enumerated()), id: \.offset) { _, pair in
                        RoundedRectangle(cornerRadius: 2, style: .continuous)
                            .fill(pair.0.work ? (dimmed ? LiveActivityStyle.slate : hue) : LiveActivityStyle.track)
                            .frame(width: max(width * pair.1, 2), height: pair.0.work ? 18 : 8)
                    }
                }
                .frame(maxHeight: .infinity, alignment: .bottom)
            }
            .frame(height: 18)
            .accessibilityHidden(true)
        }
    }
}

/// « Jour de course »: the race, each leg's projected time beside its sport's dot, the finish.
struct RaceDayLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: RaceDayAttributes.self) { context in
            RaceDayFace(attributes: context.attributes, state: context.state)
                .activityBackgroundTint(LiveActivityStyle.ground)
                .activitySystemActionForegroundColor(LiveActivityStyle.ink)
                .widgetURL(WidgetSnapshot.link("/goals"))
        } dynamicIsland: { context in
            let attributes = context.attributes
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    LiveActivityTile(symbol: "flag.checkered", hue: LiveActivityStyle.ink, size: 36)
                        .padding(.leading, 4)
                }
                DynamicIslandExpandedRegion(.center) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Jour de course")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(LiveActivityStyle.slate)
                        Text(attributes.title)
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(LiveActivityStyle.ink)
                    }
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    if let finish = attributes.finishSec {
                        Text(PlanDayLiveCopy.raceClock(finish))
                            .font(.system(size: 22, weight: .bold).monospacedDigit())
                            .foregroundStyle(LiveActivityStyle.ink)
                            .padding(.trailing, 4)
                    }
                }
                DynamicIslandExpandedRegion(.bottom) {
                    RaceDayLegs(legs: attributes.legs)
                        .padding(.horizontal, 4)
                }
            } compactLeading: {
                Image(systemName: "flag.checkered")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(LiveActivityStyle.ink)
            } compactTrailing: {
                if let finish = attributes.finishSec {
                    Text(PlanDayLiveCopy.raceClock(finish))
                        .font(.system(size: 14, weight: .semibold).monospacedDigit())
                        .foregroundStyle(LiveActivityStyle.ink)
                }
            } minimal: {
                Image(systemName: "flag.checkered")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(LiveActivityStyle.ink)
            }
            .widgetURL(WidgetSnapshot.link("/goals"))
        }
        .supplementalActivityFamilies([.small])
    }
}

private struct RaceDayFace: View {
    let attributes: RaceDayAttributes
    let state: RaceDayAttributes.ContentState
    @Environment(\.activityFamily) private var family

    var body: some View {
        if family == .small {
            VStack(alignment: .leading, spacing: 4) {
                LiveActivityTile(symbol: "flag.checkered", hue: LiveActivityStyle.ink, size: 20)
                Text(attributes.title)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(LiveActivityStyle.ink)
                    .lineLimit(1)
                if let finish = attributes.finishSec {
                    Text(PlanDayLiveCopy.raceClock(finish))
                        .font(.system(size: 24, weight: .bold).monospacedDigit())
                        .foregroundStyle(LiveActivityStyle.ink)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(10)
        } else {
            VStack(alignment: .leading, spacing: LiveActivityStyle.blockGap) {
                LiveActivityHeader(symbol: "flag.checkered", hue: LiveActivityStyle.ink, label: String(localized: "Jour de course"))
                // The finish on the title's line: a row of its own pushed past the 160 pt.
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(attributes.title)
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(LiveActivityStyle.ink)
                        .lineLimit(1)
                    Spacer(minLength: 8)
                    if let finish = attributes.finishSec {
                        Text("Projection")
                            .font(.system(size: 13))
                            .foregroundStyle(LiveActivityStyle.slate)
                        Text(PlanDayLiveCopy.raceClock(finish))
                            .font(.system(size: 20, weight: .bold).monospacedDigit())
                            .foregroundStyle(LiveActivityStyle.ink)
                    }
                }
                RaceDayLegs(legs: attributes.legs)
                if let note = state.note {
                    Text(note)
                        .font(.system(size: 13))
                        .foregroundStyle(LiveActivityStyle.slate)
                        .lineLimit(1)
                }
            }
            .padding(LiveActivityStyle.insets)
            .frame(maxHeight: LiveActivityStyle.maxHeight)
        }
    }
}

/// Each leg: its projected time over its sport, led by the sport's dot.
private struct RaceDayLegs: View {
    let legs: [RaceDayAttributes.Leg]
    @Environment(\.isLuminanceReduced) private var dimmed

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            ForEach(Array(legs.prefix(4).enumerated()), id: \.offset) { _, leg in
                VStack(alignment: .leading, spacing: 0) {
                    Text(PlanDayLiveCopy.raceClock(leg.seconds))
                        .font(.system(size: 20, weight: .bold).monospacedDigit())
                        .foregroundStyle(LiveActivityStyle.ink)
                    HStack(spacing: 4) {
                        Circle()
                            .fill(dimmed ? LiveActivityStyle.slate : SportHue.hue(for: leg.activityType))
                            .frame(width: 8, height: 8)
                        Text(leg.activityType.label)
                            .font(.system(size: 12))
                            .foregroundStyle(LiveActivityStyle.slate)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }
}

// MARK: - Previews

#Preview("Séance du jour", as: .content, using: SessionDayAttributes(
    sessionId: "ps", sport: "RUN", title: "Course · Seuil", detail: "3 × 10' · 58 min",
    startsAt: Date.now.addingTimeInterval(45 * 60).timeIntervalSince1970, isKey: true,
    blocks: [.init(work: false, seconds: 900), .init(work: true, seconds: 600), .init(work: false, seconds: 120),
             .init(work: true, seconds: 600), .init(work: false, seconds: 120), .init(work: true, seconds: 600),
             .init(work: false, seconds: 600)]
)) {
    SessionDayLiveActivity()
} contentStates: {
    SessionDayAttributes.ContentState()
}

#Preview("Jour de course", as: .content, using: RaceDayAttributes(
    goalId: "g", title: "Triathlon M d'Annecy",
    legs: [.init(sport: "SWIM", seconds: 1_680), .init(sport: "BIKE", seconds: 4_320), .init(sport: "RUN", seconds: 2_640)],
    finishSec: 9_060, targetSec: nil
)) {
    RaceDayLiveActivity()
} contentStates: {
    RaceDayAttributes.ContentState()
}
