import SwiftUI

/// The session's breakdown — what to actually do, in order, as a table on the sheet: how long,
/// what, at what. Targets are already resolved server-side, so nothing here computes a band.
struct PlannedSessionBreakdownList: View {
    let steps: [V1PlannedSessionStep]
    let derived: Bool
    /// The sport's hue, for the session's shape; none, the shape is ink.
    var hue: Color = SharpitColor.foreground
    /// Off where the page already draws the session above.
    var showsShape = true

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: SharpitSpacing.xs) {
                Text("Déroulé")
                    .font(SharpitTypography.sectionTitle)
                    .tracking(SharpitTypography.sectionTitleTracking)
                    .foregroundStyle(SharpitColor.foreground)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
                if derived {
                    PlannedStepsEstimatedTag()
                }
            }
            if showsShape, let shape = SessionShapeSegment.segments(from: steps) {
                SessionShapeBar(segments: shape, hue: hue)
                    .padding(.top, 6)
                    .padding(.bottom, 2)
            }
            PlannedStepTable(steps: steps)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// The session at a glance: one bar a step, as wide as it lasts, as tall as it is hard — the
/// work in the sport's hue, the rest of the session paler (`docs/adr/0064`).
struct SessionShapeBar: View {
    let segments: [SessionShapeSegment]
    let hue: Color
    private let height: CGFloat = 44
    private let gap: CGFloat = 2

    var body: some View {
        GeometryReader { proxy in
            let total = segments.reduce(0) { $0 + $1.seconds }
            let free = max(0, proxy.size.width - gap * CGFloat(segments.count - 1))
            HStack(alignment: .bottom, spacing: gap) {
                ForEach(Array(segments.enumerated()), id: \.offset) { _, segment in
                    RoundedRectangle(cornerRadius: 3, style: .continuous)
                        .fill(hue.opacity(segment.isWork ? 1 : 0.32))
                        .frame(width: max(2, free * segment.seconds / total), height: max(6, height * segment.level))
                }
            }
            .frame(height: height, alignment: .bottom)
        }
        .frame(height: height)
        .accessibilityHidden(true)
    }
}

/// The athlete did not write this breakdown; saying so is the honest version of showing it.
struct PlannedStepsEstimatedTag: View {
    var body: some View {
        Text("Estimé")
            .font(SharpitTypography.label)
            .tracking(SharpitTypography.labelTracking)
            .foregroundStyle(SharpitColor.slate)
            .padding(.horizontal, SharpitSpacing.xs)
            .padding(.vertical, 2)
            .background(SharpitColor.tile, in: Capsule())
    }
}

/// The steps as lines split by hairlines — the breakdown's own body, and a brick leg's.
///
/// A repeated set is named once (« 5 fois ») over the lines it repeats, which a rule down their
/// leading edge holds together: the block and its recovery are done five times, as a pair.
struct PlannedStepTable: View {
    let steps: [V1PlannedSessionStep]

    /// A table with illustrated exercises gives every line its slot — a quiet glyph where an
    /// exercise has no picture — so the names and doses line up down the page.
    private var hasPictures: Bool {
        steps.contains { ExerciseMotionLibrary.key(name: $0.label) != nil }
    }

    var body: some View {
        let sets = PlannedStepSet.sets(from: steps)
        let hasPictures = hasPictures
        VStack(spacing: 0) {
            ForEach(Array(sets.enumerated()), id: \.element.id) { index, set in
                if index > 0 { CliniqueDivider() }
                if set.isRepeated {
                    RepeatedSet(set: set, hasPictures: hasPictures)
                } else {
                    ForEach(set.steps) { PlannedStepLine(step: $0, hasPictures: hasPictures) }
                }
            }
        }
    }
}

/// « 5 fois » over the steps it repeats.
private struct RepeatedSet: View {
    let set: PlannedStepSet
    let hasPictures: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Label("\(set.repeatCount) fois", systemImage: "repeat")
                .font(SharpitTypography.system(size: 13, weight: .semibold, relativeTo: .footnote, digits: true))
                .foregroundStyle(SharpitColor.slate)
                .padding(.top, 14)
            VStack(spacing: 0) {
                ForEach(Array(set.steps.enumerated()), id: \.element.id) { index, step in
                    if index > 0 { CliniqueDivider() }
                    PlannedStepLine(step: step, hasPictures: hasPictures)
                }
            }
            .padding(.leading, 12)
            .overlay(alignment: .leading) {
                Capsule().fill(SharpitColor.foreground).frame(width: 2).padding(.vertical, 14)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(set.repeatCount) fois : " + set.steps.map(\.spokenLabel).joined(separator: String(localized: ", puis ")))
    }
}

/// One step's line: how long, what (and the note under it), at what.
///
/// Strength labels are often long French movement names; they wrap between the two figures
/// rather than widen the drawer past the screen.
private struct PlannedStepLine: View {
    let step: V1PlannedSessionStep
    let hasPictures: Bool
    @Environment(\.openPlannedExercise) private var openExercise

    /// One width for the dose or duration column down the whole table: « 15 min », « 4 × 8 ».
    @ScaledMetric(relativeTo: .callout) private var doseWidth: CGFloat = 64

    var body: some View {
        if let openExercise, PlannedExerciseLink.opens(step) {
            Button { openExercise(step) } label: {
                HStack(spacing: 8) {
                    line
                    Image(systemName: "chevron.right")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(SharpitColor.slate)
                        .accessibilityHidden(true)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.sharpitPressable)
            .accessibilityHint(String(localized: "Ouvre la fiche de l’exercice"))
        } else {
            line
        }
    }

    private var line: some View {
        HStack(alignment: .center, spacing: 12) {
            if let detail = step.detail {
                Text(detail)
                    .font(SharpitTypography.system(size: 16, weight: .semibold, relativeTo: .callout, digits: true))
                    .foregroundStyle(SharpitColor.foreground)
                    .lineLimit(2)
                    .minimumScaleFactor(0.85)
                    .multilineTextAlignment(.leading)
                    .frame(width: doseWidth, alignment: .leading)
            }
            if hasPictures { picture }
            VStack(alignment: .leading, spacing: 2) {
                Text(step.label)
                    .font(SharpitTypography.system(size: 16, weight: .regular, relativeTo: .callout))
                    .foregroundStyle(SharpitColor.foreground)
                    .fixedSize(horizontal: false, vertical: true)
                if let notes = step.notes, !notes.isEmpty {
                    Text(notes)
                        .font(SharpitTypography.system(size: 13, weight: .regular, relativeTo: .footnote, digits: true))
                        .foregroundStyle(SharpitColor.slate)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if step.target == nil, let feel = step.guideFeel {
                    Text(feel)
                        .font(SharpitTypography.system(size: 13, weight: .regular, relativeTo: .footnote, digits: true))
                        .foregroundStyle(SharpitColor.slate)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if step.target == nil, let ceiling = step.guideCeiling {
                guideCapsule(ceiling)
            }
            if let target = step.target {
                Text(target)
                    .font(SharpitTypography.system(size: 14, weight: .semibold, relativeTo: .footnote, digits: true))
                    .foregroundStyle(SharpitColor.foreground)
                    .multilineTextAlignment(.trailing)
                    .frame(maxWidth: 150, alignment: .trailing)
                    .fixedSize(horizontal: true, vertical: false)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(SharpitColor.tile, in: Capsule())
            }
        }
        .padding(.vertical, 14)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(step.spokenLabel)
    }

    /// A guide reads quieter than a target: outlined, not filled, and named as a guide, so the
    /// athlete knows the number is a ceiling to respect, not a band to hold.
    private func guideCapsule(_ ceiling: String) -> some View {
        VStack(alignment: .trailing, spacing: 2) {
            Text(String(localized: "Repère"))
                .font(SharpitTypography.system(size: 11, weight: .regular, relativeTo: .caption2))
                .foregroundStyle(SharpitColor.slate)
            Text(ceiling)
                .font(SharpitTypography.system(size: 14, weight: .semibold, relativeTo: .footnote, digits: true))
                .foregroundStyle(SharpitColor.slate)
                .fixedSize(horizontal: true, vertical: false)
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .overlay(Capsule().strokeBorder(SharpitColor.slate.opacity(0.35), lineWidth: 1))
        }
    }

    /// The exercise's picture, or the same slot with a quiet glyph.
    @ViewBuilder
    private var picture: some View {
        if PlannedExerciseLink.opens(step) {
            ExerciseThumbView(name: step.label, size: 40)
        } else {
            Image(systemName: "figure.strengthtraining.traditional")
                .font(.system(size: 16, weight: .regular))
                .foregroundStyle(SharpitColor.slate.opacity(0.6))
                .frame(width: 40, height: 40)
                .background(SharpitColor.tile, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .accessibilityHidden(true)
        }
    }
}

/// A strength step names an exercise the app can show — its sheet, its mannequin, how to do it.
@MainActor enum PlannedExerciseLink {
    static func opens(_ step: V1PlannedSessionStep) -> Bool {
        ExerciseMotionLibrary.motion(name: step.label) != nil
            || ExerciseMediaCatalog.resolveCatalogId(name: step.label) != nil
    }
}

extension EnvironmentValues {
    /// Set by a screen that can show an exercise's sheet: the déroulé's exercise lines become taps.
    @Entry var openPlannedExercise: ((V1PlannedSessionStep) -> Void)?
}

private extension V1PlannedSessionStep {
    var spokenLabel: String {
        let guide = target == nil ? guideCeiling.map { String(localized: "repère \($0)") } : nil
        let feel = target == nil ? guideFeel : nil
        return [label, detail, target, guide, feel, notes].compactMap { $0 }.joined(separator: ", ")
    }
}

#Preview("Endurance") {
    PlannedSessionBreakdownList(
        steps: [
            V1PlannedSessionStep(
                key: "0-0", label: String(localized: "Échauffement"), detail: String(localized: "15 min"), group: "0",
                guideCeiling: "max 5:38/km", guideFeel: "RPE 2–4 · monte progressivement"
            ),
            V1PlannedSessionStep(
                key: "1-0",
                label: String(localized: "Bloc"),
                detail: String(localized: "3 min"),
                target: "4:05 – 4:20 /km",
                group: "1",
                repeatCount: 5
            ),
            V1PlannedSessionStep(
                key: "1-1", label: String(localized: "Récup"), detail: "90 s", group: "1", repeatCount: 5,
                guideCeiling: "max 6:32/km", guideFeel: "RPE 1–2 · garde le mouvement"
            ),
            V1PlannedSessionStep(
                key: "2-0", label: String(localized: "Retour au calme"), detail: String(localized: "10 min"), group: "2",
                guideCeiling: "max 6:32/km", guideFeel: "RPE 1–2 · laisse redescendre le cardio"
            ),
        ],
        derived: false
    )
    .padding()
    .background(SharpitCanvasBackground())
}

#Preview("Force / mobilité") {
    PlannedSessionBreakdownList(
        steps: [
            V1PlannedSessionStep(
                key: "strength-0",
                label: String(localized: "Étirements dynamiques hanches et ischio-jambiers unilatéraux"),
                detail: "3 × 45 s"
            ),
            V1PlannedSessionStep(
                key: "strength-1",
                label: String(localized: "Rotation externe d'épaule à la bande élastique"),
                detail: "3 × 12",
                target: String(localized: "Bande légère")
            ),
        ],
        derived: false
    )
    .frame(width: 375)
    .padding()
    .background(SharpitCanvasBackground())
}
