import SwiftUI

/// Where a list of dated entries goes next: a new one, or one to change.
enum CoachMemoryFormRoute: Hashable {
    case new
    /// A new entry of one kind, from that kind's own section: the form opens on it, no choice first.
    case add(CoachMemoryType)
    case edit(CoachMemoryEntry)
    /// « Programmer un point » (SHARPIT ADR-164), pushed in the same stack.
    case newCheckIn

    var entry: CoachMemoryEntry? {
        if case .edit(let entry) = self { entry } else { nil }
    }
}

/// Adds or changes one entry, pushed inside its list: one sheet at a time. The save waits for
/// the server's answer, and a refusal is said under the form, the form left as typed.
struct CoachMemoryEntryForm: View {
    let store: CoachMemoryStore
    let kinds: [CoachMemoryType]
    let entry: CoachMemoryEntry?
    /// Pushed from « Que veux-tu dire au coach ? »: the way out is the bar's back, to the choice —
    /// not « Annuler » (the athlete's call, 2026-11-29).
    let isPickedKind: Bool
    /// Closes the choice page with the form once saved, back to the list.
    let onSaved: (() -> Void)?

    @State private var draft: MemoryEntryDraft
    private let initial: MemoryEntryDraft
    @State private var isSaving = false
    @State private var failure: String?
    @State private var showingDeleteConfirmation = false
    @State private var completer = LocationSearchCompleter()
    @State private var isSelectingSuggestion = false
    /// The kind picked on the choice page, pushed as its own form.
    @State private var pickedKind: CoachMemoryType?
    /// The kind the on-device model reads in a free note (Apple Intelligence audit, 2026-12-08).
    @State private var reader = NoteKindReader()
    /// The suggestion is counted as shown once per note, however often its words change.
    @State private var reportedSuggestion = false
    /// The note moved to its own kind's form, its words carried over.
    @State private var reclassifiedKind: CoachMemoryType?
    @AppStorage(OnDeviceSuggestionsPreference.storageKey) private var suggestionsChoice: OnDeviceSuggestionsPreference = .undecided
    @Environment(\.noteKindSuggester) private var suggester
    @Environment(\.dismiss) private var dismiss

    init(
        store: CoachMemoryStore,
        kinds: [CoachMemoryType],
        entry: CoachMemoryEntry?,
        isPickedKind: Bool = false,
        prefill: MemoryEntryDraft? = nil,
        onSaved: (() -> Void)? = nil
    ) {
        self.store = store
        self.kinds = kinds
        self.entry = entry
        self.isPickedKind = isPickedKind
        self.onSaved = onSaved
        let blank = MemoryEntryDraft(type: kinds.first ?? .travel)
        let start = entry.map { MemoryEntryDraft(entry: $0) } ?? prefill ?? blank
        // A form filled from the calendar can be saved as it opens: it differs from a blank one.
        initial = prefill == nil ? start : blank
        _draft = State(initialValue: start)
    }

    /// A new entry with more than one kind, outside Plan's trips, opens on the choice of kind.
    private var opensOnChoice: Bool { entry == nil && kinds.count > 1 && !kinds.contains(.travel) }

    var body: some View {
        if opensOnChoice { kindPicker } else { form }
    }

    /// « Que veux-tu dire au coach ? » — two plain answers, each with an example, instead of a
    /// segmented control that opened on « Blessure » with dates to fill (the athlete's remark, 2026-11-29).
    private var kindPicker: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text("Que veux-tu dire au coach ?")
                    .font(SharpitTypography.system(size: 24, weight: .semibold, relativeTo: .title2))
                    .tracking(-0.4)
                    .foregroundStyle(SharpitColor.foreground)
                    .accessibilityAddTraits(.isHeader)
                VStack(spacing: 0) {
                    ForEach(kinds) { kind in
                        if kind != kinds.first { CliniqueDivider() }
                        Button { pickedKind = kind } label: { kindRow(kind) }
                        .buttonStyle(.sharpitPressable)
                    }
                }
            }
            .padding(.horizontal, SharpitSpacing.pageInset)
            .padding(.vertical, SharpitSpacing.md)
        }
        .background(SharpitColor.card)
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(item: $pickedKind) { kind in
            CoachMemoryEntryForm(store: store, kinds: [kind], entry: nil, isPickedKind: true) { dismiss() }
        }
    }

    private func kindRow(_ kind: CoachMemoryType) -> some View {
        HStack(spacing: SharpitSpacing.sm) {
            SharpitIconTile(symbol: kind.symbol)
            VStack(alignment: .leading, spacing: 3) {
                Text(MemoryKindReadout.choice(kind))
                    .font(SharpitTypography.system(size: 17, weight: .semibold, relativeTo: .body))
                    .foregroundStyle(SharpitColor.foreground)
                Text(MemoryKindReadout.example(kind))
                    .font(SharpitTypography.system(size: 14, weight: .regular, relativeTo: .footnote))
                    .foregroundStyle(SharpitColor.slate)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: SharpitSpacing.xs)
            Image(systemName: "chevron.right")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(SharpitColor.slate.opacity(0.6))
                .accessibilityHidden(true)
        }
        .padding(.vertical, 14)
        .contentShape(.rect)
    }

    private var form: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                if entry == nil, kinds.contains(.travel), kinds.count > 1 {
                    question(String(localized: "Qu'est-ce qui change ?")) { kindChoice }
                }
                switch draft.type {
                case .injury:
                    question(nameQuestion) { nameField }
                    question(String(localized: "Depuis quand ?")) { injuryDates }
                    question(String(localized: "Ça change ton entraînement ?")) { injuryEffect }
                    question(String(localized: "Un mot pour le coach"), isOptional: true) { noteField }
                case .preference, .note:
                    if !(entry?.label ?? "").isEmpty { question(String(localized: "Titre")) { nameField } }
                    question(String(localized: "Qu'est-ce que le coach doit savoir ?")) {
                        VStack(alignment: .leading, spacing: SharpitSpacing.sm) {
                            noteField
                            // Animated here, not on the field: its growth with the text must not ride along.
                            noteKindHelp
                                .animation(SharpitMotion.reveal, value: reader.kind)
                                .animation(SharpitMotion.reveal, value: reader.showsWork)
                        }
                    }
                case .travel, .constraint:
                    question(nameQuestion) { nameField }
                    if draft.hasDates { question(String(localized: "Quand ?")) { dates } }
                    if draft.hasTraining { question(String(localized: "Tu t'entraînes ?")) { training } }
                    question(String(localized: "Un mot pour le coach"), isOptional: true) { noteField }
                }
                if isOngoingInjury { healedButton }
                if let failure {
                    Text(failure)
                        .font(SharpitTypography.meta)
                        .foregroundStyle(SharpitColor.signalRisk)
                }
                if entry != nil { deleteButton }
            }
            .padding(.horizontal, SharpitSpacing.pageInset)
            .padding(.vertical, SharpitSpacing.md)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(SharpitColor.card)
        // The action sits where the thumb is, in words that say what it does.
        .safeAreaInset(edge: .bottom, spacing: 0) {
            Button { Task { await save() } } label: {
                Group {
                    if isSaving { ProgressView().tint(SharpitColor.primaryForeground) } else { Text(saveTitle) }
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(CliniqueButtonStyle(kind: .primary, isLarge: true))
            .disabled(isSaving || !draft.isComplete || draft == initial)
            .padding(.horizontal, 16)
            .padding(.vertical, SharpitSpacing.xs)
        }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .task(id: NoteReading(text: draft.note, preference: suggestionsChoice)) { await readNoteKind() }
        .task(id: suggestionsChoice) {
            if suggestionsChoice == .on, entry == nil, draft.type.isOpenEnded { suggester.prewarm() }
        }
        .navigationDestination(item: $reclassifiedKind) { kind in
            CoachMemoryEntryForm(
                store: store,
                kinds: [kind],
                entry: nil,
                isPickedKind: true,
                prefill: MemoryEntryDraft(reclassifying: draft, as: kind)
            ) { if let onSaved { onSaved() } else { dismiss() } }
        }
        // A half-typed entry is not thrown away by a swipe back: « Annuler » says it — except when
        // the form was picked on the choice page, whose back is the way out.
        .navigationBarBackButtonHidden(!isPickedKind)
        .toolbar {
            if !isPickedKind {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annuler") { dismiss() }
                }
            }
        }
        .alert(
            String(localized: "Supprimer cette entrée ?"),
            isPresented: $showingDeleteConfirmation
        ) {
            Button("Supprimer", role: .destructive) {
                guard let entry else { return }
                dismiss()
                Task { await store.deleteEntry(id: entry.id) }
            }
            Button("Annuler", role: .cancel) {}
        }
    }

    private var title: String {
        switch draft.type {
        case .travel: entry == nil ? String(localized: "Nouveau déplacement") : String(localized: "Déplacement")
        case .constraint: entry == nil ? String(localized: "Nouvelle contrainte") : String(localized: "Contrainte")
        case .injury: entry == nil ? String(localized: "Nouvelle blessure") : String(localized: "Blessure")
        case .preference: entry == nil ? String(localized: "Nouvelle préférence") : String(localized: "Préférence")
        case .note: entry == nil ? String(localized: "Nouvelle note") : String(localized: "Note")
        }
    }

    private var saveTitle: String {
        guard entry == nil else { return String(localized: "Enregistrer") }
        switch draft.type {
        case .travel, .constraint: return String(localized: "Ajouter au plan")
        case .injury, .preference, .note: return String(localized: "Prévenir le coach")
        }
    }

    /// An injury the athlete has not said is over: open, or ending later.
    private var isOngoingInjury: Bool {
        guard let entry, entry.type == .injury else { return false }
        return MemoryEntryDraft.isOpenEnd(entry.endDate) || entry.endDate > .now
    }

    /// « C'est guéri »: the injury ends today, and stops weighing on the plan.
    private var healedButton: some View {
        Button {
            draft.hasKnownEnd = true
            draft.endDay = max(Date(), draft.startDay)
            Task { await save() }
        } label: {
            Text("C'est guéri").frame(maxWidth: .infinity)
        }
        .buttonStyle(CliniqueButtonStyle(kind: .outline, isLarge: true))
        .disabled(isSaving)
    }

    /// The day it started, and the return only once it is known.
    private var injuryDates: some View {
        VStack(alignment: .leading, spacing: SharpitSpacing.sm) {
            DatePicker(String(localized: "Depuis"), selection: $draft.startDay, in: ...Date(), displayedComponents: .date)
                .font(SharpitTypography.body)
                .onChange(of: draft.startDay) { _, newStart in
                    if draft.endDay < newStart { draft.endDay = newStart }
                }
            Toggle(String(localized: "Je connais ma date de reprise"), isOn: $draft.hasKnownEnd.animation(SharpitMotion.reveal))
                .font(SharpitTypography.body)
            if draft.hasKnownEnd {
                DatePicker(String(localized: "Reprise le"), selection: $draft.endDay, in: draft.startDay..., displayedComponents: .date)
                    .font(SharpitTypography.body)
                    .transition(.opacity)
            }
        }
    }

    private var injuryEffect: some View {
        VStack(alignment: .leading, spacing: SharpitSpacing.sm) {
            SharpitSegmentedChoice(
                options: Array(InjuryEffect.allCases),
                label: \.label,
                selection: Binding(get: { draft.injuryEffect }, set: { if let effect = $0 { draft.injuryEffect = effect } })
            )
            Text(draft.injuryEffect.outcome)
                .font(SharpitTypography.meta)
                .foregroundStyle(SharpitColor.slate)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var nameQuestion: String {
        switch draft.type {
        case .travel: String(localized: "Où vas-tu ?")
        case .constraint: String(localized: "Qu'est-ce qui te prend du temps ?")
        case .injury: String(localized: "Où ça fait mal ?")
        case .preference, .note: String(localized: "De quoi s'agit-il ?")
        }
    }

    /// A step of the form, asked as a question over its answer.
    private func question(_ title: String, isOptional: Bool = false, @ViewBuilder answer: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline, spacing: SharpitSpacing.xs) {
                Text(title)
                    .font(SharpitTypography.system(size: 20, weight: .semibold, relativeTo: .title3))
                    .tracking(-0.3)
                    .foregroundStyle(SharpitColor.foreground)
                    .accessibilityAddTraits(.isHeader)
                if isOptional {
                    Text("optionnel")
                        .font(SharpitTypography.system(size: 13, weight: .regular, relativeTo: .caption))
                        .foregroundStyle(SharpitColor.slate)
                }
            }
            answer()
        }
    }

    private var kindChoice: some View {
        SharpitSegmentedChoice(
            options: kinds,
            label: \.shortLabel,
            selection: Binding(get: { draft.type }, set: { if let type = $0 { draft.type = type } })
        )
    }

    @ViewBuilder private var nameField: some View {
        if draft.type == .travel {
            VStack(alignment: .leading, spacing: SharpitSpacing.xs) {
                SharpitFormField(String(localized: "Destination"), placeholder: String(localized: "Londres, Chamonix…"), text: $draft.location)
                    .onChange(of: draft.location) { _, newValue in
                        guard !isSelectingSuggestion else { return }
                        completer.query = newValue
                    }
                suggestions
            }
        } else {
            SharpitFormField(
                draft.type == .injury ? String(localized: "Gêne ou blessure") : String(localized: "Titre"),
                placeholder: placeholder,
                text: $draft.title
            )
        }
    }

    private var placeholder: String {
        switch draft.type {
        case .constraint: String(localized: "Semaine chargée au travail")
        case .injury: String(localized: "Genou droit")
        case .preference: String(localized: "Séances le matin")
        default: ""
        }
    }

    @ViewBuilder private var suggestions: some View {
        let shown = Array(completer.suggestions.prefix(4))
        if !shown.isEmpty {
            VStack(spacing: 0) {
                ForEach(shown) { suggestion in
                    Button { select(suggestion) } label: {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(suggestion.title)
                                .font(SharpitTypography.bodyEmphasis)
                                .foregroundStyle(SharpitColor.foreground)
                            if !suggestion.subtitle.isEmpty {
                                Text(suggestion.subtitle)
                                    .font(SharpitTypography.meta)
                                    .foregroundStyle(SharpitColor.slate)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.vertical, SharpitSpacing.xs)
                        .contentShape(.rect)
                    }
                    .buttonStyle(.sharpitPressable)
                    if suggestion != shown.last { Divider() }
                }
            }
            .padding(.horizontal, SharpitSpacing.sm)
            .padding(.vertical, SharpitSpacing.xxs)
            .sharpitSurface(.panel)
        }
    }

    private func select(_ suggestion: LocationSuggestion) {
        isSelectingSuggestion = true
        draft.location = suggestion.displayName
        completer.clear()
        Task {
            await Task.yield()
            isSelectingSuggestion = false
        }
    }

    private var dates: some View {
        HStack(alignment: .top, spacing: SharpitSpacing.md) {
            dateField(String(localized: "Du"), selection: $draft.startDay)
                .onChange(of: draft.startDay) { _, newStart in
                    if draft.endDay < newStart { draft.endDay = newStart }
                }
            dateField(String(localized: "Au"), selection: $draft.endDay, from: draft.startDay)
        }
    }

    private func dateField(_ title: String, selection: Binding<Date>, from start: Date = .distantPast) -> some View {
        VStack(alignment: .leading, spacing: SharpitSpacing.xs) {
            SharpitFieldLabel(title)
            DatePicker(title, selection: selection, in: start..., displayedComponents: .date)
                .labelsHidden()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var training: some View {
        VStack(alignment: .leading, spacing: SharpitSpacing.sm) {
            SharpitSegmentedChoice(
                options: Array(TripTraining.Mode.allCases),
                label: \.label,
                selection: Binding(get: { draft.training.mode }, set: { if let mode = $0 { draft.training.mode = mode } })
            )
            if draft.training.mode == .normal {
                TripSportGrid(sports: $draft.training.sports)
            }
            Text(draft.training.outcome)
                .font(SharpitTypography.meta)
                .foregroundStyle(SharpitColor.slate)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var noteField: some View {
        VStack(alignment: .leading, spacing: SharpitSpacing.xs) {
            TextField(notePlaceholder, text: $draft.note, axis: .vertical)
                .font(SharpitTypography.body)
                .lineLimit(draft.type.isOpenEnded ? 4...10 : 2...5)
                .padding(.vertical, SharpitSpacing.sm)
                .sharpitFieldWell()
                .sharpitIntelligenceGlow(isActive: reader.showsWork)
        }
    }

    /// Under a free note: the one-time question about on-device suggestions, then the model's
    /// reading when it names a kind with its own form. Never moves the note by itself.
    @ViewBuilder private var noteKindHelp: some View {
        if NoteKindSuggestionPolicy.shouldAsk(
            text: draft.note, type: draft.type, isNew: entry == nil,
            preference: suggestionsChoice, isAvailable: suggester.isAvailable
        ) {
            NoteSuggestionsConsent { suggestionsChoice = $0 ? .on : .off }
                .transition(.opacity)
        } else if let suggestedKind = NoteKindSuggestionPolicy.accepted(reader.kind, from: draft.type) {
            NoteKindSuggestionRow(kind: suggestedKind) {
                store.report(.noteSuggestionAccepted)
                reclassifiedKind = suggestedKind
            }
            .transition(.opacity)
            .onAppear {
                guard !reportedSuggestion else { return }
                reportedSuggestion = true
                store.report(.noteSuggestionShown)
            }
        } else if reader.showsWork {
            NoteReadingLine()
                .transition(.opacity)
        }
    }

    /// Read ahead every couple of words; otherwise after a short pause in typing.
    private func readNoteKind() async {
        guard NoteKindSuggestionPolicy.shouldRead(
            text: draft.note, type: draft.type, isNew: entry == nil, preference: suggestionsChoice
        ) else {
            reader.clear()
            return
        }
        if !NoteKindReader.isWorthReadingAhead(draft.note, since: reader.lastAsked) {
            try? await Task.sleep(for: NoteKindSuggestionPolicy.pause)
            guard !Task.isCancelled else { return }
        }
        reader.read(draft.note, with: suggester)
    }

    private var notePlaceholder: String {
        switch draft.type {
        case .travel: String(localized: "Hôtel avec petite salle…")
        case .injury: String(localized: "Ça tire en descente, pas sur le plat…")
        case .constraint: String(localized: "Réunions tard le mardi…")
        case .preference, .note: String(localized: "Je préfère m'entraîner le soir, pas de piscine le lundi…")
        }
    }

    private var deleteButton: some View {
        Button("Supprimer", role: .destructive) { showingDeleteConfirmation = true }
            .font(SharpitTypography.bodyEmphasis)
            .tint(SharpitColor.destructive)
            .frame(maxWidth: .infinity, minHeight: SharpitSpacing.rowHeight)
    }

    private func save() async {
        isSaving = true
        failure = nil
        defer { isSaving = false }
        let input = draft.input()
        let saved = if let entry {
            await store.updateEntry(id: entry.id, input)
        } else {
            await store.createEntry(input)
        }
        if saved {
            if let onSaved { onSaved() } else { dismiss() }
        } else {
            failure = store.errorMessage
        }
    }
}

/// The five sports, side by side, each a tile of one shape whatever its state: a sport kept is
/// the ink tile with its glyph in white, as the app marks every choice; a sport left out is the
/// empty tile, a hairline round a grey glyph. Fill and weight say it, no check (the athlete's
/// call, 2026-12-04).
struct TripSportGrid: View {
    @Binding var sports: Set<AllowedDiscipline>
    @ScaledMetric(relativeTo: .caption) private var minimumWidth: CGFloat = 58

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: minimumWidth), spacing: SharpitSpacing.xs)], spacing: SharpitSpacing.sm) {
            ForEach(AllowedDiscipline.allCases) { sport in
                let isOn = sports.contains(sport)
                Button {
                    if isOn { sports.remove(sport) } else { sports.insert(sport) }
                } label: {
                    VStack(spacing: SharpitSpacing.xxs) {
                        TripSportTile(symbol: sport.symbol, isOn: isOn)
                        Text(sport.label)
                            .font(SharpitTypography.system(size: 12, weight: isOn ? .semibold : .regular, relativeTo: .caption))
                            .foregroundStyle(isOn ? SharpitColor.foreground : SharpitColor.slate)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                    .frame(maxWidth: .infinity)
                    .contentShape(.rect)
                }
                .buttonStyle(.sharpitPressable)
                .animation(SharpitMotion.selection, value: isOn)
                .accessibilityLabel(sport.label)
                .accessibilityAddTraits(isOn ? [.isButton, .isSelected] : .isButton)
            }
        }
    }
}

/// A sport's tile in the trip's choice: the ink tile when kept, the empty one when not.
struct TripSportTile: View {
    let symbol: String
    let isOn: Bool

    private let side = SharpitTokens.tileSize
    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: SharpitRadius.tile, style: .continuous) }

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: side * 0.42, weight: .semibold))
            .foregroundStyle(isOn ? SharpitColor.primaryForeground : SharpitColor.slate)
            .frame(width: side, height: side)
            // `primary`, not `inkSurface`: in the dark the ink tile was a grey barely off the empty one.
            .background(isOn ? SharpitColor.primary : .clear, in: shape)
            .overlay { if !isOn { shape.strokeBorder(SharpitColor.outline, lineWidth: 1) } }
            .accessibilityHidden(true)
    }
}

/// One dated entry in a list: its tile, its name and days, a word when training changes, and
/// the sports left when they are narrowed. It opens the form.
struct CoachMemoryEntryRow: View {
    let entry: CoachMemoryEntry

    var body: some View {
        HStack(alignment: .center, spacing: SharpitSpacing.sm) {
            Image(systemName: entry.type.symbol)
                .font(.system(size: 16, weight: .regular))
                .foregroundStyle(SharpitColor.foreground)
                .frame(width: 36, height: 36)
                .background(SharpitColor.tile, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(entry.displayTitle)
                    .font(SharpitTypography.system(size: 16, weight: .semibold, relativeTo: .callout))
                    .foregroundStyle(SharpitColor.foreground)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(SharpitTypography.system(size: 13, weight: .regular, relativeTo: .caption, digits: true))
                        .foregroundStyle(SharpitColor.slate)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                }
                if !sports.isEmpty {
                    HStack(spacing: SharpitSpacing.sm) {
                        ForEach(sports) { sport in
                            Image(systemName: sport.symbol)
                                .font(SharpitTypography.meta)
                                .foregroundStyle(SharpitColor.slate)
                        }
                    }
                    .accessibilityElement()
                    .accessibilityLabel(sports.map(\.label).formatted(.list(type: .and).locale(AppLanguage.locale)))
                }
            }
            Spacer(minLength: SharpitSpacing.xs)
            if entry.trainingConstraint != .full {
                CliniqueStatusPill(entry.trainingConstraint.badgeText, status: .unknown)
            }
            Image(systemName: "chevron.right")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(SharpitColor.slate.opacity(0.6))
                .accessibilityHidden(true)
        }
        .padding(.vertical, SharpitSpacing.xxs)
        .contentShape(.rect)
    }

    private var subtitle: String? {
        entry.type.isOpenEnded ? entry.note : entry.formattedDateRange
    }

    private var sports: [AllowedDiscipline] {
        let listed = (entry.allowedDisciplines ?? []).compactMap(AllowedDiscipline.init(rawValue:))
        return listed.count < AllowedDiscipline.allCases.count ? listed : []
    }
}

/// How the « Que veux-tu dire au coach ? » choice words each kind.
nonisolated enum MemoryKindReadout {
    static func choice(_ kind: CoachMemoryType) -> String {
        switch kind {
        case .injury: String(localized: "Une douleur ou une blessure")
        case .preference, .note: String(localized: "Une info pour le coach")
        case .travel: String(localized: "Un déplacement")
        case .constraint: String(localized: "Une contrainte d'agenda")
        }
    }

    static func example(_ kind: CoachMemoryType) -> String {
        switch kind {
        case .injury: String(localized: "Genou, cheville, dos… Pas besoin de savoir quand ça ira mieux.")
        case .preference, .note: String(localized: "Une habitude, une envie, ton matériel, ce qu'il doit garder en tête.")
        case .travel: String(localized: "Le coach adapte le plan sur ces dates.")
        case .constraint: String(localized: "Une semaine chargée, un créneau qui saute.")
        }
    }
}
