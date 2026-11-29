import SwiftUI

/// A session the coach proposes, drawn from `presentWorkout` (SHARPIT ADR-111): what it is for,
/// how long, its blocks in order the way the watch runs them, and the athlete's own cautions.
/// Nothing on it writes the plan: « Ajouter au plan » asks for it in the thread, as the athlete's
/// own question, and the coach answers with a proposal to validate.
struct CoachWorkoutCard: View {
    let workout: CoachWorkout
    /// Asks the coach to put this session in the plan — nil once the thread has moved on.
    var onAdd: (() -> Void)? = nil

    @Environment(\.isExpertReading) private var isExpertReading

    var body: some View {
        VStack(alignment: .leading, spacing: SharpitSpacing.md) {
            SharpitCardHeader(
                title: workout.type.label,
                symbol: workout.type.symbolName,
                subtitle: CoachWorkoutFormat.summary(workout, isExpertReading: isExpertReading),
                showsChevron: false
            ) {
                if let intensity = workout.intensity {
                    SharpitPill(CoachProposal.intensityLabels[intensity] ?? intensity)
                }
            }

            VStack(alignment: .leading, spacing: SharpitSpacing.xxs) {
                Text(workout.title)
                    .font(SharpitTypography.cardTitle)
                    .tracking(SharpitTypography.cardTitleTracking)
                    .foregroundStyle(SharpitColor.foreground)
                Text(workout.purpose)
                    .font(SharpitTypography.body)
                    .foregroundStyle(SharpitColor.slate)
            }
            .fixedSize(horizontal: false, vertical: true)

            if let blocks = workout.endurancePrescription?.blocks, !blocks.isEmpty {
                VStack(alignment: .leading, spacing: SharpitSpacing.sm) {
                    ForEach(Array(blocks.enumerated()), id: \.offset) { _, block in
                        CoachWorkoutBlockView(block: block)
                    }
                }
            }

            if let exercises = workout.strengthPrescription?.sets, !exercises.isEmpty {
                VStack(alignment: .leading, spacing: SharpitSpacing.sm) {
                    ForEach(Array(exercises.enumerated()), id: \.offset) { _, exercise in
                        CoachWorkoutLine(
                            title: exercise.exercise,
                            detail: CoachWorkoutFormat.exercise(exercise),
                            notes: exercise.notes
                        )
                    }
                }
            }

            ForEach(Array(workout.warnings.enumerated()), id: \.offset) { _, warning in
                Label(warning, systemImage: "exclamationmark.triangle")
                    .font(SharpitTypography.meta)
                    .foregroundStyle(SharpitColor.statusWatchForeground)
                    .fixedSize(horizontal: false, vertical: true)
            }

            // The card is a session to read; this asks for it in the thread, where the coach
            // answers with a proposal to validate — the card itself never writes the plan.
            if let onAdd {
                Button(action: onAdd) {
                    Text("Ajouter au plan").frame(maxWidth: .infinity)
                }
                .buttonStyle(CliniqueButtonStyle(kind: .outline))
            }
        }
        .padding(SharpitSpacing.cardPadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .sharpitSurface(.panel)
    }
}

/// One block of a workout: a single step, or a repeated group under its count (« 6× »).
struct CoachWorkoutBlockView: View {
    let block: CoachWorkout.Block

    var body: some View {
        if block.repeats > 1 {
            VStack(alignment: .leading, spacing: SharpitSpacing.xs) {
                Text("\(block.repeats)×")
                    .font(SharpitTypography.bodyEmphasis.monospacedDigit())
                    .foregroundStyle(SharpitColor.foreground)
                    .accessibilityLabel(String(localized: "\(block.repeats) répétitions"))
                steps
                    .padding(.leading, SharpitSpacing.md)
            }
        } else {
            steps
        }
    }

    private var steps: some View {
        VStack(alignment: .leading, spacing: SharpitSpacing.xs) {
            ForEach(Array(block.steps.enumerated()), id: \.offset) { _, step in
                CoachWorkoutLine(
                    title: CoachWorkoutFormat.stepKind(step),
                    detail: CoachWorkoutFormat.stepDetail(step),
                    notes: step.notes
                )
            }
        }
    }
}

/// A row of the card: a name, its figures, and the coach's cue under them.
private struct CoachWorkoutLine: View {
    let title: String
    let detail: String
    let notes: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(SharpitTypography.bodyEmphasis)
                .foregroundStyle(SharpitColor.foreground)
            if !detail.isEmpty {
                Text(detail)
                    .font(SharpitTypography.meta.monospacedDigit())
                    .foregroundStyle(SharpitColor.foreground)
            }
            if let notes, !notes.isEmpty {
                Text(notes)
                    .font(SharpitTypography.meta)
                    .foregroundStyle(SharpitColor.slate)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
    }
}

/// The questions the coach offers next. A tap sends one as the athlete's own question.
///
/// Lines, as the empty thread's ways in are: a reply glyph and the question, split by hairlines.
/// The grey capsules they replace read as tags stuck under the answer (the athlete's remark, 2026-11-29).
struct CoachFollowUpsView: View {
    let suggestions: [String]
    let onSelect: (String) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(suggestions, id: \.self) { suggestion in
                CliniqueDivider()
                Button {
                    onSelect(suggestion)
                } label: {
                    HStack(alignment: .firstTextBaseline, spacing: SharpitSpacing.sm) {
                        Image(systemName: "arrow.turn.down.right")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(SharpitColor.pillarCoach)
                            .accessibilityHidden(true)
                        Text(suggestion)
                            .font(SharpitTypography.system(size: 15, weight: .regular, relativeTo: .subheadline))
                            .foregroundStyle(SharpitColor.foreground)
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                    }
                    .padding(.vertical, 12)
                    .frame(minHeight: SharpitSpacing.minimumTouchTarget)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.sharpitPressable)
                .accessibilityHint(String(localized: "Envoie cette question au coach"))
            }
        }
        .padding(.top, SharpitSpacing.sm)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
