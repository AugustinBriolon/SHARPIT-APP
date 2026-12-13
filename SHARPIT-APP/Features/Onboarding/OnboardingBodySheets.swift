import SwiftUI

// MARK: - Zone sheet

/// A zone in one tap, sharpened later (`docs/adr/0064`). First time: the place, its side —
/// already answered by the finger — and three tiles; a tile adds the zone and closes. Opened
/// again from its chip: the same tiles, then for a pain or an injury in progress how much it
/// hurts, since when and what it still allows, with « Retirer ».
struct OnboardingZoneSheet: View {
    @State var draft: OnboardingInjuryDraft
    let isDeclared: Bool
    let onSave: (OnboardingInjuryDraft) -> Void
    let onRemove: () -> Void

    @Environment(\.dismiss) private var dismiss

    private var place: String {
        SensitiveZoneBody.caption(part: draft.bodyPart, side: draft.side?.rawValue ?? "NA") ?? draft.bodyPart
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: SharpitSpacing.lg) {
                header
                if draft.asksForSide {
                    SharpitSegmentedChoice(
                        options: OnboardingInjuryDraft.Side.allCases,
                        label: \.label,
                        selection: $draft.side
                    )
                }
                kindTiles
                if isDeclared, draft.asksForState {
                    state.transition(.opacity.combined(with: .offset(y: SharpitMotion.reduceMotion ? 0 : 8)))
                }
            }
            .padding(.horizontal, SharpitSpacing.pageInset)
            .padding(.top, SharpitSpacing.lg)
            .padding(.bottom, SharpitSpacing.md)
            .sharpitSheetPart()
        }
        .scrollBounceBehavior(.basedOnSize)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if isDeclared { saveBar.sharpitSheetPart() }
        }
        .onChange(of: draft.side) { addIfNew() }
        .sharpitFittedDetents()
        .presentationDragIndicator(.visible)
    }

    /// A new zone needs nothing more than its kind (and a paired part's side): it is added on
    /// the tap, once the tile has shown the choice.
    private func addIfNew() {
        guard !isDeclared, draft.isComplete else { return }
        let added = draft
        Task {
            try? await Task.sleep(for: .milliseconds(180))
            onSave(added)
            dismiss()
        }
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(place)
                .font(SharpitTypography.sectionTitle)
                .tracking(SharpitTypography.sectionTitleTracking)
                .foregroundStyle(SharpitColor.foreground)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: SharpitSpacing.sm)
            if isDeclared {
                Button(String(localized: "Retirer"), role: .destructive) {
                    onRemove()
                    dismiss()
                }
                .font(SharpitTypography.bodyEmphasis)
                .frame(minHeight: SharpitSpacing.minimumTouchTarget)
            }
        }
    }

    private var kindTiles: some View {
        HStack(spacing: SharpitSpacing.xs) {
            ForEach(OnboardingInjuryDraft.Kind.allCases) { kind in
                ZoneChoiceTile(symbol: kind.symbolName, title: kind.shortLabel, isSelected: draft.kind == kind, isCompact: true) {
                    SharpitMotion.run(SharpitMotion.reveal) { draft.kind = kind }
                    addIfNew()
                }
            }
        }
    }

    /// What a pain or an injury in progress adds: none of it holds « Ajouter ».
    private var state: some View {
        VStack(alignment: .leading, spacing: SharpitSpacing.lg) {
            CliniqueScale(
                title: String(localized: "Douleur"),
                values: Array(0...10),
                selection: draft.pain,
                word: ZoneSeverityTint.caption,
                ends: (String(localized: "Aucune"), String(localized: "Insupportable")),
                hue: CliniqueScaleHue.pain,
                style: .compact
            ) { draft.pain = $0 }
            section(String(localized: "Depuis quand")) {
                SharpitFlowLayout(spacing: SharpitSpacing.xs) {
                    ForEach(OnboardingInjuryDraft.Onset.allCases) { onset in
                        OnboardingPickChip(title: onset.label, isSelected: draft.onset == onset) {
                            draft.onset = draft.onset == onset ? nil : onset
                        }
                    }
                }
            }
            section(String(localized: "Ce que tu peux encore faire")) {
                SharpitFlowLayout(spacing: SharpitSpacing.xs) {
                    ForEach(ZoneImpact.all) { impact in
                        OnboardingPickChip(title: impact.label, isSelected: draft.impact == impact.value) {
                            draft.impact = draft.impact == impact.value ? nil : impact.value
                        }
                    }
                }
            }
            if draft.warrantsCare {
                Label(
                    String(localized: "Si ça ne s'améliore pas en quelques jours, consulte un professionnel de santé."),
                    systemImage: "stethoscope"
                )
                .font(SharpitTypography.meta)
                .foregroundStyle(SharpitColor.signalCaution)
                .fixedSize(horizontal: false, vertical: true)
                .transition(.opacity)
            }
        }
        .animation(SharpitMotion.selection, value: draft)
    }

    private func section(_ title: String, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: SharpitSpacing.sm) {
            SharpitFieldLabel(title)
            content()
        }
    }

    private var saveBar: some View {
        Button {
            onSave(draft)
            dismiss()
        } label: {
            Text(String(localized: "Enregistrer"))
                .font(SharpitTypography.bodyEmphasis)
                .foregroundStyle(SharpitColor.primaryForeground)
                .frame(maxWidth: .infinity)
        }
        .sharpitGlassButton(prominent: true)
        .tint(SharpitColor.primary)
        .disabled(!draft.isComplete)
        .padding(.horizontal, SharpitSpacing.pageInset)
        .padding(.vertical, SharpitSpacing.sm)
    }
}

/// What the athlete can still do, as a ladder from « all of it » to « nothing ».
struct ZoneImpact: Identifiable, Hashable {
    let value: String
    let label: String
    let detail: String
    let symbol: String

    var id: String { value }

    static let all = [
        ZoneImpact(value: "NONE", label: String(localized: "Aucune gêne"), detail: String(localized: "Tu fais tout comme d'habitude."), symbol: "figure.run"),
        ZoneImpact(value: "MILD", label: String(localized: "Gêne légère"), detail: String(localized: "Tu la sens, sans changer ta séance."), symbol: "figure.walk"),
        ZoneImpact(value: "MODERATE", label: String(localized: "Gêne modérée"), detail: String(localized: "Tu adaptes certaines séances."), symbol: "figure.cooldown"),
        ZoneImpact(value: "LIMITING", label: String(localized: "Limite l'entraînement"), detail: String(localized: "Tu réduis ou coupes des séances."), symbol: "figure.stand"),
        ZoneImpact(value: "STOPPED", label: String(localized: "Empêche de s'entraîner"), detail: String(localized: "Tu ne peux pas t'entraîner."), symbol: "bed.double"),
    ]
}

/// A large square choice: symbol over its word, filled when chosen.
struct ZoneChoiceTile: View {
    let symbol: String
    let title: String
    let isSelected: Bool
    /// Three across with two-word titles: smaller type, two lines.
    var isCompact = false
    let onSelect: () -> Void

    var body: some View {
        Button(action: onSelect) {
            VStack(spacing: SharpitSpacing.sm) {
                Image(systemName: symbol)
                    .font(.system(size: 26, weight: .semibold))
                Text(title)
                    .font(isCompact ? SharpitTypography.meta.weight(.semibold) : SharpitTypography.bodyEmphasis)
                    .multilineTextAlignment(.center)
                    .lineLimit(isCompact ? 2 : 1)
            }
            .foregroundStyle(isSelected ? SharpitColor.primaryForeground : SharpitColor.foreground)
            .padding(.horizontal, isCompact ? SharpitSpacing.xs : 0)
            .frame(maxWidth: .infinity, minHeight: 112)
            .background(
                RoundedRectangle(cornerRadius: SharpitRadius.panel, style: .continuous)
                    .fill(isSelected ? SharpitColor.primary : SharpitColor.tile)
            )
            .contentShape(.rect)
        }
        .buttonStyle(.sharpitPressable)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }
}

/// One rung of the impact ladder: its figure, its words, a bar that grows with the limit.
struct ZoneLadderRow: View {
    let impact: ZoneImpact
    let isSelected: Bool
    let onSelect: () -> Void

    private var rung: Int { ZoneImpact.all.firstIndex(of: impact) ?? 0 }

    var body: some View {
        Button(action: onSelect) {
            HStack(spacing: SharpitSpacing.sm) {
                SharpitIconTile(symbol: impact.symbol, size: 40)
                VStack(alignment: .leading, spacing: 2) {
                    Text(impact.label)
                        .font(SharpitTypography.bodyEmphasis)
                        .foregroundStyle(SharpitColor.foreground)
                    Text(impact.detail)
                        .font(SharpitTypography.meta)
                        .foregroundStyle(SharpitColor.slate)
                }
                Spacer(minLength: SharpitSpacing.xs)
                // The rung's weight: one to five bars, the limit read at a glance.
                HStack(alignment: .bottom, spacing: 2) {
                    ForEach(0..<5, id: \.self) { bar in
                        Capsule()
                            .fill(bar <= rung ? SharpitColor.foreground.opacity(0.75) : SharpitColor.divider)
                            .frame(width: 3, height: 6 + CGFloat(bar) * 3)
                    }
                }
                .accessibilityHidden(true)
            }
            .padding(SharpitSpacing.sm)
            .background(
                RoundedRectangle(cornerRadius: SharpitRadius.panel, style: .continuous)
                    .fill(SharpitColor.tile)
            )
            .overlay(
                RoundedRectangle(cornerRadius: SharpitRadius.panel, style: .continuous)
                    .strokeBorder(SharpitColor.primary, lineWidth: isSelected ? 2 : 0)
            )
            .contentShape(.rect)
        }
        .buttonStyle(.sharpitPressable)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }
}

// MARK: - Notch track

/// A track of stops the finger drags along or taps: the knob settles on each stop with a notch
/// under the finger, the fill takes the stop's tint, an optional marker stands taller at a
/// threshold. Unanswered until touched. VoiceOver adjusts it a stop at a time.
struct NotchTrack: View {
    let stops: Int
    @Binding var value: Int?
    var marker: Int?
    let tint: (Int) -> Color
    var stopLabels: [String] = []
    let accessibilityLabel: String
    let valueLabel: (Int) -> String
    /// Called when the finger lifts on a stop — a question may move on.
    var onRelease: (() -> Void)?

    @State private var isDragging = false

    private let knob: CGFloat = 30
    private let trackHeight: CGFloat = 8

    var body: some View {
        VStack(spacing: SharpitSpacing.xs) {
            GeometryReader { geo in
                let width = geo.size.width - knob
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(SharpitColor.tile)
                        .frame(height: trackHeight)
                        .padding(.horizontal, knob / 2)
                    if let value {
                        Capsule()
                            .fill(tint(value))
                            .frame(width: max(x(value, width), trackHeight), height: trackHeight)
                            .offset(x: knob / 2)
                    }
                    ForEach(0..<stops, id: \.self) { stop in
                        Capsule()
                            .fill(stop == marker ? SharpitColor.foreground.opacity(0.55) : SharpitColor.slate.opacity(0.35))
                            .frame(width: 2, height: stop == marker ? 22 : 10)
                            .offset(x: knob / 2 + x(stop, width) - 1)
                    }
                    if let value {
                        Circle()
                            .fill(SharpitColor.card)
                            .overlay(Circle().strokeBorder(tint(value), lineWidth: 3))
                            .frame(width: knob, height: knob)
                            .scaleEffect(isDragging ? 1.15 : 1)
                            .sharpitShadow(.panel)
                            .offset(x: x(value, width))
                    }
                }
                .frame(height: 44)
                .contentShape(.rect)
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { drag in
                            if !isDragging {
                                SharpitHaptics.prepare()
                                SharpitMotion.run(SharpitMotion.selection) { isDragging = true }
                            }
                            let stop = Int(((drag.location.x - knob / 2) / max(width, 1) * CGFloat(stops - 1)).rounded())
                            let clamped = min(max(stop, 0), stops - 1)
                            guard clamped != value else { return }
                            SharpitHaptics.play(.notch(major: clamped == marker))
                            SharpitMotion.run(SharpitMotion.selection) { value = clamped }
                        }
                        .onEnded { _ in
                            SharpitMotion.run(SharpitMotion.selection) { isDragging = false }
                            onRelease?()
                        }
                )
            }
            .frame(height: 44)

            if !stopLabels.isEmpty {
                GeometryReader { geo in
                    let width = geo.size.width - knob
                    ZStack(alignment: .topLeading) {
                        ForEach(Array(stopLabels.enumerated()), id: \.offset) { stop, label in
                            Text(label)
                                .font(SharpitTypography.meta)
                                .foregroundStyle(stop == value ? SharpitColor.foreground : SharpitColor.slate)
                                .fixedSize()
                                .frame(width: 120)
                                .multilineTextAlignment(.center)
                                .offset(x: knob / 2 + x(stop, width) - 60)
                        }
                    }
                }
                .frame(height: 20)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityLabel)
        .accessibilityValue(value.map(valueLabel) ?? String(localized: "Pas encore choisi"))
        .accessibilityAdjustableAction { direction in
            let current = value ?? -1
            switch direction {
            case .increment: value = min(current + 1, stops - 1)
            case .decrement: value = max(current - 1, 0)
            @unknown default: break
            }
        }
    }

    /// The knob's leading offset for a stop.
    private func x(_ stop: Int, _ width: CGFloat) -> CGFloat {
        guard stops > 1 else { return 0 }
        return width * CGFloat(stop) / CGFloat(stops - 1)
    }
}

// MARK: - Health ground sheet

/// One ground's question as an ordered track: its stages from the mildest down, a node each, the
/// line filling to the stage chosen. Stages that owe a medical go-ahead carry the stethoscope
/// before they are picked. « Autre » asks for a few words instead. Sized to its content.
struct HealthGroundSheet: View {
    let entry: HealthGroundCatalog.Entry
    let onSave: (HealthGroundInput) -> Void
    let onRemove: () -> Void
    private let isDeclared: Bool
    @State private var stage: String?
    @State private var details: String
    @State private var contentHeight: CGFloat = 420
    @Environment(\.dismiss) private var dismiss

    init(
        entry: HealthGroundCatalog.Entry,
        declared: HealthGroundInput?,
        onSave: @escaping (HealthGroundInput) -> Void,
        onRemove: @escaping () -> Void
    ) {
        self.entry = entry
        self.onSave = onSave
        self.onRemove = onRemove
        isDeclared = declared != nil
        _stage = State(initialValue: declared?.stage ?? (entry.asksDetails ? entry.stages.first?.id : nil))
        _details = State(initialValue: declared?.details ?? "")
    }

    private var trimmedDetails: String { details.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var canSave: Bool { stage != nil && (!entry.asksDetails || !trimmedDetails.isEmpty) }
    private var draft: HealthGroundInput? {
        stage.map { HealthGroundInput(key: entry.key, stage: $0, details: trimmedDetails.isEmpty ? nil : trimmedDetails) }
    }
    private var selectedIndex: Int? { stage.flatMap { id in entry.stages.firstIndex { $0.id == id } } }

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: SharpitSpacing.md) {
                HStack(spacing: SharpitSpacing.sm) {
                    SharpitIconTile(symbol: entry.symbolName, size: 44)
                    Text(entry.question)
                        .font(SharpitTypography.sectionTitle)
                        .tracking(SharpitTypography.sectionTitleTracking)
                        .foregroundStyle(SharpitColor.foreground)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                }
                if entry.asksDetails {
                    SharpitFormField(String(localized: "En quelques mots"), placeholder: String(localized: "Asthme d'effort, hernie discale…"), text: $details)
                } else {
                    track
                }
                if let draft, HealthGroundCatalog.needsClearance(draft) {
                    Label(
                        String(localized: "Demande l'avis de ton médecin avant les séances intenses. D'ici là, le coach reste sur une intensité modérée."),
                        systemImage: "stethoscope"
                    )
                    .font(SharpitTypography.meta)
                    .foregroundStyle(SharpitColor.signalCaution)
                    .fixedSize(horizontal: false, vertical: true)
                    .transition(.opacity)
                }
                Button {
                    if let draft { onSave(draft) }
                    dismiss()
                } label: {
                    Text(String(localized: "Enregistrer"))
                        .font(SharpitTypography.bodyEmphasis)
                        .foregroundStyle(SharpitColor.primaryForeground)
                        .frame(maxWidth: .infinity)
                }
                .sharpitGlassButton(prominent: true)
                .tint(SharpitColor.primary)
                .disabled(!canSave)
                .padding(.top, SharpitSpacing.xs)
            }
            .padding(SharpitSpacing.pageInset)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height in
                // The bar above the content plus what it needs: no empty half screen.
                contentHeight = height + 72
            }
            .frame(maxHeight: .infinity, alignment: .top)
            .animation(SharpitMotion.selection, value: stage)
            .navigationTitle(entry.label)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annuler") { dismiss() }
                }
                if isDeclared {
                    ToolbarItem(placement: .destructiveAction) {
                        Button("Retirer", role: .destructive) {
                            onRemove()
                            dismiss()
                        }
                    }
                }
            }
        }
        .presentationDetents([.height(contentHeight)])
    }

    /// The stages as nodes on a line, the line lime down to the chosen one.
    private var track: some View {
        VStack(spacing: 0) {
            ForEach(Array(entry.stages.enumerated()), id: \.element.id) { index, option in
                let isChosen = option.id == stage
                let isReached = selectedIndex.map { index <= $0 } ?? false
                let needsClearance = HealthGroundCatalog.needsClearance(HealthGroundInput(key: entry.key, stage: option.id))
                Button {
                    SharpitMotion.run(SharpitMotion.selection) { stage = option.id }
                } label: {
                    HStack(alignment: .center, spacing: SharpitSpacing.sm) {
                        ZStack {
                            // The segment down to the next node.
                            if index < entry.stages.count - 1 {
                                Rectangle()
                                    .fill(selectedIndex.map { index < $0 } ?? false ? SharpitColor.primary : SharpitColor.divider)
                                    .frame(width: 3)
                                    .frame(maxHeight: .infinity)
                                    .offset(y: 28)
                            }
                            Circle()
                                .fill(isReached ? SharpitColor.primary : SharpitColor.card)
                                .overlay(Circle().strokeBorder(isReached ? SharpitColor.primary : SharpitColor.divider, lineWidth: 2))
                                .frame(width: isChosen ? 26 : 20, height: isChosen ? 26 : 20)
                                .overlay {
                                    if isChosen {
                                        Image(systemName: "checkmark")
                                            .font(.system(size: 12, weight: .bold))
                                            .foregroundStyle(SharpitColor.primaryForeground)
                                    }
                                }
                        }
                        .frame(width: 30, height: 56)

                        Text(option.label)
                            .font(isChosen ? SharpitTypography.bodyEmphasis : SharpitTypography.body)
                            .foregroundStyle(SharpitColor.foreground)
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: SharpitSpacing.xs)
                        if needsClearance {
                            Image(systemName: "stethoscope")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(SharpitColor.signalCaution)
                                .accessibilityLabel(String(localized: "Avis médical conseillé"))
                        }
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.sharpitPressable)
                .accessibilityAddTraits(isChosen ? [.isButton, .isSelected] : .isButton)
            }
        }
    }
}

private extension OnboardingInjuryDraft.Side {
    var symbolName: String {
        switch self {
        case .left: "arrow.left"
        case .right: "arrow.right"
        case .both: "arrow.left.and.right"
        }
    }
}

private extension OnboardingInjuryDraft.Onset {
    var symbolName: String {
        switch self {
        case .recent: "clock"
        case .weeks: "calendar"
        case .persistent: "hourglass"
        }
    }
}

private extension OnboardingInjuryDraft.Kind {
    /// The hue of its row: a pain warns, an injury in progress stops, a healed one is watched.
    var hue: Color {
        switch self {
        case .pain: SharpitColor.signalCaution
        case .injury: SharpitColor.signalRisk
        case .fragile: SharpitColor.pillarSleep
        }
    }
}
