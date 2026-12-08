import SwiftUI

/// Résumé half-sheet: « Comment tu te sens ce matin ? »
///
/// One answer is enough: five named steps (`RessentiStepPicker`), the chosen one ink. Energy,
/// body and stress, and a note for the coach, wait under « Ajouter un détail », each on one
/// short staircase (`WellnessDimensionRow`); the sheet opens at the height of what it asks and
/// grows when they unfold (`docs/adr/0053`).
///
/// « Enregistrer » is optimistic: the sheet closes at once; the host clears the
/// morning-feel badge. Server confirmation finalises; a refusal reopens with the
/// draft and `RessentiDuJourStore.saveFailureMessage`.
struct RessentiDuJourSheet: View {
    @State private var store: RessentiDuJourStore

    /// Fired on tap — host closes the sheet and clears the badge before the network returns.
    let onOptimisticClose: () -> Void
    /// Fired only after the server confirms.
    let onSaved: (V1WellnessVerdictSummary?) -> Void
    /// Fired when the write fails for good — host restores badge and reopens.
    let onSaveFailed: () -> Void
    let onDismissLater: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var showsSeal = false
    /// Set once « Enregistrer » starts the save: a close after it is not a « not today ».
    @State private var isSaving = false
    @Environment(SharpitToastCenter.self) private var toastCenter: SharpitToastCenter?

    init(
        client: any WellnessServing,
        tokenProvider: @escaping () async throws -> String,
        athleteId: String,
        trainingDayId: String = TrainingDayId.today(),
        local: WellnessCheckInLocalStore = .shared,
        initialFailureMessage: String? = nil,
        onOptimisticClose: @escaping () -> Void = {},
        onSaved: @escaping (V1WellnessVerdictSummary?) -> Void,
        onSaveFailed: @escaping () -> Void = {},
        onDismissLater: @escaping () -> Void = {}
    ) {
        _store = State(
            initialValue: RessentiDuJourStore(
                client: client,
                tokenProvider: tokenProvider,
                athleteId: athleteId,
                trainingDayId: trainingDayId,
                local: local,
                initialFailureMessage: initialFailureMessage
            )
        )
        self.onOptimisticClose = onOptimisticClose
        self.onSaved = onSaved
        self.onSaveFailed = onSaveFailed
        self.onDismissLater = onDismissLater
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                header

                RessentiStepPicker(
                    steps: SessionFeeling.allCases.map { ($0.rawValue, $0.storedValue, $0.emoji) },
                    selection: store.feeling?.rawValue
                ) { raw in
                    store.feeling = SessionFeeling(rawValue: raw)
                    store.persistDraft()
                }

                details

                if case .failed(let message) = store.phase {
                    Text(message)
                        .font(SharpitTypography.meta)
                        .foregroundStyle(SharpitColor.signalCaution)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.horizontal, 24)
            .padding(.top, 36)
            .padding(.bottom, SharpitSpacing.lg)
            .sharpitSheetPart()
        }
        .scrollBounceBehavior(.basedOnSize)
        .background(SharpitColor.card)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            saveBar.sharpitSheetPart()
        }
        .sharpitFittedDetents()
        .presentationDragIndicator(.visible)
        .sharpitDoneSeal(showsSeal)
        .sharpitSheet()
        // A swipe down is « not today » (the athlete's call, 2026-12-08: « Plus tard » is gone):
        // the draft is kept and the sheet does not open on its own again today.
        .onDisappear {
            guard !isSaving else { return }
            store.dismissForLater()
            onDismissLater()
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Ton ressenti ce matin")
                .font(SharpitTypography.system(size: 26, weight: .semibold, relativeTo: .title))
                .tracking(-0.4)
                .foregroundStyle(SharpitColor.foreground)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            Text("Ta réponse ajuste la séance du jour.")
                .font(SharpitTypography.system(size: 16, weight: .regular, relativeTo: .callout))
                .foregroundStyle(SharpitColor.slate)
        }
    }

    /// Energy, body and stress, then the note: one tap away, never in the way of the answer.
    private var details: some View {
        VStack(alignment: .leading, spacing: 0) {
            CliniqueDivider()
            Button {
                withAnimation(SharpitMotion.reveal) { store.detailsExpanded.toggle() }
                store.persistDraft()
            } label: {
                HStack(spacing: SharpitSpacing.sm) {
                    Text("Ajouter un détail")
                        .font(SharpitTypography.system(size: 17, weight: .semibold, relativeTo: .body))
                        .foregroundStyle(SharpitColor.foreground)
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.down")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(SharpitColor.slate)
                        .rotationEffect(.degrees(store.detailsExpanded ? 180 : 0))
                }
                .padding(.vertical, 18)
                .contentShape(.rect)
            }
            .buttonStyle(.sharpitPressable)
            .accessibilityValue(store.detailsExpanded ? String(localized: "Ouvert") : String(localized: "Fermé"))
            .accessibilityHint("Énergie, corps, stress, un mot pour le coach")

            if store.detailsExpanded {
                // Each detail on a short staircase, the whole row under the finger.
                VStack(alignment: .leading, spacing: 14) {
                    ForEach([WellnessDimension.energy, .soreness, .stress], id: \.self) { dimension in
                        WellnessDimensionRow(dimension: dimension, selected: binding(for: dimension)) { score in
                            set(score, for: dimension)
                            store.persistDraft()
                        }
                    }
                }
                .padding(.top, 4)
                .padding(.bottom, 20)
                CliniqueDivider()

                VStack(alignment: .leading, spacing: 8) {
                    Text("Un mot pour le coach")
                        .font(SharpitTypography.system(size: 14, weight: .regular, relativeTo: .footnote))
                        .foregroundStyle(SharpitColor.slate)
                    TextField("Ta nuit, une sensation particulière…", text: $store.notes, axis: .vertical)
                        .lineLimit(2...4)
                        .font(SharpitTypography.system(size: 16, weight: .regular, relativeTo: .callout))
                        .padding(16)
                        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(SharpitColor.divider, lineWidth: 1))
                        .onChange(of: store.notes) { _, _ in store.persistDraft() }
                }
                .padding(.top, 16)
            }
        }
    }

    private func binding(for dimension: WellnessDimension) -> WellnessScore? {
        switch dimension {
        case .mood: nil
        case .energy: store.energy
        case .soreness: store.soreness
        case .stress: store.stress
        }
    }

    private func set(_ score: WellnessScore, for dimension: WellnessDimension) {
        switch dimension {
        case .mood: break
        case .energy: store.energy = score
        case .soreness: store.soreness = score
        case .stress: store.stress = score
        }
    }

    /// One action, so no bar behind it (`SharpitBareActions`); closing is the swipe down.
    private var saveBar: some View {
        SharpitBareActions {
            Button(action: save) {
                Group {
                    if store.phase == .submitting {
                        ProgressView().tint(SharpitColor.primaryForeground)
                    } else {
                        Text("Enregistrer")
                    }
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(CliniqueButtonStyle(kind: .primary, isLarge: true))
            .disabled(!store.canSubmit)
            .accessibilityHint(store.canSubmit ? String(localized: "Enregistre ton ressenti du matin") : String(localized: "Choisis d'abord comment tu te sens"))
        }
    }

    /// Closes at once; the write continues behind. Input stays in the protected draft file.
    private func save() {
        let started = store.submitOptimistic(
            onConfirmed: { verdict in
                onSaved(verdict)
                toastCenter?.show(
                    String(localized: "Ressenti noté"),
                    symbol: "checkmark.circle.fill",
                    tone: .success,
                    autoDismissAfter: 2.5
                )
            },
            onFailed: {
                onSaveFailed()
            }
        )
        guard started else { return }
        isSaving = true
        showsSeal = true
        Task {
            try? await Task.sleep(for: SharpitWinTiming.seal)
            onOptimisticClose()
            dismiss()
        }
    }
}

/// Five named steps in a row: the step's face, its word under it (`docs/adr/0044`). The chosen one
/// takes an ink border on the grey tile and its face grows a touch; the others are bordered tiles.
/// No hue per step — a feeling is not a warning. Asked the same way wherever a feeling is asked
/// (`docs/adr/0053`): the morning, a session, a brick, a guided strength session.
struct RessentiStepPicker: View {
    let steps: [(value: Int, label: String, emoji: String)]
    let selection: Int?
    let onPick: (Int) -> Void

    var body: some View {
        HStack(spacing: 8) {
            ForEach(steps, id: \.value) { step in
                let isOn = step.value == selection
                let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
                Button {
                    withAnimation(SharpitMotion.selection) { onPick(step.value) }
                } label: {
                    VStack(spacing: 6) {
                        SharpitEmoji(step.emoji, size: 26)
                            .frame(height: 28)
                            .scaleEffect(isOn ? 1.18 : 1)
                            .animation(SharpitMotion.gated(.spring(duration: 0.3, bounce: 0.25)), value: isOn)
                        Text(step.label)
                            .font(SharpitTypography.system(size: 12, weight: .semibold, relativeTo: .caption))
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                    }
                    .foregroundStyle(SharpitColor.foreground)
                    .frame(maxWidth: .infinity, minHeight: 72)
                    .padding(.horizontal, 4)
                    .background(isOn ? SharpitColor.tile : .clear, in: shape)
                    .overlay(shape.strokeBorder(isOn ? SharpitColor.foreground : SharpitColor.outline, lineWidth: isOn ? 2 : 1))
                    .contentShape(.rect)
                }
                .buttonStyle(.sharpitPressable)
                .accessibilityLabel("\(step.value), \(step.label)")
                .accessibilityAddTraits(isOn ? [.isSelected] : [])
            }
        }
    }
}
