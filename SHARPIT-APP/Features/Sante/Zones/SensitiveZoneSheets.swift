import SwiftUI

// The zone screens rebuilt on their mock-ups (iOS ADR 0078, canvas « Zones sensibles — refonte des
// écrans »): the body first, then one sheet of questions; glass for what floats, ink for the choice.

// MARK: - Report and edit

/// Declares a zone (« Signaler une zone ») or edits one. A new zone opens on the body alone —
/// « Où as-tu mal ? » — and a touch on it raises the questions: what it is (a pain, chosen ahead),
/// how much, sent by a glass button that says what it records. An edit is a plain list: the place,
/// the kind, the name, the notes, the plan switch, and the way to delete it. The level is never
/// edited: a new figure is a check-in, dated (« Faire le point »).
struct SensitiveZoneFormSheet: View {
    @State var draft: SensitiveZoneDraft
    let bodyParts: [String]
    var figure: SensitiveZoneFigure = .male
    let isNew: Bool
    let onSave: (SensitiveZoneDraft) async -> Bool
    /// Offered on an edit only.
    var onDelete: (() async -> Bool)? = nil

    @State private var picksPlace: Bool
    @State private var face: SensitiveZoneBody.Face
    @State private var search = ""
    @State private var isSaving = false
    @State private var failed = false
    @State private var confirmsDelete = false
    @Environment(\.dismiss) private var dismiss

    init(
        draft: SensitiveZoneDraft,
        bodyParts: [String],
        figure: SensitiveZoneFigure = .male,
        isNew: Bool,
        onSave: @escaping (SensitiveZoneDraft) async -> Bool,
        onDelete: (() async -> Bool)? = nil
    ) {
        let start = isNew && draft == SensitiveZoneDraft() ? SensitiveZoneDraft.newReport() : draft
        _draft = State(initialValue: start)
        self.bodyParts = bodyParts
        self.figure = figure
        self.isNew = isNew
        self.onSave = onSave
        self.onDelete = onDelete
        _picksPlace = State(initialValue: isNew && start.region == nil)
        _face = State(initialValue: SensitiveZoneBody.face(for: start.bodyPart))
    }

    var body: some View {
        NavigationStack {
            Group {
                if isNew {
                    reportFlow
                } else if picksPlace {
                    ZonePlaceStep(
                        draft: $draft,
                        bodyParts: bodyParts,
                        figure: figure,
                        search: $search,
                        onDone: { SharpitMotion.run(SharpitMotion.reveal) { picksPlace = false } }
                    )
                    .transition(.opacity)
                } else {
                    editList.transition(.opacity)
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { toolbar }
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .sharpitSheet()
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .cancellationAction) {
            if picksPlace && !isNew {
                Button("Retour") { SharpitMotion.run(SharpitMotion.reveal) { picksPlace = false } }
            } else if !picksPlace && isNew {
                Button {
                    moveStage(toPlace: true)
                } label: {
                    Image(systemName: "chevron.left")
                }
                .accessibilityLabel(String(localized: "Changer de zone"))
            } else {
                Button("Annuler") { dismiss() }
            }
        }
        ToolbarItem(placement: .principal) {
            Text(picksPlace ? String(localized: "Signaler une zone") : (draft.reportLine.map { _ in place } ?? String(localized: "Modifier")))
                .font(SharpitTypography.bodyEmphasis)
        }
        if !isNew && !picksPlace {
            ToolbarItem(placement: .confirmationAction) {
                Button("OK", action: save)
                    .disabled(!draft.isComplete || isSaving)
            }
        }
    }

    private var place: String {
        SensitiveZoneBody.caption(part: draft.region, side: draft.side) ?? draft.region ?? String(localized: "Zone")
    }

    private var corrective: Bool { SensitiveZoneOptions.isCorrective(draft.category ?? "") }

    // MARK: New zone: what and how much

    /// One body for the whole report (the athlete's call, 2026-12-19: no cross-fade between two
    /// drawings). It stays on screen while it goes from « where » to « what and how much »: its stage
    /// shrinks, the camera moves onto the zone touched and the tile closes around it — one spring,
    /// interruptible, reversed by the way back. The questions rise under it.
    private var reportFlow: some View {
        let focused = !picksPlace
        return ScrollView {
            VStack(alignment: .leading, spacing: SharpitSpacing.lg) {
                if !focused {
                    VStack(spacing: SharpitSpacing.sm) {
                        Text("Où as-tu mal ?")
                            .font(SharpitTypography.sectionTitle)
                            .tracking(SharpitTypography.sectionTitleTracking)
                            .foregroundStyle(SharpitColor.foreground)
                            .accessibilityAddTraits(.isHeader)
                        SharpitSegmentedControl(
                            selection: $face,
                            options: [
                                .init(value: .front, label: String(localized: "Face")),
                                .init(value: .back, label: String(localized: "Dos")),
                            ]
                        )
                    }
                    .frame(maxWidth: .infinity)
                    .transition(.opacity.combined(with: .offset(y: -12)))
                }

                ZoneBodyStage(
                    face: face,
                    offered: bodyParts,
                    part: draft.bodyPart,
                    side: draft.side,
                    figure: figure,
                    isFocused: focused,
                    onPick: pick,
                    onReturn: { moveStage(toPlace: true) }
                )
                .accessibilityLabel(focused ? String(localized: "\(place), touche pour changer") : String(localized: "Silhouette"))

                if focused {
                    VStack(alignment: .leading, spacing: SharpitSpacing.lg) {
                        ZoneKindGrid(selection: $draft.category, includesOther: draft.category == "OTHER")
                        if draft.asksForSide {
                            ZoneSideRow(side: $draft.side)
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
                    }
                    // Rises from under the body as it settles, a beat behind it.
                    .transition(.asymmetric(
                        insertion: .opacity.combined(with: .offset(y: 28)).animation(ZoneStageMotion.spring.delay(0.08)),
                        removal: .opacity.animation(.easeOut(duration: 0.15))
                    ))
                }
            }
            .padding(.horizontal, SharpitSpacing.pageInset)
            .padding(.top, SharpitSpacing.xs)
            .padding(.bottom, SharpitSpacing.xl)
        }
        .scrollDisabled(!focused)
        .scrollBounceBehavior(.basedOnSize)
        .background(SharpitColor.card)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            Group {
                if focused {
                    ZoneSendBar(
                        title: sendTitle,
                        hint: failed ? String(localized: "L'enregistrement a échoué. Réessaie.") : draft.gaps.first?.prompt,
                        isFailure: failed,
                        isEnabled: draft.isComplete && !isSaving,
                        isSaving: isSaving,
                        action: save
                    )
                } else {
                    ZonePlaceSearchBar(draft: $draft, bodyParts: bodyParts, search: $search) {
                        moveStage(toPlace: false)
                    }
                }
            }
            .transition(.opacity)
        }
    }

    /// A touch on the body: the spot fills under the finger at once, then the stage moves.
    private func pick(_ spot: SensitiveZoneBody.Spot) {
        let next = SensitiveZoneBody.select(spot, part: draft.bodyPart, side: draft.side)
        SharpitMotion.run(SharpitMotion.selection) {
            draft.bodyPart = next.part
            draft.side = next.side
            draft.customBodyPart = ""
        }
        guard next.part != nil else { return }
        Task {
            try? await Task.sleep(for: .milliseconds(140))
            moveStage(toPlace: false)
        }
    }

    private func moveStage(toPlace: Bool) {
        withAnimation(SharpitMotion.gated(ZoneStageMotion.spring)) { picksPlace = toPlace }
    }

    private var sendTitle: String {
        guard draft.isComplete, let line = draft.reportLine else { return String(localized: "Signaler") }
        return String(localized: "Signaler · \(line)")
    }

    // MARK: Edit

    private var editList: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Button {
                    SharpitMotion.run(SharpitMotion.reveal) { picksPlace = true }
                } label: {
                    HStack(spacing: SharpitSpacing.sm) {
                        ZoneBodyThumbnail(part: draft.region, side: draft.side, figure: figure, height: 88, crop: 44)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Où")
                                .font(SharpitTypography.meta)
                                .foregroundStyle(SharpitColor.slate)
                            Text(place)
                                .font(SharpitTypography.bodyEmphasis)
                                .foregroundStyle(SharpitColor.foreground)
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(SharpitColor.slate)
                            .accessibilityHidden(true)
                    }
                    .padding(.vertical, SharpitSpacing.sm)
                    .contentShape(.rect)
                }
                .buttonStyle(.sharpitPressable)
                CliniqueDivider()
                VStack(alignment: .leading, spacing: SharpitSpacing.xs) {
                    SharpitFieldLabel(String(localized: "Ce que c'est"))
                    ZoneKindGrid(selection: $draft.category, includesOther: draft.category == "OTHER")
                }
                .padding(.vertical, SharpitSpacing.md)
                CliniqueDivider()
                SharpitFormField(String(localized: "Nom"), placeholder: draft.resolvedTitle, text: $draft.title)
                    .padding(.vertical, SharpitSpacing.md)
                VStack(alignment: .leading, spacing: SharpitSpacing.xs) {
                    SharpitFieldLabel(String(localized: "Notes pour le coach"))
                    TextField("Quand ça apparaît, ce qui soulage…", text: $draft.description, axis: .vertical)
                        .font(SharpitTypography.body)
                        .lineLimit(2...5)
                        .sharpitFieldWell()
                }
                .padding(.bottom, SharpitSpacing.md)
                CliniqueDivider()
                Toggle(isOn: $draft.affectsTraining) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Prise en compte par le plan")
                            .font(SharpitTypography.bodyEmphasis)
                        Text("Le coach adapte les séances qui la sollicitent.")
                            .font(SharpitTypography.meta)
                            .foregroundStyle(SharpitColor.slate)
                    }
                }
                .padding(.vertical, SharpitSpacing.md)
                CliniqueDivider()
                Text("Le niveau se change en faisant le point : chaque note garde sa date.")
                    .font(SharpitTypography.meta)
                    .foregroundStyle(SharpitColor.slate)
                    .padding(.top, SharpitSpacing.sm)
                if failed {
                    Text("L'enregistrement a échoué. Réessaie.")
                        .font(SharpitTypography.meta)
                        .foregroundStyle(SharpitColor.signalRisk)
                        .padding(.top, SharpitSpacing.xs)
                }
                if onDelete != nil {
                    Button(role: .destructive) {
                        confirmsDelete = true
                    } label: {
                        Label("Supprimer la zone", systemImage: "trash")
                            .font(SharpitTypography.bodyEmphasis)
                            .foregroundStyle(SharpitColor.signalRisk)
                            .frame(maxWidth: .infinity, minHeight: SharpitSpacing.minimumTouchTarget)
                            .overlay(Capsule().strokeBorder(SharpitColor.outline, lineWidth: 1))
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.sharpitPressable)
                    .padding(.top, SharpitSpacing.xl)
                }
            }
            .padding(.horizontal, SharpitSpacing.pageInset)
            .padding(.bottom, SharpitSpacing.xl)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(SharpitColor.card)
        .sheet(isPresented: $confirmsDelete) {
            ZoneDeleteConfirmation(title: draft.resolvedTitle, onDelete: {
                if await onDelete?() == true { dismiss() } else { failed = true }
            })
        }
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

/// « Où as-tu mal ? »: the body across the sheet, face or back; a touch names the part and its side
/// and moves on. A part off the body is written in the glass field at the foot, which also finds
/// the offered parts by name.
private struct ZonePlaceStep: View {
    @Binding var draft: SensitiveZoneDraft
    let bodyParts: [String]
    let figure: SensitiveZoneFigure
    @Binding var search: String
    let onDone: () -> Void

    @FocusState private var isTyping: Bool

    private var matches: [String] {
        let typed = SensitiveZonePlaceSearch.normalize(search)
        guard !typed.isEmpty else { return [] }
        return bodyParts.filter { SensitiveZonePlaceSearch.normalize($0).contains(typed) }.prefix(4).map(\.self)
    }

    var body: some View {
        ScrollView {
            VStack(spacing: SharpitSpacing.sm) {
                Text("Où as-tu mal ?")
                    .font(SharpitTypography.sectionTitle)
                    .tracking(SharpitTypography.sectionTitleTracking)
                    .foregroundStyle(SharpitColor.foreground)
                    .accessibilityAddTraits(.isHeader)
                if bodyParts.contains(where: SensitiveZoneBody.mappedParts.contains) {
                    SensitiveZoneBodyPicker(
                        offered: bodyParts,
                        figure: figure,
                        part: Binding(get: { draft.bodyPart }, set: { draft.bodyPart = $0 }),
                        side: $draft.side,
                        onPick: {
                            draft.customBodyPart = ""
                            // The finger lands, the spot fills, then the questions rise.
                            if draft.bodyPart != nil {
                                Task {
                                    try? await Task.sleep(for: .milliseconds(220))
                                    onDone()
                                }
                            }
                        },
                        height: 500
                    )
                }
            }
            .padding(.horizontal, SharpitSpacing.pageInset)
            .padding(.bottom, SharpitSpacing.xl)
        }
        .scrollBounceBehavior(.basedOnSize)
        .background(
            LinearGradient(colors: [SharpitColor.card, SharpitColor.tile], startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()
        )
        .safeAreaInset(edge: .bottom, spacing: 0) { searchBar }
    }

    private var searchBar: some View {
        VStack(spacing: SharpitSpacing.xs) {
            if !matches.isEmpty || !search.trimmingCharacters(in: .whitespaces).isEmpty {
                SharpitGlassGroup {
                    VStack(spacing: 0) {
                        ForEach(matches, id: \.self) { part in
                            Button {
                                draft.bodyPart = part
                                draft.customBodyPart = ""
                                if !SensitiveZoneBody.isPaired(part) { draft.side = "NA" }
                                search = ""
                                isTyping = false
                                onDone()
                            } label: {
                                Text(part)
                                    .font(SharpitTypography.body)
                                    .foregroundStyle(SharpitColor.foreground)
                                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                                    .padding(.horizontal, SharpitSpacing.md)
                                    .contentShape(.rect)
                            }
                            .buttonStyle(.sharpitPressable)
                        }
                        let typed = search.trimmingCharacters(in: .whitespacesAndNewlines)
                        if !typed.isEmpty, !matches.contains(where: { SensitiveZonePlaceSearch.normalize($0) == SensitiveZonePlaceSearch.normalize(typed) }) {
                            Button {
                                draft.bodyPart = nil
                                draft.customBodyPart = typed
                                draft.side = "NA"
                                search = ""
                                isTyping = false
                                onDone()
                            } label: {
                                Text("Utiliser « \(typed) »")
                                    .font(SharpitTypography.bodyEmphasis)
                                    .foregroundStyle(SharpitColor.foreground)
                                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                                    .padding(.horizontal, SharpitSpacing.md)
                                    .contentShape(.rect)
                            }
                            .buttonStyle(.sharpitPressable)
                        }
                    }
                    .padding(.vertical, 4)
                    .sharpitGlassControl(in: RoundedRectangle(cornerRadius: 24, style: .continuous), fallback: SharpitColor.card)
                }
                .transition(.opacity.combined(with: .offset(y: 8)))
            }
            HStack(spacing: SharpitSpacing.xs) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(SharpitColor.slate)
                    .accessibilityHidden(true)
                TextField("Pas sur le corps ? Écris-la : plexus, mâchoire…", text: $search)
                    .font(SharpitTypography.body)
                    .focused($isTyping)
                    .submitLabel(.done)
                    .sharpitKeyboard(.default)
            }
            .padding(.horizontal, SharpitSpacing.md)
            .frame(minHeight: 52)
            .sharpitGlassControl(in: Capsule(), fallback: SharpitColor.tile)
        }
        .padding(.horizontal, SharpitSpacing.md)
        .padding(.bottom, SharpitSpacing.xs)
        .animation(SharpitMotion.reveal, value: matches)
    }
}

/// Finds an offered part from what is typed, accents and case aside.
nonisolated enum SensitiveZonePlaceSearch {
    static func normalize(_ text: String) -> String {
        text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "fr"))
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

/// The body with the zone marked: the place shown where a page names it.
struct ZoneBodyThumbnail: View {
    let part: String?
    let side: String
    var figure: SensitiveZoneFigure = .male
    var height: CGFloat = 200
    /// When set, a square tile of this side centred on the zone.
    var crop: CGFloat? = nil

    private var face: SensitiveZoneBody.Face { SensitiveZoneBody.face(for: part) }

    private var spots: [SensitiveZoneBody.Spot] {
        SensitiveZoneBody.spots(for: figure).filter { $0.face == face && SensitiveZoneBody.isSelected($0, part: part, side: side) }
    }

    var body: some View {
        let map = SensitiveZoneBodyMap(
            face: face,
            spots: spots,
            tint: { _ in SharpitColor.signalCaution },
            height: height,
            figure: figure
        )
        if let crop, let spot = spots.first {
            map
                .offset(x: height / 4 - height / 2 * spot.x, y: height / 2 - height * spot.y)
                .frame(width: crop, height: crop)
                .clipped()
                .background(SharpitColor.tile)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .accessibilityHidden(true)
        } else if let crop {
            Image(systemName: "figure.stand")
                .font(.system(size: crop * 0.5))
                .foregroundStyle(SharpitColor.slate)
                .frame(width: crop, height: crop)
                .background(SharpitColor.tile, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .accessibilityHidden(true)
        } else {
            map
                .padding(.vertical, SharpitSpacing.xs)
                .frame(maxWidth: .infinity)
                .background(SharpitColor.tile, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
                .accessibilityHidden(true)
        }
    }
}

/// The report's one spring: critically damped, as Apple moves a view to a new place (WWDC 2018).
enum ZoneStageMotion {
    static let spring = Animation.spring(duration: 0.55, bounce: 0)
}

/// The body of the report, drawn once at its full height and never redrawn between the steps: what
/// moves is its stage (the height it is given), its camera (a scale and an offset that put the zone
/// in the middle) and its frame (corners and a hairline that close in) — all animatable, all on the
/// same spring, so the move is continuous and can be grabbed back at any moment.
struct ZoneBodyStage: View {
    let face: SensitiveZoneBody.Face
    let offered: [String]
    let part: String?
    let side: String
    var figure: SensitiveZoneFigure = .male
    let isFocused: Bool
    let onPick: (SensitiveZoneBody.Spot) -> Void
    let onReturn: () -> Void

    /// The body's height where it is picked; the stage's height once focused; how close it comes.
    private let bodyHeight: CGFloat = 470
    private let focusedHeight: CGFloat = 220
    private let zoom: CGFloat = 2.3

    private var selected: [SensitiveZoneBody.Spot] {
        SensitiveZoneBody.spots(for: figure).filter { $0.face == face && SensitiveZoneBody.isSelected($0, part: part, side: side) }
    }

    /// Every offered spot, on both steps: the idle ones only fade, so nothing is redrawn mid-move.
    private var spots: [SensitiveZoneBody.Spot] {
        SensitiveZoneBody.spots(on: face, offered: offered, figure: figure)
    }

    /// The zone from the body's centre, at the body's own height (two sides: their middle).
    private var focus: CGSize {
        guard !selected.isEmpty else { return .zero }
        let x = selected.map(\.x).reduce(0, +) / Double(selected.count)
        let y = selected.map(\.y).reduce(0, +) / Double(selected.count)
        return CGSize(width: bodyHeight / 2 * (x - 0.5), height: bodyHeight * (y - 0.5))
    }

    private var scale: CGFloat {
        guard isFocused else { return 1 }
        let fit = focusedHeight / bodyHeight
        return selected.isEmpty ? fit : fit * zoom
    }

    /// Focused, the zone lands in the middle of the tile, which sits at the top of the stage.
    private var offset: CGSize {
        guard isFocused else { return .zero }
        return CGSize(
            width: -focus.width * scale,
            height: focusedHeight / 2 - bodyHeight / 2 - focus.height * scale
        )
    }

    private func bodyLayer(showsIdle: Bool) -> some View {
        SensitiveZoneBodyMap(
            face: face,
            spots: spots,
            tint: { spot in
                SensitiveZoneBody.isSelected(spot, part: part, side: side) ? SharpitColor.signalCaution : nil
            },
            onTap: { spot in if !isFocused { onPick(spot) } },
            height: bodyHeight,
            figure: figure,
            showsIdleSpots: showsIdle
        )
        .scaleEffect(scale)
        .offset(offset)
        .frame(maxWidth: .infinity)
        .frame(height: bodyHeight, alignment: .top)
    }

    private var tile: RoundedRectangle { RoundedRectangle(cornerRadius: 28, style: .continuous) }

    var body: some View {
        ZStack(alignment: .top) {
            // The tile is where it ends from the start: only its hairline shows as the body settles.
            tile
                .fill(SharpitColor.card)
                .frame(height: focusedHeight)
            // The body inside the tile, cut by it — the camera reframes it there.
            bodyLayer(showsIdle: !isFocused)
                .mask(alignment: .top) { tile.frame(height: focusedHeight) }
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            // The same body, whole, where it was picked: it fades as the tile takes over, so what
            // leaves the tile is never cut by a moving edge.
            bodyLayer(showsIdle: !isFocused)
                // Only its fade has its own curve: it moves on the spring with the body in the tile.
                .animation(isFocused ? .easeOut(duration: 0.22) : .easeIn(duration: 0.12)) {
                    $0.opacity(isFocused ? 0 : 1)
                }
                .allowsHitTesting(!isFocused)
            tile
                .strokeBorder(SharpitColor.divider, lineWidth: 1)
                .frame(height: focusedHeight)
                .animation(.easeOut(duration: 0.25)) { $0.opacity(isFocused ? 1 : 0) }
                .allowsHitTesting(false)
            if isFocused {
                // The whole tile takes the way back: the body opens again where it was.
                Button(action: onReturn) { Color.clear.contentShape(.rect) }
                    .buttonStyle(.plain)
                    .frame(height: focusedHeight)
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: isFocused ? focusedHeight : bodyHeight, alignment: .top)
    }
}

/// The glass field at the foot of « Où as-tu mal ? »: a part off the body is written here, and the
/// offered parts are found by name.
private struct ZonePlaceSearchBar: View {
    @Binding var draft: SensitiveZoneDraft
    let bodyParts: [String]
    @Binding var search: String
    let onDone: () -> Void

    @FocusState private var isTyping: Bool

    private var matches: [String] {
        let typed = SensitiveZonePlaceSearch.normalize(search)
        guard !typed.isEmpty else { return [] }
        return bodyParts.filter { SensitiveZonePlaceSearch.normalize($0).contains(typed) }.prefix(4).map(\.self)
    }

    var body: some View {
        VStack(spacing: SharpitSpacing.xs) {
            let typed = search.trimmingCharacters(in: .whitespacesAndNewlines)
            if !matches.isEmpty || !typed.isEmpty {
                VStack(spacing: 0) {
                    ForEach(matches, id: \.self) { part in
                        row(part, emphasis: false) {
                            draft.bodyPart = part
                            draft.customBodyPart = ""
                            if !SensitiveZoneBody.isPaired(part) { draft.side = "NA" }
                        }
                    }
                    if !typed.isEmpty, !matches.contains(where: { SensitiveZonePlaceSearch.normalize($0) == SensitiveZonePlaceSearch.normalize(typed) }) {
                        row(String(localized: "Utiliser « \(typed) »"), emphasis: true) {
                            draft.bodyPart = nil
                            draft.customBodyPart = typed
                            draft.side = "NA"
                        }
                    }
                }
                .padding(.vertical, 4)
                .sharpitGlassControl(in: RoundedRectangle(cornerRadius: 24, style: .continuous), fallback: SharpitColor.card)
                .transition(.opacity.combined(with: .offset(y: 8)))
            }
            HStack(spacing: SharpitSpacing.xs) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(SharpitColor.slate)
                    .accessibilityHidden(true)
                TextField("Pas sur le corps ? Écris-la : plexus, mâchoire…", text: $search)
                    .font(SharpitTypography.body)
                    .focused($isTyping)
                    .submitLabel(.done)
                    .sharpitKeyboard(.default)
            }
            .padding(.horizontal, SharpitSpacing.md)
            .frame(minHeight: 52)
            .sharpitGlassControl(in: Capsule(), fallback: SharpitColor.tile)
        }
        .padding(.horizontal, SharpitSpacing.md)
        .padding(.bottom, SharpitSpacing.xs)
        .animation(SharpitMotion.reveal, value: matches)
    }

    private func row(_ title: String, emphasis: Bool, _ choose: @escaping () -> Void) -> some View {
        Button {
            choose()
            search = ""
            isTyping = false
            onDone()
        } label: {
            Text(title)
                .font(emphasis ? SharpitTypography.bodyEmphasis : SharpitTypography.body)
                .foregroundStyle(SharpitColor.foreground)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .padding(.horizontal, SharpitSpacing.md)
                .contentShape(.rect)
        }
        .buttonStyle(.sharpitPressable)
    }
}

/// What the zone is, as four tiles side by side — glyph over word, the chosen one in ink.
struct ZoneKindGrid: View {
    @Binding var selection: String?
    var includesOther = false

    private var kinds: [SensitiveZoneOptions.Choice] {
        SensitiveZoneOptions.categories.filter { includesOther || $0.value != "OTHER" }
    }

    var body: some View {
        HStack(spacing: SharpitSpacing.xs) {
            ForEach(kinds) { kind in
                let isSelected = selection == kind.value
                Button {
                    SharpitMotion.run(SharpitMotion.selection) { selection = kind.value }
                } label: {
                    VStack(spacing: 8) {
                        Image(systemName: SensitiveZoneOptions.categorySymbol(kind.value))
                            .font(.system(size: 20, weight: .medium))
                            .symbolVariant(isSelected ? .fill : .none)
                        Text(kind.label)
                            .font(SharpitTypography.meta.weight(.semibold))
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                    .foregroundStyle(isSelected ? SharpitColor.primaryForeground : SharpitColor.foreground)
                    .frame(maxWidth: .infinity, minHeight: 76)
                    .background(isSelected ? SharpitColor.foreground : SharpitColor.tile, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                }
                .buttonStyle(.sharpitPressable)
                .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
            }
        }
    }
}

/// The side of a part the body cannot show.
private struct ZoneSideRow: View {
    @Binding var side: String

    var body: some View {
        SharpitSegmentedChoice(
            options: SensitiveZoneOptions.sides.map(\.value).filter { $0 != "NA" },
            label: { SensitiveZoneOptions.label($0, in: SensitiveZoneOptions.sides) },
            selection: Binding(get: { side == "NA" ? nil : side }, set: { side = $0 ?? "NA" })
        )
    }
}

/// A sheet's one action, in glass, with the first missing answer — or the failure — above it.
private struct ZoneSendBar: View {
    let title: String
    let hint: String?
    var isFailure = false
    let isEnabled: Bool
    let isSaving: Bool
    let action: () -> Void

    var body: some View {
        SharpitBareActions {
            if let hint {
                Text(hint)
                    .font(SharpitTypography.meta)
                    .foregroundStyle(isFailure ? SharpitColor.signalRisk : SharpitColor.slate)
                    .contentTransition(.opacity)
            }
            Button(action: action) {
                HStack(spacing: SharpitSpacing.xs) {
                    if isSaving { ProgressView().tint(SharpitColor.primaryForeground) }
                    Text(title)
                        .font(SharpitTypography.bodyEmphasis)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .contentTransition(.numericText())
                }
                // Ink's inverse on ink, in both appearances: in dark mode ink is near-white.
                .foregroundStyle(SharpitColor.primaryForeground)
                .frame(maxWidth: .infinity, minHeight: 30)
            }
            .sharpitGlassButton(prominent: true)
            .tint(SharpitColor.primary)
            .disabled(!isEnabled)
            .animation(SharpitMotion.selection, value: title)
        }
        .padding(.top, SharpitSpacing.xs)
    }
}

// MARK: - Check-in

/// « Faire le point »: how much, when it was felt, the session it follows, what the athlete could
/// do. The figure is read against the last one; a pain felt during or after a session ties the
/// latest session, which the athlete can change or untie.
struct ZoneCheckinSheet: View {
    let zone: V1SensitiveZone
    /// Asked as the title when the check-in follows a session.
    var prompt: String? = nil
    var sessions: [V1ZoneSession] = []
    let onSave: (ZoneCheckinDraft) async -> Bool

    @State private var draft: ZoneCheckinDraft
    @State private var isSaving = false
    @State private var failed = false
    @State private var showsSeal = false
    @Environment(\.dismiss) private var dismiss

    init(
        zone: V1SensitiveZone,
        prompt: String? = nil,
        sessions: [V1ZoneSession] = [],
        start: ZoneCheckinDraft = ZoneCheckinDraft(),
        onSave: @escaping (ZoneCheckinDraft) async -> Bool
    ) {
        self.zone = zone
        self.prompt = prompt
        self.sessions = sessions
        self.onSave = onSave
        _draft = State(initialValue: start)
    }

    private var isCorrective: Bool { SensitiveZoneOptions.isCorrective(zone.category) }
    private var last: Int? { zone.readings.last?.severity }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                VStack(alignment: .leading, spacing: 6) {
                    CliniqueSheetTitle(prompt ?? String(localized: "Comment ça va ?"))
                        .fixedSize(horizontal: false, vertical: true)
                    Text([zone.title, ZoneAlarmReadout.lastPoint(zone)].compactMap { $0 }.joined(separator: " · "))
                        .font(SharpitTypography.system(size: 15, weight: .regular, relativeTo: .subheadline))
                        .foregroundStyle(SharpitColor.slate)
                }
                CliniqueScale(
                    title: isCorrective ? String(localized: "Gêne") : String(localized: "Douleur"),
                    values: Array(0...10),
                    selection: draft.severity,
                    word: ZoneSeverityTint.caption,
                    ends: (String(localized: "Aucune"), String(localized: "Insupportable")),
                    hue: CliniqueScaleHue.pain,
                    note: delta,
                    marker: last.map { (value: $0, label: String(localized: "dernier")) }
                ) { draft.severity = $0 }
                momentBlock
                impactBlock
                commentBlock
                if failed {
                    Text("L'enregistrement a échoué. Réessaie.")
                        .font(SharpitTypography.meta)
                        .foregroundStyle(SharpitColor.signalRisk)
                }
            }
            .padding(.horizontal, 24)
            .padding(.top, 30)
            .padding(.bottom, SharpitSpacing.lg)
        }
        .scrollDismissesKeyboard(.interactively)
        .scrollBounceBehavior(.basedOnSize)
        .background(SharpitColor.card)
        .cliniqueSheetCross { dismiss() }
        .sharpitDoneSeal(showsSeal)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            ZoneSendBar(
                title: draft.severity.map { String(localized: "Enregistrer · \($0)/10") } ?? String(localized: "Enregistrer"),
                hint: draft.severity == nil ? String(localized: "Note-la de 0 à 10.") : nil,
                isEnabled: draft.isComplete && !isSaving,
                isSaving: isSaving,
                action: save
            )
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .sharpitSheet()
    }

    /// « ↓ 1 depuis le dernier point », once a figure is chosen.
    private var delta: String? {
        guard let severity = draft.severity, let last else { return nil }
        let change = severity - last
        if change == 0 { return String(localized: "comme la dernière fois") }
        return change < 0 ? String(localized: "↓ \(-change) depuis le dernier point") : String(localized: "↑ \(change) depuis le dernier point")
    }

    private var momentBlock: some View {
        VStack(alignment: .leading, spacing: 10) {
            blockTitle(String(localized: "Quand tu l'as senti"))
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                ForEach(PainMoment.allCases) { moment in
                    let isSelected = draft.moment == moment
                    Button {
                        SharpitMotion.run(SharpitMotion.selection) {
                            draft.pick(isSelected ? nil : moment, recent: sessions)
                        }
                    } label: {
                        Label(moment.label, systemImage: moment.symbol)
                            .font(SharpitTypography.system(size: 15, weight: isSelected ? .semibold : .regular, relativeTo: .callout))
                            .foregroundStyle(SharpitColor.foreground)
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .overlay(
                                Capsule().strokeBorder(isSelected ? SharpitColor.foreground : SharpitColor.divider, lineWidth: isSelected ? 2 : 1)
                            )
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.sharpitPressable)
                    .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
                }
            }
            if let session = draft.session {
                sessionRow(session)
                    .transition(.opacity.combined(with: .offset(y: -6)))
            } else if draft.moment?.followsASession == true, !sessions.isEmpty {
                Menu {
                    sessionChoices
                } label: {
                    Label("Lier à une séance", systemImage: "link")
                        .font(SharpitTypography.meta.weight(.semibold))
                        .foregroundStyle(SharpitColor.foreground)
                }
            }
        }
    }

    private func sessionRow(_ session: V1ZoneSession) -> some View {
        HStack(spacing: SharpitSpacing.sm) {
            Image(sharpitSymbol: (V1ActivityType(rawValue: session.type) ?? .other).symbolName)
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(SharpitColor.foreground)
                .frame(width: 36, height: 36)
                .background(SharpitColor.tile, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text("Liée à la séance")
                    .font(SharpitTypography.meta)
                    .foregroundStyle(SharpitColor.slate)
                Text("\(session.title), \(session.date.formatted(.relative(presentation: .named).locale(SharpitLocale.current)))")
                    .font(SharpitTypography.bodyEmphasis)
                    .foregroundStyle(SharpitColor.foreground)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
            if sessions.count > 1 {
                Menu {
                    sessionChoices
                } label: {
                    Text("Changer")
                        .font(SharpitTypography.meta.weight(.semibold))
                        .foregroundStyle(SharpitColor.foreground)
                        .padding(.horizontal, 12)
                        .frame(minHeight: 32)
                        .background(SharpitColor.tile, in: Capsule())
                }
            }
            Button {
                SharpitMotion.run(SharpitMotion.selection) { draft.session = nil }
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(SharpitColor.slate)
                    .frame(width: 32, height: 32)
                    .contentShape(Circle())
            }
            .buttonStyle(.sharpitPressable)
            .accessibilityLabel(String(localized: "Délier la séance"))
        }
        .padding(10)
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(SharpitColor.divider, lineWidth: 1))
    }

    @ViewBuilder
    private var sessionChoices: some View {
        ForEach(sessions) { session in
            Button("\(session.title) · \(session.date.formatted(.relative(presentation: .named).locale(SharpitLocale.current)))") {
                SharpitMotion.run(SharpitMotion.selection) { draft.session = session }
            }
        }
    }

    private var impactBlock: some View {
        VStack(alignment: .leading, spacing: 10) {
            blockTitle(String(localized: "Ce que tu as pu faire"))
            HStack(spacing: 8) {
                ForEach(ZoneCheckinImpact.allCases) { impact in
                    let isSelected = draft.functionalImpact == impact.rawValue
                    Button {
                        SharpitMotion.run(SharpitMotion.selection) {
                            draft.functionalImpact = isSelected ? nil : impact.rawValue
                        }
                    } label: {
                        VStack(alignment: .leading, spacing: 6) {
                            Image(systemName: impact.symbol)
                                .font(.system(size: 18, weight: .medium))
                            Text(impact.label)
                                .font(SharpitTypography.meta.weight(.semibold))
                                .multilineTextAlignment(.leading)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .foregroundStyle(SharpitColor.foreground)
                        .frame(maxWidth: .infinity, minHeight: 72, alignment: .topLeading)
                        .padding(12)
                        .overlay(
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .strokeBorder(isSelected ? SharpitColor.foreground : SharpitColor.divider, lineWidth: isSelected ? 2 : 1)
                        )
                        .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    }
                    .buttonStyle(.sharpitPressable)
                    .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
                }
            }
        }
    }

    private var commentBlock: some View {
        VStack(alignment: .leading, spacing: 8) {
            blockTitle(String(localized: "Un mot pour le coach"))
            TextField("Après la séance, au réveil…", text: $draft.comment, axis: .vertical)
                .lineLimit(2...4)
                .font(SharpitTypography.system(size: 16, weight: .regular, relativeTo: .callout))
                .padding(16)
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(SharpitColor.divider, lineWidth: 1))
        }
    }

    private func blockTitle(_ text: String) -> some View {
        Text(text)
            .font(SharpitTypography.system(size: 16, weight: .semibold, relativeTo: .body))
            .foregroundStyle(SharpitColor.foreground)
            .accessibilityAddTraits(.isHeader)
    }

    private func save() {
        guard !isSaving else { return }
        isSaving = true
        failed = false
        Task {
            let saved = await onSave(draft)
            isSaving = false
            guard saved else { failed = true; return }
            showsSeal = true
            try? await Task.sleep(for: SharpitWinTiming.seal)
            dismiss()
        }
    }
}

// MARK: - Delete

/// « Supprimer cette zone ? » as its own small sheet: what goes with it, the red action, and the
/// gentler way out — keep it, or close it as resolved so its history stays.
struct ZoneDeleteConfirmation: View {
    let title: String
    let onDelete: () async -> Void
    var onResolve: (() -> Void)? = nil

    @State private var isDeleting = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: SharpitSpacing.md) {
            Image(systemName: "trash")
                .font(.system(size: 24, weight: .semibold))
                .foregroundStyle(SharpitColor.signalRisk)
                .frame(width: 60, height: 60)
                .background(SharpitColor.signalRisk.opacity(0.12), in: Circle())
                .accessibilityHidden(true)
                .padding(.top, SharpitSpacing.lg)
            VStack(spacing: SharpitSpacing.xs) {
                Text("Supprimer « \(title) » ?")
                    .font(SharpitTypography.system(size: 20, weight: .semibold, relativeTo: .title3))
                    .foregroundStyle(SharpitColor.foreground)
                    .multilineTextAlignment(.center)
                    .accessibilityAddTraits(.isHeader)
                Text("Ses points partent avec elle et le plan ne la ménage plus. Cette action est définitive.")
                    .font(SharpitTypography.body)
                    .foregroundStyle(SharpitColor.slate)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            VStack(spacing: SharpitSpacing.xs) {
                Button {
                    guard !isDeleting else { return }
                    isDeleting = true
                    Task {
                        await onDelete()
                        isDeleting = false
                        dismiss()
                    }
                } label: {
                    HStack(spacing: SharpitSpacing.xs) {
                        if isDeleting { ProgressView().tint(.white) }
                        Text("Supprimer")
                    }
                    .font(SharpitTypography.bodyEmphasis)
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity, minHeight: SharpitTokens.controlHeight)
                    .background(SharpitColor.signalRisk, in: Capsule())
                    .contentShape(Capsule())
                }
                .buttonStyle(.sharpitPressable)
                Button {
                    dismiss()
                } label: {
                    Text("Garder").frame(maxWidth: .infinity)
                }
                .buttonStyle(CliniqueButtonStyle(kind: .secondary, isLarge: true))
                if let onResolve {
                    Button("Elle ne fait plus mal ? Marque-la résolue") {
                        dismiss()
                        onResolve()
                    }
                    .font(SharpitTypography.meta.weight(.semibold))
                    .foregroundStyle(SharpitColor.foreground)
                    .padding(.top, SharpitSpacing.xxs)
                }
            }
        }
        .padding(.horizontal, 24)
        .padding(.bottom, SharpitSpacing.md)
        .frame(maxWidth: .infinity)
        .background(SharpitColor.card)
        .presentationDetents([.height(onResolve == nil ? 340 : 380)])
        .presentationDragIndicator(.visible)
        .sharpitSheet()
    }
}

// MARK: - Resolve

/// « Ton genou ne fait plus mal »: the quiet readings that say so, then close it or not yet.
struct ZoneResolveSheet: View {
    let zone: V1SensitiveZone
    let onResolve: () async -> Void
    let onNotYet: () -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: SharpitSpacing.md) {
            Image(systemName: "checkmark")
                .font(.system(size: 30, weight: .bold))
                .foregroundStyle(SharpitColor.foreground)
                .frame(width: 72, height: 72)
                .background(SharpitColor.statusGoodMark.opacity(0.35), in: Circle())
                .accessibilityHidden(true)
                .padding(.top, SharpitSpacing.lg)
            Text("\(zone.title) ne fait plus mal")
                .font(SharpitTypography.sectionTitle)
                .tracking(SharpitTypography.sectionTitleTracking)
                .multilineTextAlignment(.center)
                .foregroundStyle(SharpitColor.foreground)
            Text("Les derniers points sont à 0. Le plan reprend sa charge normale et veille aux rechutes quelques semaines.")
                .font(SharpitTypography.body)
                .foregroundStyle(SharpitColor.slate)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            let levels = SensitiveZoneReadout.levels(zone.readings)
            if levels.count >= 2 {
                HStack(alignment: .bottom, spacing: 6) {
                    ForEach(Array(levels.enumerated()), id: \.offset) { _, level in
                        RoundedRectangle(cornerRadius: 3)
                            .fill(level == 0 ? SharpitColor.statusGoodMark : ZoneSeverityTint.color(level).opacity(0.5))
                            .frame(width: 10, height: max(4, CGFloat(level) * 4))
                    }
                }
                .frame(height: 44, alignment: .bottom)
                .accessibilityHidden(true)
            }
            Spacer(minLength: 0)
            SharpitActionDock {
                Button {
                    Task {
                        await onResolve()
                        dismiss()
                    }
                } label: {
                    Text("Marquer résolue").frame(maxWidth: .infinity)
                }
                .buttonStyle(CliniqueButtonStyle(kind: .primary, isLarge: true))
                Button {
                    dismiss()
                    onNotYet()
                } label: {
                    Text("Pas encore").frame(maxWidth: .infinity)
                }
                .buttonStyle(CliniqueButtonStyle(kind: .secondary, isLarge: true))
            }
        }
        .padding(.horizontal, 24)
        .frame(maxWidth: .infinity)
        .background(SharpitColor.card)
        .presentationDetents([.medium])
        .presentationDragIndicator(.visible)
        .sharpitSheet()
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

