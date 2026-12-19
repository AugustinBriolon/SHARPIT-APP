import SwiftUI

/// Declares or edits a zone on one page (SHARPIT-WEBAPP ADR-213, iOS `docs/adr/0077`): the body
/// fills the sheet, a touch names the place and its side, and the questions rise under it at once —
/// what it is (a pain is chosen ahead), how much from 0 to 10 on the staircase, what still works.
/// The send button says what it will record. Three touches for a pain on the map, where the six
/// pages of the former flow took seven and five slides.
struct SensitiveZoneFormSheet: View {
    @State var draft: SensitiveZoneDraft
    let bodyParts: [String]
    var figure: SensitiveZoneFigure = .male
    let isNew: Bool
    let onSave: (SensitiveZoneDraft) async -> Bool

    @State private var writesOwnPart = false
    @State private var showsDetails = false
    @State private var isSaving = false
    @State private var failed = false
    @Environment(\.dismiss) private var dismiss

    private let grid = Array(repeating: GridItem(.flexible(), spacing: SharpitSpacing.xs), count: 3)

    init(
        draft: SensitiveZoneDraft,
        bodyParts: [String],
        figure: SensitiveZoneFigure = .male,
        isNew: Bool,
        onSave: @escaping (SensitiveZoneDraft) async -> Bool
    ) {
        // A blank report opens with « Douleur » chosen; an edit keeps what was declared.
        _draft = State(initialValue: isNew && draft == SensitiveZoneDraft() ? .newReport() : draft)
        self.bodyParts = bodyParts
        self.figure = figure
        self.isNew = isNew
        self.onSave = onSave
        _writesOwnPart = State(initialValue: draft.bodyPart == nil && !draft.customBodyPart.isEmpty)
        _showsDetails = State(initialValue: !isNew && (!draft.title.isEmpty || !draft.description.isEmpty))
    }

    private var corrective: Bool { SensitiveZoneOptions.isCorrective(draft.category ?? "") }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: SharpitSpacing.lg) {
                    place
                    if draft.region != nil {
                        questions
                            .transition(.opacity.combined(with: .offset(y: 8)))
                    }
                }
                .padding(.horizontal, SharpitSpacing.pageInset)
                .padding(.top, SharpitSpacing.xs)
                .padding(.bottom, SharpitSpacing.lg)
                .animation(SharpitMotion.reveal, value: draft.region != nil)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(SharpitColor.card)
            .safeAreaInset(edge: .bottom, spacing: 0) { sendBar }
            .navigationTitle(isNew ? String(localized: "Signaler une zone") : String(localized: "Modifier la zone"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annuler") { dismiss() }
                }
            }
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .sharpitSheet()
    }

    // MARK: Where

    private var offListParts: [String] {
        bodyParts.filter { !SensitiveZoneBody.mappedParts.contains($0) }
    }

    private var place: some View {
        VStack(alignment: .leading, spacing: SharpitSpacing.sm) {
            if bodyParts.contains(where: SensitiveZoneBody.mappedParts.contains) {
                SensitiveZoneBodyPicker(
                    offered: bodyParts,
                    figure: figure,
                    part: Binding(
                        get: { writesOwnPart ? nil : draft.bodyPart },
                        set: { draft.bodyPart = $0 }
                    ),
                    side: $draft.side,
                    onPick: { writesOwnPart = false },
                    height: draft.region == nil ? 440 : 260
                )
            }
            LazyVGrid(columns: grid, spacing: SharpitSpacing.xs) {
                ForEach(offListParts, id: \.self) { part in
                    OnboardingChoiceChip(title: part, isSelected: draft.bodyPart == part && !writesOwnPart) {
                        SharpitMotion.run(SharpitMotion.selection) {
                            writesOwnPart = false
                            draft.bodyPart = part
                            draft.side = "NA"
                        }
                    }
                }
                OnboardingChoiceChip(title: String(localized: "Autre…"), isSelected: writesOwnPart) {
                    SharpitMotion.run(SharpitMotion.selection) {
                        writesOwnPart = true
                        draft.bodyPart = nil
                    }
                }
            }
            if writesOwnPart {
                TextField("Ex. : plexus", text: $draft.customBodyPart)
                    .font(SharpitTypography.body)
                    .sharpitFieldWell()
                Text("Une zone hors liste reste suivie, mais le plan ne peut pas vérifier qu'il l'épargne.")
                    .font(SharpitTypography.meta)
                    .foregroundStyle(SharpitColor.slate)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    // MARK: What, how much, what still works

    private var questions: some View {
        VStack(alignment: .leading, spacing: SharpitSpacing.lg) {
            question(String(localized: "Qu'est-ce que c'est ?")) {
                ZoneChipRow(
                    options: SensitiveZoneOptions.categories.map { ($0.value, $0.label, SensitiveZoneOptions.categorySymbol($0.value)) },
                    selection: $draft.category
                )
            }
            if draft.asksForSide {
                question(String(localized: "Quel côté ?")) {
                    ZoneChipRow(
                        options: SensitiveZoneOptions.sides.filter { $0.value != "NA" }.map { ($0.value, $0.label, nil) },
                        selection: Binding(get: { draft.side == "NA" ? nil : draft.side }, set: { draft.side = $0 ?? "NA" })
                    )
                }
            }
            CliniqueScale(
                title: corrective ? String(localized: "Gêne") : String(localized: "Douleur"),
                values: Array(0...10),
                selection: draft.severity,
                word: ZoneSeverityTint.caption,
                ends: (String(localized: "Aucune"), String(localized: "Insupportable")),
                hue: CliniqueScaleHue.pain
            ) { draft.severity = $0 }
            if let severity = draft.severity {
                Text(severity <= SensitiveZoneOptions.painThreshold
                     ? String(localized: "Jusqu'à 5, le coach garde de la charge en surveillant.")
                     : String(localized: "Au-delà de 5, le coach allège les séances qui la sollicitent."))
                    .font(SharpitTypography.meta)
                    .foregroundStyle(SharpitColor.slate)
                    .fixedSize(horizontal: false, vertical: true)
                    .contentTransition(.opacity)
            }
            question(String(localized: "Ce que tu peux encore faire")) {
                ZoneChipRow(
                    options: ZoneImpact.all.map { ($0.value, $0.label, $0.symbol) },
                    selection: $draft.functionalImpact,
                    allowsDeselection: true
                )
            }
            details
        }
    }

    private func question<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: SharpitSpacing.xs) {
            Text(title)
                .font(SharpitTypography.system(size: 16, weight: .semibold, relativeTo: .body))
                .foregroundStyle(SharpitColor.foreground)
                .accessibilityAddTraits(.isHeader)
            content()
        }
    }

    /// The name, the notes and the plan switch: rarely changed, so folded.
    private var details: some View {
        VStack(alignment: .leading, spacing: SharpitSpacing.sm) {
            Button {
                SharpitMotion.run(SharpitMotion.reveal) { showsDetails.toggle() }
            } label: {
                HStack {
                    Text("Nom, notes, prise en compte")
                        .font(SharpitTypography.bodyEmphasis)
                        .foregroundStyle(SharpitColor.foreground)
                    Spacer()
                    Image(systemName: "chevron.down")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(SharpitColor.slate)
                        .rotationEffect(.degrees(showsDetails ? 180 : 0))
                        .accessibilityHidden(true)
                }
                .frame(minHeight: SharpitSpacing.minimumTouchTarget)
                .contentShape(.rect)
            }
            .buttonStyle(.sharpitPressable)
            .accessibilityValue(showsDetails ? String(localized: "ouvert") : String(localized: "fermé"))
            if showsDetails {
                VStack(alignment: .leading, spacing: SharpitSpacing.md) {
                    SharpitFormField(
                        String(localized: "Nom (facultatif)"),
                        placeholder: draft.resolvedTitle,
                        text: $draft.title
                    )
                    VStack(alignment: .leading, spacing: SharpitSpacing.xs) {
                        SharpitFieldLabel(String(localized: "Notes (facultatif)"))
                        TextField("Quand ça apparaît, ce qui soulage…", text: $draft.description, axis: .vertical)
                            .font(SharpitTypography.body)
                            .lineLimit(2...4)
                            .sharpitFieldWell()
                    }
                    Toggle(isOn: $draft.affectsTraining) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Prise en compte dans le plan")
                                .font(SharpitTypography.bodyEmphasis)
                            Text("Le coach adapte les séances à cette zone.")
                                .font(SharpitTypography.meta)
                                .foregroundStyle(SharpitColor.slate)
                        }
                    }
                }
                .transition(.opacity)
            }
        }
    }

    // MARK: Send

    private var sendBar: some View {
        SharpitBareActions {
            if failed {
                Text("L'enregistrement a échoué. Réessaie.")
                    .font(SharpitTypography.meta)
                    .foregroundStyle(SharpitColor.signalRisk)
            } else if let gap = draft.gaps.first, draft.region != nil {
                Text(gap.prompt)
                    .font(SharpitTypography.meta)
                    .foregroundStyle(SharpitColor.slate)
                    .contentTransition(.opacity)
            }
            Button(action: save) {
                HStack(spacing: SharpitSpacing.xs) {
                    if isSaving { ProgressView().tint(SharpitColor.primaryForeground) }
                    Text(sendTitle)
                        .font(SharpitTypography.bodyEmphasis)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .contentTransition(.numericText())
                }
                .frame(maxWidth: .infinity, minHeight: 30)
            }
            .sharpitGlassButton(prominent: true)
            .tint(SharpitColor.primary)
            .disabled(!draft.isComplete || isSaving)
            .animation(SharpitMotion.selection, value: sendTitle)
        }
        .padding(.top, SharpitSpacing.xs)
    }

    private var sendTitle: String {
        let verb = isNew ? String(localized: "Signaler") : String(localized: "Enregistrer")
        guard draft.isComplete, let line = draft.reportLine else { return verb }
        return "\(verb) · \(line)"
    }

    private func save() {
        guard !isSaving, draft.isComplete else { return }
        isSaving = true
        failed = false
        Task {
            let saved = await onSave(draft)
            isSaving = false
            if saved { dismiss() } else { failed = true }
        }
    }
}

/// One answer among a few, as chips on a glass track that scrolls sideways: the chosen one ink.
/// A row, not a page per question, so the whole report reads on one screen.
struct ZoneChipRow: View {
    let options: [(value: String, label: String, symbol: String?)]
    @Binding var selection: String?
    var allowsDeselection = false

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 4) {
                ForEach(options, id: \.value) { option in
                    let isSelected = selection == option.value
                    Button {
                        SharpitMotion.run(SharpitMotion.selection) {
                            selection = allowsDeselection && isSelected ? nil : option.value
                        }
                    } label: {
                        HStack(spacing: 6) {
                            if let symbol = option.symbol {
                                Image(systemName: symbol)
                                    .font(.system(size: 13, weight: .semibold))
                                    .accessibilityHidden(true)
                            }
                            Text(option.label)
                                .font(SharpitTypography.meta.weight(.semibold))
                                .lineLimit(1)
                        }
                        .foregroundStyle(isSelected ? SharpitColor.primaryForeground : SharpitColor.foreground)
                        .padding(.horizontal, SharpitSpacing.sm)
                        .frame(minHeight: 40)
                        .background {
                            if isSelected { Capsule().fill(SharpitColor.foreground) }
                        }
                        .contentShape(Capsule())
                    }
                    .buttonStyle(.sharpitPressable)
                    .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
                }
            }
            .padding(4)
            .sharpitGlassTrack(in: Capsule())
        }
        .scrollIndicators(.hidden)
        .scrollClipDisabled()
    }
}

/// A follow-up after a session (or from Santé): how much it hurts, what still works, a word.
/// Opens as a medium drawer — one question, one reading — not a full-page form.
struct ZoneCheckinSheet: View {
    let zone: V1SensitiveZone
    /// Asked above the scales when the check-in follows a session.
    var prompt: String? = nil
    let onSave: (ZoneCheckinDraft) async -> Bool

    @State private var draft = ZoneCheckinDraft()
    @State private var isSaving = false
    @State private var failed = false
    @State private var showsSeal = false
    @Environment(\.dismiss) private var dismiss

    private var isCorrective: Bool { SensitiveZoneOptions.isCorrective(zone.category) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                header
                    .padding(.bottom, 24)
                CliniqueScale(
                    title: isCorrective ? String(localized: "Gêne") : String(localized: "Douleur"),
                    values: Array(0...10),
                    selection: draft.severity,
                    word: ZoneSeverityTint.caption,
                    ends: (String(localized: "Aucune"), String(localized: "Insupportable")),
                    hue: CliniqueScaleHue.pain
                ) { draft.severity = $0 }
                CliniqueDivider().padding(.vertical, 18)
                impactBlock
                CliniqueDivider().padding(.vertical, 18)
                commentBlock
                if failed {
                    Text("L'enregistrement a échoué. Réessaie.")
                        .font(SharpitTypography.meta)
                        .foregroundStyle(SharpitColor.statusAlertForeground)
                        .padding(.top, 12)
                }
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
        .sharpitDoneSeal(showsSeal)
        .safeAreaInset(edge: .bottom, spacing: 0) { saveBar.sharpitSheetPart() }
        .sharpitFittedDetents()
        .presentationDragIndicator(.visible)
        .sharpitSheet()
    }

    /// The question first — what the sheet is for — then which zone it is about.
    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            CliniqueSheetTitle(prompt ?? (isCorrective ? String(localized: "Comment ça va aujourd'hui ?") : String(localized: "Comment va la douleur ?")))
                .fixedSize(horizontal: false, vertical: true)
            Text(prompt == nil ? "\(zone.title) · \(zone.place)" : zone.place)
                .font(SharpitTypography.system(size: 15, weight: .regular, relativeTo: .subheadline))
                .foregroundStyle(SharpitColor.slate)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// What the athlete could do, one answer of a short list: lines, the chosen one checked.
    private var impactBlock: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Ce que tu as pu faire")
                .font(SharpitTypography.system(size: 16, weight: .semibold, relativeTo: .body))
                .foregroundStyle(SharpitColor.foreground)
                .accessibilityAddTraits(.isHeader)
            ForEach(Array(SensitiveZoneOptions.impacts.enumerated()), id: \.element.id) { index, option in
                let isSelected = draft.functionalImpact == option.value
                if index > 0 { CliniqueDivider() }
                Button {
                    SharpitMotion.run(SharpitMotion.selection) {
                        draft.functionalImpact = isSelected ? nil : option.value
                    }
                } label: {
                    HStack(spacing: SharpitSpacing.sm) {
                        Text(option.label)
                            .font(SharpitTypography.system(size: 16, weight: isSelected ? .semibold : .regular, relativeTo: .callout))
                            .foregroundStyle(SharpitColor.foreground)
                            .multilineTextAlignment(.leading)
                        Spacer(minLength: 0)
                        // A round tick, ink when chosen: the same mark a selected list row carries.
                        ZStack {
                            Circle().strokeBorder(SharpitColor.divider, lineWidth: 1.5)
                            if isSelected {
                                Circle().fill(SharpitColor.foreground)
                                Image(systemName: "checkmark")
                                    .font(.system(size: 11, weight: .bold))
                                    .foregroundStyle(SharpitColor.primaryForeground)
                            }
                        }
                        .frame(width: 24, height: 24)
                        .accessibilityHidden(true)
                    }
                    .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
                    .contentShape(.rect)
                }
                .buttonStyle(.sharpitPressable)
                .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
            }
        }
    }

    private var commentBlock: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Un mot pour le coach")
                .font(SharpitTypography.system(size: 14, weight: .regular, relativeTo: .footnote))
                .foregroundStyle(SharpitColor.slate)
            TextField("Après la séance, au réveil…", text: $draft.comment, axis: .vertical)
                .lineLimit(2...4)
                .font(SharpitTypography.system(size: 16, weight: .regular, relativeTo: .callout))
                .padding(16)
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(SharpitColor.divider, lineWidth: 1))
        }
    }

    private var saveBar: some View {
        Group {
            Button {
                guard !isSaving else { return }
                isSaving = true
                Task {
                    let saved = await onSave(draft)
                    isSaving = false
                    guard saved else { failed = true; return }
                    showsSeal = true
                    try? await Task.sleep(for: SharpitWinTiming.seal)
                    dismiss()
                }
            } label: {
                HStack {
                    if isSaving { ProgressView().tint(SharpitColor.primaryForeground) }
                    Text(isSaving ? String(localized: "Enregistrement…") : String(localized: "Enregistrer"))
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(CliniqueButtonStyle(kind: .primary, isLarge: true))
            .disabled(!draft.isComplete || isSaving)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, SharpitSpacing.xs)
    }
}

/// 0 to 10 in two comfortable rows — a pain is reported, not measured. Unanswered until touched.
/// Also the onboarding's pain question.
struct ZoneSeverityScale: View {
    @Binding var severity: Int?

    var body: some View {
        VStack(alignment: .leading, spacing: SharpitSpacing.xs) {
            severityRow(0...5)
            severityRow(6...10)
            HStack {
                Text("Aucune")
                Spacer()
                Text("Insupportable")
            }
            .font(SharpitTypography.meta)
            .foregroundStyle(SharpitColor.slate)
        }
    }

    private func severityRow(_ values: ClosedRange<Int>) -> some View {
        HStack(spacing: SharpitSpacing.xs) {
            ForEach(Array(values), id: \.self) { value in
                let isSelected = severity == value
                Button {
                    SharpitMotion.run(SharpitMotion.selection) { severity = value }
                } label: {
                    Text("\(value)")
                        .font(SharpitTypography.data)
                        .monospacedDigit()
                        .foregroundStyle(SharpitColor.foreground)
                        .frame(maxWidth: .infinity)
                        .frame(height: 48)
                        // A hairline tile, lined in ink once chosen; the level's hue stays a mark under the figure.
                        .overlay(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .strokeBorder(isSelected ? SharpitColor.foreground : SharpitColor.outline, lineWidth: isSelected ? 2 : 1)
                        )
                        .overlay(alignment: .bottom) {
                            if isSelected {
                                Capsule().fill(ZoneSeverityTint.color(value)).frame(width: 16, height: 3).padding(.bottom, 6)
                            }
                        }
                        .contentShape(.rect)
                }
                .buttonStyle(.sharpitPressable)
                .accessibilityLabel("\(value) sur 10")
                .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
            }
        }
    }
}

