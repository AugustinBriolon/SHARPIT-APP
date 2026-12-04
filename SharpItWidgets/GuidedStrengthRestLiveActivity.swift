import ActivityKit
import AppIntents
import SwiftUI
import WidgetKit

/// Lock screen, Dynamic Island, Watch and CarPlay for a guided strength session (`docs/adr/0052`).
/// In a set the exercise and its load lead and « Série faite » ticks it without unlocking; at rest
/// the countdown leads, the set just done and the next one beside it, ±time and « Passer » under
/// it; once saved, the summary stays a quarter of an hour. Strength's pink marks the glyph only.
struct GuidedStrengthRestLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: GuidedStrengthRestAttributes.self) { context in
            GuidedStrengthFace(
                state: context.state,
                title: context.attributes.sessionTitle,
                startedAt: context.attributes.startedAt,
                isStale: context.isStale
            )
            .activityBackgroundTint(LiveActivityStyle.ground)
            .activitySystemActionForegroundColor(LiveActivityStyle.ink)
            .widgetURL(WidgetSnapshot.link("/plan"))
        } dynamicIsland: { context in
            let state = context.state
            let startedAt = context.attributes.startedAt
            let readout = GuidedStrengthLiveReadout(state: state, title: context.attributes.sessionTitle, isStale: context.isStale)
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    LiveActivityTile(symbol: readout.symbol, hue: readout.hue, size: 36)
                        .padding(.leading, 4)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    GuidedStrengthClock(state: state, startedAt: startedAt, isStale: context.isStale)
                        .font(.system(size: 28, weight: .bold).monospacedDigit())
                        .foregroundStyle(LiveActivityStyle.ink)
                        .multilineTextAlignment(.trailing)
                        .frame(maxWidth: 96, alignment: .trailing)
                        .padding(.trailing, 4)
                }
                DynamicIslandExpandedRegion(.center) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(readout.label)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(readout.labelTint)
                        Text(readout.headline)
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(LiveActivityStyle.ink)
                    }
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(alignment: .leading, spacing: LiveActivityStyle.blockGap) {
                        if let line = readout.detailLine {
                            Text(line)
                                .font(.system(size: 15).monospacedDigit())
                                .foregroundStyle(LiveActivityStyle.slate)
                                .lineLimit(1)
                        }
                        GuidedStrengthRestBar(state: state)
                        GuidedStrengthActions(state: state, isStale: context.isStale)
                    }
                    .padding(.horizontal, 4)
                }
            } compactLeading: {
                GuidedStrengthCompactLeading(state: state, readout: readout)
            } compactTrailing: {
                GuidedStrengthClock(state: state, startedAt: startedAt, isStale: context.isStale)
                    .font(.system(size: 14, weight: .semibold).monospacedDigit())
                    .foregroundStyle(state.kind == .resting ? readout.hue : LiveActivityStyle.ink)
                    .multilineTextAlignment(.trailing)
                    .frame(width: 44, alignment: .trailing)
            } minimal: {
                GuidedStrengthMinimal(state: state, readout: readout)
            }
            .keylineTint(readout.hue)
            .widgetURL(WidgetSnapshot.link("/plan"))
        }
        .supplementalActivityFamilies([.small])
    }
}

/// Words, glyph and hue of a state, shared by every surface.
struct GuidedStrengthLiveReadout {
    let state: GuidedStrengthRestAttributes.ContentState
    let title: String
    var isStale = false

    var hue: Color { SportHue.strength }

    /// The rest ran out while the app slept: the next set is the athlete's.
    var restIsOver: Bool {
        guard state.kind == .resting, !state.isPaused else { return false }
        return isStale || (state.endsAt.map { $0 <= .now } ?? true)
    }

    var symbol: String {
        switch state.kind {
        case .resting: restIsOver ? "dumbbell.fill" : (state.isPaused ? "pause.fill" : "timer")
        case .active: state.sessionPaused == true ? "pause.fill" : "dumbbell.fill"
        case .finished: "checkmark"
        }
    }

    /// « Exercice 3/6 · série 2/4 », « Repos », « Séance terminée ».
    var label: String {
        switch state.kind {
        case .finished: return String(localized: "Séance terminée")
        case .resting:
            if restIsOver { return String(localized: "Repos terminé") }
            return state.isPaused ? String(localized: "Repos en pause") : String(localized: "Repos")
        case .active:
            if state.sessionPaused == true { return String(localized: "Séance en pause") }
            guard let position = state.position else { return GuidedStrengthRestLiveActivityCopy.activeTitle }
            return GuidedStrengthLivePositionCopy.line(position)
        }
    }

    var labelTint: Color {
        let paused = (state.kind == .resting && state.isPaused) || (state.kind == .active && state.sessionPaused == true)
        return paused ? LiveActivityStyle.caution : LiveActivityStyle.slate
    }

    /// The exercise in hand (or next), else the session's title.
    var headline: String {
        let name = state.nextExercise.trimmingCharacters(in: .whitespacesAndNewlines)
        if state.kind != .finished, !name.isEmpty { return name }
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? GuidedStrengthRestLiveActivityCopy.activeTitle : trimmed
    }

    /// The Island's line under the name: the load, or at rest « Ensuite · série 3/4 · 8 × 60 kg ».
    var detailLine: String? {
        switch state.kind {
        case .finished:
            return state.summary.map(GuidedStrengthLivePositionCopy.summaryLine)
        case .active:
            return state.load
        case .resting:
            return GuidedStrengthLivePositionCopy.nextLine(position: state.position, load: state.load)
        }
    }

    /// The rest's span when it is running and its start is known.
    var restInterval: ClosedRange<Date>? {
        guard state.kind == .resting, !state.isPaused, !restIsOver,
              let start = state.restStartedAt, let end = state.endsAt, start < end else { return nil }
        return start...end
    }
}

/// The lock screen, or the Watch and CarPlay's small face.
private struct GuidedStrengthFace: View {
    let state: GuidedStrengthRestAttributes.ContentState
    let title: String
    let startedAt: Date
    let isStale: Bool
    @Environment(\.activityFamily) private var family

    var body: some View {
        let readout = GuidedStrengthLiveReadout(state: state, title: title, isStale: isStale)
        Group {
            if family == .small {
                GuidedStrengthSmallFace(state: state, readout: readout, startedAt: startedAt, isStale: isStale)
            } else {
                GuidedStrengthLockScreen(state: state, readout: readout, startedAt: startedAt, isStale: isStale)
            }
        }
    }
}

private struct GuidedStrengthLockScreen: View {
    let state: GuidedStrengthRestAttributes.ContentState
    let readout: GuidedStrengthLiveReadout
    let startedAt: Date
    let isStale: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: LiveActivityStyle.blockGap) {
            switch state.kind {
            case .finished: finished
            case .resting where !readout.restIsOver: resting
            default: inSet
            }
        }
        .padding(LiveActivityStyle.insets)
        .frame(maxHeight: LiveActivityStyle.maxHeight)
    }

    // MARK: In a set (or the rest ran out: the next set is in hand)

    @ViewBuilder private var inSet: some View {
        LiveActivityHeader(symbol: readout.symbol, hue: readout.hue, label: readout.label, labelTint: readout.labelTint) {
            GuidedStrengthClock(state: state, startedAt: startedAt, isStale: isStale, sessionClock: true)
                .frame(maxWidth: 64, alignment: .trailing)
        }
        // The pips sit on the load's baseline: they count the sets of what it names.
        HStack(alignment: .lastTextBaseline, spacing: 12) {
            VStack(alignment: .leading, spacing: LiveActivityStyle.lineGap) {
                Text(readout.headline)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(LiveActivityStyle.ink)
                Text(state.load ?? state.nextSetLine)
                    .font(.system(size: 26, weight: .bold).monospacedDigit())
                    .tracking(-0.4)
                    .foregroundStyle(LiveActivityStyle.ink)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            Spacer(minLength: 0)
            if let position = state.position {
                LiveActivitySetPips(done: position.setsDone, count: position.setCount)
                    .alignmentGuide(.lastTextBaseline) { $0[.bottom] }
            }
        }
        GuidedStrengthActions(state: state, isStale: isStale)
    }

    // MARK: Resting

    @ViewBuilder private var resting: some View {
        LiveActivityHeader(symbol: readout.symbol, hue: readout.hue, label: readout.label, labelTint: readout.labelTint) {
            if let last = state.lastSet {
                GuidedStrengthDoneChip(text: last)
            }
        }
        // Two lines beside the clock, its height: three pushed the buttons past 160 pt.
        HStack(alignment: .center, spacing: 16) {
            GuidedStrengthClock(state: state, startedAt: startedAt, isStale: isStale)
                .font(.system(size: 36, weight: .bold).monospacedDigit())
                .tracking(-0.6)
                .foregroundStyle(state.isPaused ? LiveActivityStyle.slate : LiveActivityStyle.ink)
                .frame(maxWidth: 110, alignment: .leading)
            VStack(alignment: .leading, spacing: LiveActivityStyle.lineGap) {
                Text(GuidedStrengthLivePositionCopy.nextLabel(state.position))
                    .font(.system(size: 13))
                    .foregroundStyle(LiveActivityStyle.slate)
                (Text(readout.headline).fontWeight(.semibold)
                    + Text(state.load.map { " · \($0)" } ?? "").monospacedDigit())
                    .font(.system(size: 15))
                    .foregroundStyle(LiveActivityStyle.ink)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            Spacer(minLength: 0)
        }
        GuidedStrengthRestBar(state: state)
        GuidedStrengthActions(state: state, isStale: isStale)
    }

    // MARK: Finished

    @ViewBuilder private var finished: some View {
        LiveActivityHeader(symbol: "checkmark", hue: LiveActivityStyle.good, label: readout.label) {
            Text(readout.headline)
        }
        if let summary = state.summary {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                GuidedStrengthStat(figure: summary.duration, name: String(localized: "Durée"))
                GuidedStrengthStat(figure: GuidedStrengthLivePositionCopy.tonnes(summary.volumeKg), name: String(localized: "Volume"))
                GuidedStrengthStat(figure: "\(summary.sets)", name: String(localized: "Séries"))
            }
        }
    }
}

/// The Watch's Smart Stack and CarPlay: what is happening and the one figure that counts.
private struct GuidedStrengthSmallFace: View {
    let state: GuidedStrengthRestAttributes.ContentState
    let readout: GuidedStrengthLiveReadout
    let startedAt: Date
    let isStale: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                LiveActivityTile(symbol: readout.symbol, hue: readout.hue, size: 20)
                Text(readout.label)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(readout.labelTint)
                    .lineLimit(1)
            }
            Group {
                if state.kind == .resting, !readout.restIsOver {
                    GuidedStrengthClock(state: state, startedAt: startedAt, isStale: isStale)
                } else if state.kind == .finished {
                    Text(state.summary?.duration ?? "")
                } else {
                    Text(state.load ?? readout.headline)
                }
            }
            .font(.system(size: 26, weight: .bold).monospacedDigit())
            .foregroundStyle(LiveActivityStyle.ink)
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            Text(state.kind == .resting ? (readout.detailLine ?? "") : readout.headline)
                .font(.system(size: 12))
                .foregroundStyle(LiveActivityStyle.slate)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
    }
}

/// The buttons of a state; none on a dimmed screen or once finished.
private struct GuidedStrengthActions: View {
    let state: GuidedStrengthRestAttributes.ContentState
    let isStale: Bool

    var body: some View {
        let readout = GuidedStrengthLiveReadout(state: state, title: "", isStale: isStale)
        LiveActivityActions {
            switch state.kind {
            case .finished:
                EmptyView()
            case .resting where state.isPaused:
                Button(intent: GuidedResumeRestIntent()) { Text("Reprendre") }
                    .buttonStyle(LiveActivityButtonStyle(prominent: true))
                Button(intent: GuidedSkipRestIntent()) { Text("Passer le repos") }
                    .buttonStyle(LiveActivityButtonStyle())
            case .resting where !readout.restIsOver:
                Button(intent: GuidedRestAdjustIntent(seconds: -15)) { Text("−15 s") }
                    .buttonStyle(LiveActivityButtonStyle())
                Button(intent: GuidedRestAdjustIntent(seconds: 30)) { Text("+30 s") }
                    .buttonStyle(LiveActivityButtonStyle())
                Button(intent: GuidedSkipRestIntent()) { Text("Passer") }
                    .buttonStyle(LiveActivityButtonStyle(prominent: true))
            default:
                if state.sessionPaused != true {
                    Button(intent: GuidedSetDoneIntent()) {
                        Label("Série faite", systemImage: "checkmark")
                    }
                    .buttonStyle(LiveActivityButtonStyle(prominent: true))
                    Button(intent: GuidedSkipSetIntent()) { Text("Passer") }
                        .buttonStyle(LiveActivityButtonStyle())
                }
            }
        }
    }
}

/// The hero figure: the rest counting down (frozen when paused), else the session counting up.
private struct GuidedStrengthClock: View {
    let state: GuidedStrengthRestAttributes.ContentState
    let startedAt: Date
    var isStale = false
    /// The header's session clock, even at rest.
    var sessionClock = false

    var body: some View {
        if state.kind == .finished {
            Text(state.summary?.duration ?? "")
        } else if state.kind == .resting, !sessionClock {
            if state.isPaused {
                still(GuidedStrengthRestLiveActivityCopy.pausedLabel(seconds: state.remainingWhenPaused))
            } else if !isStale, let endsAt = state.endsAt, endsAt > .now {
                SharpitLiveTimerText(interval: Date.now..<endsAt, countsDown: true)
            } else {
                still("0:00")
            }
        } else {
            // A day: past the eight hours the system keeps an activity running.
            SharpitLiveTimerText(interval: startedAt..<startedAt.addingTimeInterval(86_400))
        }
    }

    private func still(_ figure: String) -> some View {
        Text(figure).lineLimit(1).minimumScaleFactor(0.5)
    }
}

/// A bar that drains with the rest; absent in a set or while paused.
private struct GuidedStrengthRestBar: View {
    let state: GuidedStrengthRestAttributes.ContentState
    @Environment(\.isLuminanceReduced) private var dimmed

    var body: some View {
        if let interval = GuidedStrengthLiveReadout(state: state, title: "").restInterval {
            ProgressView(timerInterval: interval, countsDown: true) {
                EmptyView()
            } currentValueLabel: {
                EmptyView()
            }
            .progressViewStyle(.linear)
            .tint(dimmed ? LiveActivityStyle.slate : LiveActivityStyle.ink)
        }
    }
}

/// « 8 × 60 kg » with a check, in the good status: the set just ticked.
private struct GuidedStrengthDoneChip: View {
    let text: String
    @Environment(\.isLuminanceReduced) private var dimmed

    var body: some View {
        Label(text, systemImage: "checkmark")
            .font(.system(size: 13, weight: .semibold).monospacedDigit())
            .labelStyle(.titleAndIcon)
            .foregroundStyle(dimmed ? LiveActivityStyle.slate : LiveActivityStyle.goodText)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(dimmed ? Color.clear : LiveActivityStyle.goodFill, in: Capsule())
    }
}

private struct GuidedStrengthStat: View {
    let figure: String
    let name: String

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(figure)
                .font(.system(size: 24, weight: .bold).monospacedDigit())
                .foregroundStyle(LiveActivityStyle.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(name)
                .font(.system(size: 12))
                .foregroundStyle(LiveActivityStyle.slate)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Compact leading: the rest's ring, else the glyph and the set (« 2/4 »).
private struct GuidedStrengthCompactLeading: View {
    let state: GuidedStrengthRestAttributes.ContentState
    let readout: GuidedStrengthLiveReadout

    var body: some View {
        if let interval = readout.restInterval {
            GuidedStrengthRing(interval: interval, hue: readout.hue)
        } else {
            HStack(spacing: 4) {
                Image(systemName: readout.symbol)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(readout.hue)
                if let position = state.position, state.kind != .finished {
                    Text(GuidedStrengthLivePositionCopy.setFraction(position))
                        .font(.system(size: 14, weight: .semibold).monospacedDigit())
                        .foregroundStyle(LiveActivityStyle.ink)
                }
            }
        }
    }
}

/// The Island's smallest form: the rest's ring, else the set, else the glyph.
private struct GuidedStrengthMinimal: View {
    let state: GuidedStrengthRestAttributes.ContentState
    let readout: GuidedStrengthLiveReadout

    var body: some View {
        if let interval = readout.restInterval {
            GuidedStrengthRing(interval: interval, hue: readout.hue)
        } else if let position = state.position, state.kind == .active {
            Text(GuidedStrengthLivePositionCopy.setFraction(position))
                .font(.system(size: 12, weight: .bold).monospacedDigit())
                .foregroundStyle(readout.hue)
        } else {
            Image(systemName: readout.symbol)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(readout.hue)
        }
    }
}

private struct GuidedStrengthRing: View {
    let interval: ClosedRange<Date>
    let hue: Color

    var body: some View {
        ProgressView(timerInterval: interval, countsDown: true) {
            EmptyView()
        } currentValueLabel: {
            EmptyView()
        }
        .progressViewStyle(.circular)
        .tint(hue)
    }
}

// MARK: - Previews

private extension GuidedStrengthRestAttributes {
    static let preview = GuidedStrengthRestAttributes(sessionTitle: "Haut du corps A", startedAt: .now.addingTimeInterval(-1_122))
}

private extension GuidedStrengthRestAttributes.ContentState {
    static let inSet = Self(
        kind: .active, nextExercise: "Développé couché", nextSetLine: "série 2 · 8 × 60 kg",
        position: .init(exercise: 3, exerciseCount: 6, set: 2, setCount: 4, setsDone: 1), load: "8 × 60 kg"
    )
    static let resting = Self(
        kind: .resting, endsAt: .now.addingTimeInterval(84), nextExercise: "Développé couché",
        nextSetLine: "série 3 · 8 × 60 kg", restStartedAt: .now.addingTimeInterval(-36),
        position: .init(exercise: 3, exerciseCount: 6, set: 3, setCount: 4, setsDone: 2), load: "8 × 60 kg", lastSet: "8 × 60 kg"
    )
    static let paused = Self(
        kind: .resting, remainingWhenPaused: 52, isPaused: true, nextExercise: "Développé couché",
        position: .init(exercise: 3, exerciseCount: 6, set: 3, setCount: 4, setsDone: 2), load: "8 × 60 kg", lastSet: "8 × 60 kg"
    )
    static let finished = Self(kind: .finished, summary: .init(duration: "52 min", sets: 18, volumeKg: 12_400))
}

#Preview("Écran verrouillé", as: .content, using: GuidedStrengthRestAttributes.preview) {
    GuidedStrengthRestLiveActivity()
} contentStates: {
    GuidedStrengthRestAttributes.ContentState.inSet
    GuidedStrengthRestAttributes.ContentState.resting
    GuidedStrengthRestAttributes.ContentState.paused
    GuidedStrengthRestAttributes.ContentState.finished
}

#Preview("Island étendue", as: .dynamicIsland(.expanded), using: GuidedStrengthRestAttributes.preview) {
    GuidedStrengthRestLiveActivity()
} contentStates: {
    GuidedStrengthRestAttributes.ContentState.inSet
    GuidedStrengthRestAttributes.ContentState.resting
}

#Preview("Island compacte", as: .dynamicIsland(.compact), using: GuidedStrengthRestAttributes.preview) {
    GuidedStrengthRestLiveActivity()
} contentStates: {
    GuidedStrengthRestAttributes.ContentState.inSet
    GuidedStrengthRestAttributes.ContentState.resting
}
