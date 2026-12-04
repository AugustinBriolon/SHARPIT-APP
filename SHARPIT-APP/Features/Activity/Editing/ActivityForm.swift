import SwiftUI

/// « Saisir une séance » and « Modifier la séance »: one sheet, the same fields.
///
/// A new session waits for the server: the figures the detail shows (pace, load, the plan it
/// counts for) are the server's, so the confirm button turns into a spinner, and a refusal is
/// said under the form, the form left as typed. An edit never makes the athlete wait: the sheet
/// closes on the tap, the write goes out behind, and a refusal lands in the app's toast.
/// A half-typed session is not thrown away by a swipe: « Annuler » says it.
struct ActivityFormSheet: View {
    enum Mode {
        case create
        case edit(id: String)
    }

    let mode: Mode
    let client: any ActivityMutating
    let tokenProvider: () async throws -> String
    /// Called once the server has it, with the activity's id.
    let onSaved: (String) -> Void
    /// Called on the tap of an edit, with the draft as typed, so the page shows it before the server answers.
    let onEdited: (ActivityDraft) -> Void

    @State private var draft: ActivityDraft
    private let original: ActivityDraft
    @State private var isSaving = false
    @State private var failure: String?
    @Environment(\.dismiss) private var dismiss

    init(
        mode: Mode,
        draft: ActivityDraft,
        client: any ActivityMutating,
        tokenProvider: @escaping () async throws -> String,
        onEdited: @escaping (ActivityDraft) -> Void = { _ in },
        onSaved: @escaping (String) -> Void
    ) {
        self.mode = mode
        self.client = client
        self.tokenProvider = tokenProvider
        self.onEdited = onEdited
        self.onSaved = onSaved
        original = draft
        // A new session reopens on what was typed and left unsaved, when there is any.
        let kept: ActivityDraft? = if case .create = mode { ActivityDraftLocalStore.shared.load().flatMap(ActivityDraft.init(snapshot:)) } else { nil }
        _draft = State(initialValue: kept ?? draft)
    }

    private var isCreating: Bool {
        if case .create = mode { true } else { false }
    }

    private var canSave: Bool {
        draft.missingRequirement == nil && (isCreating || draft != original)
    }

    var body: some View {
        NavigationStack {
            ActivityFormContent(
                draft: $draft, requirement: draft.missingRequirement, failure: failure, tokenProvider: tokenProvider,
                onReset: isCreating && draft != original ? {
                    ActivityDraftLocalStore.shared.erase()
                    draft = original
                } : nil
            )
                // An edit names the session at the page's head; a new one says what the sheet is for.
                .navigationTitle(isCreating ? String(localized: "Saisir une séance") : "")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        // A new session is kept while unsaved: closing is not giving up.
                        Button(isCreating ? String(localized: "Fermer") : String(localized: "Annuler")) { dismiss() }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        if isSaving {
                            ProgressView()
                        } else {
                            Button(isCreating ? String(localized: "Ajouter") : String(localized: "Enregistrer")) { Task { await save() } }
                                .disabled(!canSave)
                        }
                    }
                }
        }
        .interactiveDismissDisabled(isSaving || (!isCreating && draft != original))
        .onChange(of: draft) { _, typed in
            guard isCreating else { return }
            if typed == original { ActivityDraftLocalStore.shared.erase() } else { ActivityDraftLocalStore.shared.save(typed.snapshot) }
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .sharpitSheet()
    }

    private func save() async {
        if case .edit(let existing) = mode {
            saveInBackground(existing)
            return
        }
        isSaving = true
        failure = nil
        defer { isSaving = false }
        do {
            let fields = draft.creation()
            let id = try await SharpitRetry.run {
                try await client.createActivity(fields, token: try await tokenProvider())
            }
            ActivityDraftLocalStore.shared.erase()
            if draft.isStrength {
                Task { await StrengthLibraryStore.shared.load(tokenProvider: tokenProvider, fresh: true) }
            }
            onSaved(id)
            dismiss()
        } catch let SharpitAPIError.message(reason) {
            failure = reason
        } catch let error as SharpitAPIError where [.transport, .rateLimited, .unauthorized].contains(error) {
            failure = SharpitErrorGuidance.message(for: error, subject: String(localized: "La séance"))
        } catch {
            failure = String(localized: "La séance n’a pas pu être ajoutée. Réessaie dans un instant.")
        }
    }

    /// The edit shows on the tap: the sheet closes, the write goes out behind, and a refusal
    /// reaches the app's toast because the sheet is gone by then.
    private func saveInBackground(_ id: String) {
        let fields = draft.changes(from: original)
        let client = client
        let tokenProvider = tokenProvider
        let onSaved = onSaved
        onEdited(draft)
        dismiss()
        Task {
            do {
                try await SharpitRetry.run {
                    try await client.updateActivity(id: id, fields: fields, token: try await tokenProvider())
                }
                onSaved(id)
            } catch {
                SharpitWriteFailures.shared.report(String(localized: "Modification non enregistrée."))
            }
        }
    }
}

/// A done session written in place, laid as its own page reads it (`docs/adr/0051`): the sport's
/// tile and title, the day and the hour as chips, the figures between hairlines, the exercises of a
/// strength session, then how it felt and the notes.
private struct ActivityFormContent: View {
    @Binding var draft: ActivityDraft
    let requirement: String?
    let failure: String?
    let tokenProvider: () async throws -> String
    /// Throws the kept draft away; nil when there is nothing typed to throw.
    var onReset: (() -> Void)?
    @State private var isLoggingExercises = false
    @State private var picking: Picking?

    /// The exercises as lines, entered as a session is run: the same sets view as a programmed
    /// session, with its search and the athlete's last figures.
    private var exercisesCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Exercices")
                .font(SharpitTypography.sectionTitle)
                .tracking(SharpitTypography.sectionTitleTracking)
                .foregroundStyle(SharpitColor.foreground)
                .accessibilityAddTraits(.isHeader)
                .padding(.bottom, 4)
            ForEach(draft.exercises.filter(\.isNamed)) { exercise in
                HStack(alignment: .firstTextBaseline, spacing: SharpitSpacing.sm) {
                    Text(exercise.name)
                        .font(SharpitTypography.system(size: 16, weight: .regular, relativeTo: .callout))
                        .foregroundStyle(SharpitColor.foreground)
                    Spacer(minLength: SharpitSpacing.xs)
                    Text(StrengthHistoryReadout.block(sets: exercise.sets, reps: exercise.reps, weightKg: exercise.weightKg, durationSec: exercise.durationSec))
                        .font(SharpitTypography.system(size: 16, weight: .semibold, relativeTo: .callout, digits: true))
                        .foregroundStyle(SharpitColor.foreground)
                }
                .padding(.vertical, 12)
                .accessibilityElement(children: .combine)
                CliniqueDivider()
            }
            Button { isLoggingExercises = true } label: {
                Text(draft.exercises.contains(where: \.isNamed) ? String(localized: "Modifier les exercices") : String(localized: "Saisir les exercices"))
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(CliniqueButtonStyle(kind: .outline, isLarge: true))
            .padding(.top, 14)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .fullScreenCover(isPresented: $isLoggingExercises) {
            GuidedStrengthWorkoutView(
                session: .logging(
                    title: draft.title.isEmpty ? String(localized: "Séance libre") : draft.title,
                    exercises: draft.exercises
                ),
                finish: nil,
                logging: GuidedStrengthLogging(tokenProvider: tokenProvider) { draft.exercises = $0 }
            )
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                SessionEditHeader(sports: ActivityDraft.sports, sport: $draft.sport, title: $draft.title) {
                    SessionEditChip(text: PlannedSessionFormReadout.day(draft.date), symbol: "calendar") { picking = .day }
                    SessionEditChip(text: PlannedSessionClock.string(draft.date), symbol: "clock") { picking = .hour }
                }
                figures
                if draft.isStrength {
                    exercisesCard
                }
                effort
                feelingRow
                notesField
                messages
                if let onReset {
                    Button("Effacer la saisie", role: .destructive, action: onReset)
                        .buttonStyle(CliniqueButtonStyle(kind: .plain))
                        .frame(maxWidth: .infinity)
                }
            }
            .padding(.horizontal, SharpitSpacing.pageInset)
            .padding(.top, SharpitSpacing.md)
            .padding(.bottom, SharpitSpacing.xl)
            .animation(SharpitMotion.reveal, value: draft.sport)
        }
        .scrollDismissesKeyboard(.interactively)
        .cliniqueSheet(washColor: SharpitSportTone.hue(for: draft.sport).opacity(0.16), height: 240)
        .sheet(item: $picking) { picking in
            switch picking {
            case .day: SessionEditDaySheet(day: $draft.date, range: ...Date.now)
            case .hour: SessionEditDaySheet(day: $draft.date, range: ...Date.now, components: .hourAndMinute)
            }
        }
    }

    // MARK: - Figures

    private enum Picking: String, Identifiable {
        case day, hour
        var id: String { rawValue }
    }

    /// One figure of the grid: typed, or worked out from the others.
    private struct Cell: Identifiable {
        let id: String
        let label: SessionEditLabel
        let text: Binding<String>
        var unit: String?
        var keyboard: UIKeyboardType = .decimalPad
        var isDerived = false
    }

    /// The duration on its own row, then what the sport measures two to a row: distance and the
    /// pace (or speed) it makes, climb and heart rate.
    private var figures: some View {
        let cells = figureCells
        let pairs = stride(from: 0, to: cells.count, by: 2).map { Array(cells[$0..<min($0 + 2, cells.count)]) }
        return VStack(alignment: .leading, spacing: 0) {
            CliniqueDivider()
            SessionEditDurationRow(minutes: $draft.durationMin, range: ActivityDraft.durationRange)
            CliniqueDivider()
            ForEach(Array(pairs.enumerated()), id: \.offset) { _, pair in
                SessionEditFigurePair {
                    field(pair[0])
                } trailing: {
                    if pair.count > 1 { field(pair[1]) } else { Color.clear }
                }
            }
        }
    }

    private func field(_ cell: Cell) -> some View {
        SessionEditFigureField(label: cell.label, text: cell.text, unit: cell.unit, keyboard: cell.keyboard, isDerived: cell.isDerived)
    }

    private var figureCells: [Cell] {
        var cells: [Cell] = []
        if draft.measuresDistance {
            cells.append(Cell(id: "distance", label: SessionEditLabel("arrow.left.and.right", String(localized: "Distance")), text: $draft.distanceText, unit: draft.distanceUnit))
            let rate = draft.sport == .bike ? draft.speedText : draft.paceText
            cells.append(Cell(
                id: "rate",
                label: SessionEditLabel("speedometer", draft.sport == .bike ? String(localized: "Vitesse") : String(localized: "Allure")),
                text: .constant(rate ?? ""),
                isDerived: true
            ))
        }
        if draft.measuresElevation {
            cells.append(Cell(id: "elevation", label: SessionEditLabel("mountain.2", String(localized: "Dénivelé")), text: $draft.elevationText, unit: "m", keyboard: .numberPad))
        }
        if draft.measuresHeartRate {
            cells.append(Cell(id: "hr", label: SessionEditLabel("heart", String(localized: "FC moyenne")), text: $draft.avgHrText, unit: "bpm", keyboard: .numberPad))
        }
        return cells
    }

    // MARK: - Effort and feeling

    private var effort: some View {
        CliniqueScale(
            title: String(localized: "Effort perçu"),
            values: Array(1...10),
            selection: draft.rpe,
            word: { ActivityDraft.effortWord($0) },
            ends: (String(localized: "Très facile"), String(localized: "Maximal")),
            ramp: CliniqueScale.effortRamp
        ) { rpe in
            draft.rpe = draft.rpe == rpe ? nil : rpe
        }
    }

    private var feelingRow: some View {
        VStack(alignment: .leading, spacing: SharpitSpacing.xs) {
            Text("Ressenti")
                .font(SharpitTypography.sectionTitle)
                .tracking(SharpitTypography.sectionTitleTracking)
                .foregroundStyle(SharpitColor.foreground)
                .accessibilityAddTraits(.isHeader)
            HStack(spacing: 6) {
                ForEach(SessionFeeling.allCases) { feeling in
                    let isSelected = draft.feeling == feeling
                    Button {
                        SharpitMotion.run(SharpitMotion.selection) { draft.feeling = isSelected ? nil : feeling }
                    } label: {
                        VStack(spacing: 2) {
                            Text(feeling.emoji).font(.system(size: 24))
                            Text(feeling.storedValue)
                                .font(SharpitTypography.system(size: 12, weight: isSelected ? .semibold : .regular, relativeTo: .caption))
                                .foregroundStyle(SharpitColor.foreground)
                                .lineLimit(1)
                                .minimumScaleFactor(0.75)
                        }
                        .padding(.horizontal, 2)
                        .frame(maxWidth: .infinity, minHeight: 64)
                        .background(isSelected ? SharpitColor.card : SharpitColor.tile, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .strokeBorder(isSelected ? SharpitColor.foreground : .clear, lineWidth: 2)
                        )
                    }
                    .buttonStyle(.sharpitPressable)
                    .accessibilityLabel(feeling.storedValue)
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                }
            }
        }
    }

    private var notesField: some View {
        VStack(alignment: .leading, spacing: 6) {
            SessionEditLabel("text.alignleft", String(localized: "Notes"))
            TextField("Ce qu’il faut retenir de la séance", text: $draft.notes, axis: .vertical)
                .font(SharpitTypography.body)
                .foregroundStyle(SharpitColor.foreground)
                .lineLimit(2...8)
                .padding(.bottom, 8)
                .overlay(alignment: .bottom) { CliniqueDivider() }
        }
    }

    @ViewBuilder
    private var messages: some View {
        if let failure {
            Label(failure, systemImage: "exclamationmark.triangle.fill")
                .font(SharpitTypography.meta)
                .foregroundStyle(SharpitColor.signalRisk)
                .fixedSize(horizontal: false, vertical: true)
        } else if let requirement {
            Text(requirement)
                .font(SharpitTypography.meta)
                .foregroundStyle(SharpitColor.slate)
        }
    }
}

/// What the edit sheet opens on: the activity as the page shows it.
struct ActivityEditing: Identifiable {
    let id: String
    let draft: ActivityDraft
    let mutator: any ActivityMutating
}

/// A done session's « … », in the page's floating controls: Modifier, the goal, then Supprimer
/// apart, as the system's menus put a destructive action.
struct ActivityActionsMenu: View {
    /// Whether the session is raced for a goal: « Lier à un objectif », or change and « Délier ».
    var isLinkedToGoal = false
    let onEdit: () -> Void
    var onPickGoal: () -> Void = {}
    var onUnlinkGoal: () -> Void = {}
    let onDelete: () -> Void

    var body: some View {
        Menu {
            Button("Modifier", systemImage: "pencil", action: onEdit)
            if isLinkedToGoal {
                Button("Changer d’objectif", systemImage: "flag", action: onPickGoal)
                Button("Délier l’objectif", systemImage: "flag.slash", action: onUnlinkGoal)
            } else {
                Button("Lier à un objectif", systemImage: "flag", action: onPickGoal)
            }
            Divider()
            SharpitDeleteMenuButton(action: onDelete)
        } label: {
            Image(systemName: "ellipsis")
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(SharpitColor.foreground)
                .frame(width: 48, height: 48)
                .background(.ultraThinMaterial, in: Circle())
                .sharpitShadow(.control)
        }
        .accessibilityLabel("Actions sur la séance")
    }
}
