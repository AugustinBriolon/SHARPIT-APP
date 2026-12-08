import SwiftUI

/// The brick's own verdict, under its legs: unrated, the value becomes the invitation to rate.
struct BrickEvaluationTile: View {
    let store: BrickEvaluationStore
    let action: () -> Void

    var body: some View {
        ReadoutTile(caption: String(localized: "Évaluation du brick"), action: action) {
            switch store.phase {
            case .loading:
                ProgressView()
                    .frame(maxWidth: .infinity, alignment: .leading)
            case .unavailable(let message):
                Text(message)
                    .font(SharpitTypography.meta)
                    .foregroundStyle(SharpitColor.slate)
            case .ready where store.isEmpty:
                Label("Évaluer l'enchaînement", systemImage: "plus.circle.fill")
                    .font(SharpitTypography.bodyEmphasis)
                    .foregroundStyle(SharpitColor.primary)
            case .ready:
                HStack(alignment: .firstTextBaseline, spacing: SharpitSpacing.lg) {
                    reading(String(localized: "Effort"), value: store.rpe, outOf: 10)
                    reading(String(localized: "Transitions"), value: store.transitionRating, outOf: 5)
reading(String(localized: "Ressenti"), value: store.feeling?.rawValue, outOf: 5)
                }
            }
        }
        .disabled(store.phase != .ready)
        .accessibilityHint("Ouvre l'évaluation du brick")
    }

    private func reading(_ label: String, value: Int?, outOf: Int) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            ScaleReadout(value: value, outOf: outOf)
            Text(label)
                .font(SharpitTypography.meta)
                .foregroundStyle(SharpitColor.slate)
        }
    }
}

/// The brick's effort on its staircase, the transitions on a short one, the feeling on the five
/// tiles and a note about the chain, as the session's own sheet asks them (`docs/adr/0053`): no
/// buttons, each answer saves and the sheet's toast says so; closing writes the rest.
struct BrickEvaluationSheet: View {
    @Bindable var store: BrickEvaluationStore
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                CliniqueSheetTitle(String(localized: "Comment s'est passé le brick ?"))
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.bottom, 22)
                CliniqueScale(
                    title: String(localized: "Effort global"),
                    values: Array(1...10),
                    selection: store.rpe,
                    word: SessionEffortReadout.word,
                    ends: (String(localized: "Très facile"), String(localized: "Maximal")),
                    hue: CliniqueScaleHue.effort
                ) { store.setRPE($0) }
                CliniqueDivider().padding(.vertical, 18)
                // The brick entire, transitions included — not each sport.
                CliniqueScale(
                    title: String(localized: "Transitions"),
                    values: BrickTransitionRating.allCases.map(\.rawValue),
                    selection: store.transitionRating,
                    word: { BrickTransitionRating(rawValue: $0)?.label },
                    ends: (String(localized: "Ratées"), String(localized: "Fluides")),
                    hue: { CliniqueScaleHue.wellness($0, highIsGood: true) },
                    style: .compact
                ) { store.setTransitionRating($0) }
                CliniqueDivider().padding(.vertical, 18)
                SessionFeelingPicker(selection: store.feeling) { store.setFeeling($0) }
                CliniqueDivider().padding(.vertical, 18)
                notesField
            }
            .padding(.horizontal, 24)
            .padding(.top, 30)
            .padding(.bottom, SharpitSpacing.lg)
            .sharpitSheetPart()
        }
        .scrollDismissesKeyboard(.interactively)
        .scrollBounceBehavior(.basedOnSize)
        .background(SharpitColor.card)
        .cliniqueSheetCross { dismiss() }
        .sharpitSaveToast(store.status)
        .sharpitFittedDetents()
        .sharpitSheet()
        .onDisappear { Task { await store.flush() } }
    }

    private var notesField: some View {
        VStack(alignment: .leading, spacing: SharpitSpacing.sm) {
            SharpitEyebrow(String(localized: "Notes"))
            TextField(
                String(localized: "Jambes en sortie de vélo, ravitaillement, matériel…"),
                text: Binding(get: { store.notes }, set: { store.setNotes($0) }),
                axis: .vertical
            )
            .lineLimit(3...6)
            .font(SharpitTypography.body)
            .padding(SharpitSpacing.sm)
            .sharpitSurface(.panel)
        }
    }
}
