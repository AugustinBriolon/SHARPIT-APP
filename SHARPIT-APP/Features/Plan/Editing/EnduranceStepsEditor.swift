import SwiftUI

/// « Déroulé » written in place (`docs/adr/0051`): the steps as the drawer reads them — a repeat
/// named once, « 🔁 5 fois », over its lines held by a rule — with − and + on a repeat, a line that
/// opens its step, and « + Ajouter une étape ».
struct EnduranceStepsEditor: View {
    @Binding var steps: EnduranceStepsDraft
    /// The session's intensity, whose zone an effort step takes.
    let intensity: PlannedSessionIntensity?
    @State private var editing: EditedStep?

    private struct EditedStep: Identifiable {
        let step: EnduranceStepDraft
        let isNew: Bool
        var id: UUID { step.id }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Déroulé")
                .font(SharpitTypography.sectionTitle)
                .tracking(SharpitTypography.sectionTitleTracking)
                .foregroundStyle(SharpitColor.foreground)
                .accessibilityAddTraits(.isHeader)
                .padding(.bottom, 6)
            ForEach(steps.blocks) { block in
                switch block {
                case .step(let step):
                    line(step, inRepeat: false)
                case .repeated(let id, let iterations, let inner):
                    repeatHeader(id: id, iterations: iterations)
                    VStack(spacing: 0) {
                        ForEach(inner) { line($0, inRepeat: true) }
                    }
                    .padding(.leading, 12)
                    .overlay(alignment: .leading) {
                        Rectangle().fill(SharpitColor.foreground).frame(width: 2)
                    }
                    .padding(.leading, 2)
                }
            }
            Button {
                editing = EditedStep(step: EnduranceStepDraft(kind: .interval, length: .time(seconds: 300)), isNew: true)
            } label: {
                Text("+ Ajouter une étape")
                    .font(SharpitTypography.system(size: 15, weight: .regular, relativeTo: .subheadline))
                    .foregroundStyle(SharpitColor.foreground)
                    .padding(.horizontal, 16)
                    .frame(minHeight: 40)
                    .overlay(Capsule().strokeBorder(SharpitColor.outline, style: StrokeStyle(lineWidth: 1, dash: [4, 3])))
            }
            .buttonStyle(.sharpitPressable)
            .disabled(steps.blocks.count >= EnduranceStepsDraft.maxBlocks)
            .padding(.top, 12)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .animation(SharpitMotion.reveal, value: steps)
        .sheet(item: $editing) { edited in
            EnduranceStepSheet(
                step: edited.step,
                isNew: edited.isNew,
                onSave: { step in
                    if edited.isNew { steps.append(step) } else { steps.update(step) }
                },
                onDelete: edited.isNew ? nil : { steps.remove(stepId: edited.step.id) }
            )
        }
    }

    private func repeatHeader(id: UUID, iterations: Int) -> some View {
        HStack(spacing: SharpitSpacing.xs) {
            Text(verbatim: "🔁 \(String(localized: "\(iterations) fois"))")
                .font(SharpitTypography.system(size: 15, weight: .semibold, relativeTo: .subheadline, digits: true))
                .foregroundStyle(SharpitColor.slate)
                .contentTransition(.numericText(value: Double(iterations)))
            Spacer(minLength: 0)
            SharpitStepButton(symbol: "minus", label: String(localized: "Une répétition de moins")) {
                steps.setIterations(iterations - 1, ofBlock: id)
            }
            .disabled(iterations <= EnduranceStepsDraft.iterationsRange.lowerBound)
            SharpitStepButton(symbol: "plus", label: String(localized: "Une répétition de plus")) {
                steps.setIterations(iterations + 1, ofBlock: id)
            }
            .disabled(iterations >= EnduranceStepsDraft.iterationsRange.upperBound)
        }
        .padding(.top, 8)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(String(localized: "Répété \(iterations) fois"))
    }

    private func line(_ step: EnduranceStepDraft, inRepeat: Bool) -> some View {
        Button {
            editing = EditedStep(step: step, isNew: false)
        } label: {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Circle()
                    .fill(EnduranceStepZone.color(of: step.kind, intensity: intensity))
                    .frame(width: 8, height: 8)
                    .alignmentGuide(.firstTextBaseline) { $0[.bottom] - 1 }
                Text(step.lengthText)
                    .font(SharpitTypography.system(size: 16, weight: .regular, relativeTo: .callout, digits: true))
                    .foregroundStyle(SharpitColor.slate)
                    .frame(width: 64, alignment: .leading)
                VStack(alignment: .leading, spacing: 2) {
                    Text(step.displayName)
                        .font(SharpitTypography.system(size: 16, weight: step.kind == .interval ? .semibold : .regular, relativeTo: .callout))
                        .foregroundStyle(SharpitColor.foreground)
                    if let target = step.targetText {
                        Text(target)
                            .font(SharpitTypography.system(size: 14, weight: .regular, relativeTo: .footnote, digits: true))
                            .foregroundStyle(SharpitColor.slate)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(SharpitColor.slate)
            }
            .padding(.vertical, 11)
            .contentShape(Rectangle())
        }
        .buttonStyle(.sharpitPressable)
        .overlay(alignment: .bottom) { CliniqueDivider() }
        .accessibilityHint("Modifier l’étape")
    }
}

/// The zone hue a step's dot takes: easy steps the easy zones, an effort the session's intensity.
enum EnduranceStepZone {
    static func color(of kind: EnduranceStepDraft.Kind, intensity: PlannedSessionIntensity?) -> Color {
        switch kind {
        case .warmup: SharpitColor.zone2
        case .recovery, .rest, .cooldown: SharpitColor.zone1
        case .interval: intensity?.zoneColor ?? SharpitColor.zone4
        }
    }
}

extension PlannedSessionIntensity {
    /// The zone an intensity stands for, as a dot beside its name: a hue names a zone, never a control.
    var zoneColor: Color {
        switch self {
        case .recovery: SharpitColor.zone1
        case .endurance: SharpitColor.zone2
        case .tempo: SharpitColor.zone3
        case .threshold: SharpitColor.zone4
        case .vo2max: SharpitColor.zone5
        case .race: SharpitColor.pillarCoach
        }
    }
}

/// One step: its kind, how it ends (a time, a distance, the lap button) and how long, then
/// « Supprimer l’étape ». « OK » writes it back; the page shows it at once.
private struct EnduranceStepSheet: View {
    @State var step: EnduranceStepDraft
    let isNew: Bool
    let onSave: (EnduranceStepDraft) -> Void
    let onDelete: (() -> Void)?
    @Environment(\.dismiss) private var dismiss

    private enum Ending: Hashable { case time, distance, lap }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: SharpitSpacing.lg) {
                    VStack(alignment: .leading, spacing: SharpitSpacing.xs) {
                        SharpitFieldLabel(String(localized: "Type d’étape"))
                        SharpitFlowLayout(spacing: 6) {
                            ForEach(EnduranceStepDraft.Kind.allCases) { kind in
                                SessionEditChip(text: kind.label, style: step.kind == kind ? .on : .value) {
                                    SharpitMotion.run(SharpitMotion.selection) {
                                        if step.kind != kind { step.name = nil }
                                        step.kind = kind
                                    }
                                }
                            }
                        }
                    }
                    VStack(alignment: .leading, spacing: SharpitSpacing.xs) {
                        SharpitFieldLabel(String(localized: "Se termine"))
                        SharpitSegmentedControl(
                            selection: Binding(get: { ending }, set: { setEnding($0) }),
                            options: [
                                .init(value: Ending.time, label: String(localized: "Au temps")),
                                .init(value: Ending.distance, label: String(localized: "À la distance")),
                                .init(value: Ending.lap, label: String(localized: "Au tour")),
                            ]
                        )
                    }
                    if step.length != .lap {
                        HStack(spacing: SharpitSpacing.sm) {
                            Text(step.lengthText)
                                .font(SharpitTypography.system(size: 34, weight: .semibold, relativeTo: .largeTitle, digits: true))
                                .foregroundStyle(SharpitColor.foreground)
                                .contentTransition(.numericText())
                                .frame(maxWidth: .infinity, alignment: .leading)
                            SharpitStepButton(symbol: "minus", label: String(localized: "Moins")) {
                                step.length = EnduranceStepFormat.stepped(step.length, by: -1)
                            }
                            SharpitStepButton(symbol: "plus", label: String(localized: "Plus")) {
                                step.length = EnduranceStepFormat.stepped(step.length, by: 1)
                            }
                        }
                    } else {
                        Text("L’étape dure jusqu’à ce que tu appuies sur Tour sur ta montre.")
                            .font(SharpitTypography.meta)
                            .foregroundStyle(SharpitColor.slate)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    if let target = step.targetText {
                        VStack(alignment: .leading, spacing: 4) {
                            SessionEditLabel("scope", String(localized: "Cible du coach"))
                            Text(target)
                                .font(SharpitTypography.system(size: 16, weight: .semibold, relativeTo: .callout, digits: true))
                                .foregroundStyle(SharpitColor.foreground)
                        }
                    }
                    if let onDelete {
                        Button(role: .destructive) {
                            onDelete()
                            dismiss()
                        } label: {
                            Text("Supprimer l’étape").frame(maxWidth: .infinity)
                        }
                        .buttonStyle(CliniqueButtonStyle(kind: .plain))
                    }
                }
                .padding(SharpitSpacing.pageInset)
            }
            .navigationTitle(isNew ? String(localized: "Nouvelle étape") : step.displayName)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Annuler") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(isNew ? String(localized: "Ajouter") : String(localized: "OK")) {
                        onSave(step)
                        dismiss()
                    }
                }
            }
        }
        .presentationDetents([.medium, .large])
        .sharpitSheet()
    }

    private var ending: Ending {
        switch step.length {
        case .time: .time
        case .distance: .distance
        case .lap: .lap
        }
    }

    private func setEnding(_ ending: Ending) {
        guard ending != self.ending else { return }
        step.length = switch ending {
        case .time: .time(seconds: 300)
        case .distance: .distance(meters: 1000)
        case .lap: .lap
        }
    }
}
