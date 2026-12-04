import ActivityKit
import SwiftUI
import WidgetKit

/// Lock screen, Dynamic Island, Watch and CarPlay for a coach turn left mid-reply
/// (`docs/adr/0052`): the question on top, what the coach reads as it reads it, then the answer's
/// first sentence once it is there. The coach's purple marks the tile; a ready answer takes the
/// good status, a cut one the caution ink.
struct CoachReplyLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: CoachReplyAttributes.self) { context in
            CoachReplyFace(state: context.state, question: context.attributes.question)
                .activityBackgroundTint(LiveActivityStyle.ground)
                .activitySystemActionForegroundColor(LiveActivityStyle.ink)
                .widgetURL(WidgetSnapshot.link("/coach"))
        } dynamicIsland: { context in
            let state = context.state
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    LiveActivityTile(symbol: "text.bubble", hue: LiveActivityStyle.coach, size: 36)
                        .padding(.leading, 4)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    CoachReplyStatusMark(phase: state.phase)
                        .padding(.trailing, 4)
                }
                DynamicIslandExpandedRegion(.center) {
                    Text(CoachReplyLiveActivityCopy.headline(phase: state.phase))
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(CoachReplyTone.label(state.phase))
                        .lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    CoachReplyBody(state: state, question: context.attributes.question, compact: true)
                        .padding(.horizontal, 4)
                }
            } compactLeading: {
                Image(systemName: "text.bubble.fill")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(LiveActivityStyle.coach)
            } compactTrailing: {
                CoachReplyStatusMark(phase: state.phase, size: 14)
            } minimal: {
                CoachReplyStatusMark(phase: state.phase, size: 14)
            }
            .keylineTint(LiveActivityStyle.coach)
            .widgetURL(WidgetSnapshot.link("/coach"))
        }
        .supplementalActivityFamilies([.small])
    }
}

private enum CoachReplyTone {
    static func label(_ phase: CoachReplyAttributes.Phase) -> Color {
        phase == .failed ? LiveActivityStyle.caution : LiveActivityStyle.slate
    }
}

private struct CoachReplyFace: View {
    let state: CoachReplyAttributes.ContentState
    let question: String?
    @Environment(\.activityFamily) private var family

    var body: some View {
        if family == .small {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    LiveActivityTile(symbol: "text.bubble", hue: LiveActivityStyle.coach, size: 20)
                    Spacer(minLength: 0)
                    CoachReplyStatusMark(phase: state.phase, size: 16)
                }
                Text(CoachReplyLiveActivityCopy.headline(phase: state.phase))
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(CoachReplyTone.label(state.phase))
                    .lineLimit(1)
                if state.phase == .ready {
                    Text(CoachReplyPreview.verdict(from: state.preview).lead)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(LiveActivityStyle.ink)
                        .lineLimit(2)
                        .privacySensitive()
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(10)
        } else {
            VStack(alignment: .leading, spacing: LiveActivityStyle.blockGap) {
                LiveActivityHeader(
                    symbol: "text.bubble",
                    hue: LiveActivityStyle.coach,
                    label: CoachReplyLiveActivityCopy.headline(phase: state.phase),
                    labelTint: CoachReplyTone.label(state.phase)
                ) {
                    CoachReplyStatusMark(phase: state.phase, size: 18)
                }
                CoachReplyBody(state: state, question: question, compact: false)
            }
            .padding(LiveActivityStyle.insets)
            .frame(maxHeight: LiveActivityStyle.maxHeight)
        }
    }
}

/// The question, then the reads under way or the answer's lead, then its one action.
private struct CoachReplyBody: View {
    let state: CoachReplyAttributes.ContentState
    let question: String?
    let compact: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: LiveActivityStyle.blockGap) {
            if let quoted = CoachReplyPreview.question(question) {
                Text(quoted)
                    .font(.system(size: state.phase == .replying ? 15 : 13, weight: state.phase == .replying ? .semibold : .regular))
                    .foregroundStyle(state.phase == .replying ? LiveActivityStyle.ink : LiveActivityStyle.slate)
                    .lineLimit(1)
                    .privacySensitive()
            }
            switch state.phase {
            case .replying:
                CoachReplySteps(steps: state.steps ?? [])
            case .ready:
                let verdict = CoachReplyPreview.verdict(from: state.preview)
                Text(verdict.lead)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(LiveActivityStyle.ink)
                    .lineLimit(compact ? 1 : 2)
                    .privacySensitive()
                if let rest = verdict.rest, !compact {
                    Text(rest)
                        .font(.system(size: 14))
                        .foregroundStyle(LiveActivityStyle.slate)
                        .lineLimit(1)
                        // The answer quotes the athlete's health context: hidden on a locked screen.
                        .privacySensitive()
                }
            case .failed:
                Text(CoachReplyLiveActivityCopy.detail(phase: .failed, preview: "") ?? "")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(LiveActivityStyle.ink)
                    .lineLimit(1)
                LiveActivityActions {
                    Link(destination: WidgetSnapshot.link("/coach")) {
                        Text("Reprendre la réponse")
                    }
                    .buttonStyle(LiveActivityButtonStyle(prominent: true))
                }
            }
        }
    }
}

/// The last reads, a check for each done and a spinner for the one under way; before the
/// first tool, the line the thread shows (« Lecture de tes données »).
private struct CoachReplySteps: View {
    let steps: [CoachReplyAttributes.Step]
    @Environment(\.isLuminanceReduced) private var dimmed

    var body: some View {
        let shown = steps.isEmpty
            ? [CoachReplyAttributes.Step(label: String(localized: "Lecture de tes données"), done: false)]
            : Array(steps.suffix(CoachReplyPreview.maxSteps))
        VStack(alignment: .leading, spacing: 3) {
            ForEach(shown, id: \.label) { step in
                HStack(spacing: 6) {
                    Image(systemName: step.done ? "checkmark" : "ellipsis")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(step.done && !dimmed ? LiveActivityStyle.good : LiveActivityStyle.slate)
                        .frame(width: 14)
                    Text(step.label)
                        .font(.system(size: 14))
                        .foregroundStyle(step.done ? LiveActivityStyle.slate : LiveActivityStyle.ink)
                        .lineLimit(1)
                }
            }
        }
    }
}

/// Writing, ready or stopped — a spinner, the good status's check, a caution mark.
private struct CoachReplyStatusMark: View {
    let phase: CoachReplyAttributes.Phase
    var size: CGFloat = 22
    @Environment(\.isLuminanceReduced) private var dimmed

    var body: some View {
        switch phase {
        case .replying:
            ProgressView()
                .tint(LiveActivityStyle.coach)
                .controlSize(size < 20 ? .mini : .small)
        case .ready:
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: size, weight: .semibold))
                .foregroundStyle(dimmed ? LiveActivityStyle.slate : LiveActivityStyle.good)
        case .failed:
            Image(systemName: "exclamationmark.circle.fill")
                .font(.system(size: size, weight: .semibold))
                .foregroundStyle(LiveActivityStyle.caution)
        }
    }
}

// MARK: - Previews

private extension CoachReplyAttributes {
    static let preview = CoachReplyAttributes(conversationId: "c", question: "Je garde le seuil demain ou je lève le pied ?")
}

#Preview("Coach", as: .content, using: CoachReplyAttributes.preview) {
    CoachReplyLiveActivity()
} contentStates: {
    CoachReplyAttributes.ContentState(phase: .replying, steps: [
        .init(label: "Lecture de tes scores du jour", done: true),
        .init(label: "Lecture de ton plan", done: false),
    ])
    CoachReplyAttributes.ContentState(phase: .ready, preview: "Garde le seuil, mais 3 × 8' au lieu de 3 × 10'. Ta charge est 18 % au-dessus de ta moyenne…")
    CoachReplyAttributes.ContentState(phase: .failed)
}
