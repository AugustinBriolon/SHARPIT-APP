import SwiftUI

/// « Nouvelle séance »: a sheet of its own, opened from Plan's « + ».
///
/// The one write in Plan that waits for the server — the session needs its id — so « Ajouter »
/// turns into a spinner while it goes, and a refusal is said under the form in the server's
/// words, the form left as typed.
struct PlannedSessionCreateSheet: View {
    let editor: PlanEditor

    @State private var draft: PlannedSessionDraft
    private let initial: PlannedSessionDraft
    @State private var isSaving = false
    @State private var failure: String?
    @Environment(\.dismiss) private var dismiss

    init(editor: PlanEditor, day: Date) {
        self.editor = editor
        let start = PlannedSessionDraft.new(on: day)
        initial = start
        _draft = State(initialValue: start)
    }

    private var requirement: String? { draft.missingRequirement() }

    var body: some View {
        NavigationStack {
            PlannedSessionFormContent(draft: $draft, original: nil, requirement: requirement, failure: failure)
                .navigationTitle("Nouvelle séance")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Annuler") { dismiss() }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        if isSaving {
                            ProgressView()
                        } else {
                            Button("Ajouter") { Task { await create() } }
                                .disabled(requirement != nil)
                        }
                    }
                }
        }
        // A half-typed session is not thrown away by a swipe: « Annuler » says it.
        .interactiveDismissDisabled(draft != initial || isSaving)
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .sharpitSheet()
    }

    private func create() async {
        isSaving = true
        failure = nil
        defer { isSaving = false }
        do {
            try await editor.create(draft)
            dismiss()
        } catch let SharpitAPIError.message(reason) {
            failure = reason
        } catch let error as SharpitAPIError where [.transport, .rateLimited, .unauthorized].contains(error) {
            failure = SharpitErrorGuidance.message(for: error, subject: String(localized: "La séance"))
        } catch {
            failure = String(localized: "La séance n’a pas pu être ajoutée. Réessaie dans un instant.")
        }
    }
}

/// « Modifier la séance »: pushed inside the session's drawer — one sheet at a time — and
/// back to the drawer on « Enregistrer », which already shows the change.
struct PlannedSessionEditPage: View {
    let session: V1PlannedSessionItem
    let editor: PlanEditor
    let onSaved: (V1PlannedSessionItem) -> Void

    @State private var draft: PlannedSessionDraft
    private let original: PlannedSessionDraft
    @Environment(\.dismiss) private var dismiss

    init(session: V1PlannedSessionItem, editor: PlanEditor, onSaved: @escaping (V1PlannedSessionItem) -> Void) {
        self.session = session
        self.editor = editor
        self.onSaved = onSaved
        let draft = PlannedSessionDraft(session: session)
        original = draft
        _draft = State(initialValue: draft)
    }

    private var requirement: String? { draft.missingRequirement(editing: original) }

    var body: some View {
        // No title in the bar: the page names the session at its head, as its drawer does.
        PlannedSessionFormContent(draft: $draft, original: original, requirement: requirement, failure: nil, load: session.load)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Enregistrer") {
                        onSaved(editor.save(draft, from: original, of: session))
                        dismiss()
                    }
                    .disabled(draft == original || requirement != nil)
                }
            }
    }
}

/// A planned session written in place, laid as its drawer reads it (`docs/adr/0051`): the sport's
/// tile and title, the day, the hour and « Clé » as chips, the duration and the intensity between
/// hairlines, then the déroulé — its steps, or a strength session's exercises — and the description.
struct PlannedSessionFormContent: View {
    @Binding var draft: PlannedSessionDraft
    /// The session as it was before this edit; nil for a new one.
    let original: PlannedSessionDraft?
    let requirement: String?
    let failure: String?
    /// The session's load as the server last worked it out; nil for a new one.
    var load: Double? = nil

    @State private var picking: Picking?

    private enum Picking: String, Identifiable {
        case day, hour
        var id: String { rawValue }
    }

    private let intensityColumns = Array(repeating: GridItem(.flexible(), spacing: 6), count: 3)

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                SessionEditHeader(
                    sports: PlannedSessionDraft.sports,
                    sport: $draft.sport,
                    title: $draft.title,
                    onSportChange: { sport in
                        SharpitMotion.run(SharpitMotion.reveal) { draft.changeSport(to: sport, from: original) }
                    }
                ) {
                    SessionEditChip(text: PlannedSessionFormReadout.day(draft.day), symbol: "calendar") { picking = .day }
                    if let start = draft.startTime {
                        SessionEditChip(text: PlannedSessionClock.string(start), symbol: "clock") { picking = .hour }
                    } else {
                        SessionEditChip(text: String(localized: "+ Heure"), style: .empty) {
                            draft.startTime = Calendar.current.date(bySettingHour: 18, minute: 0, second: 0, of: draft.day)
                            picking = .hour
                        }
                    }
                    SessionEditChip(text: String(localized: "Clé"), symbol: draft.isKey ? "star.fill" : "star", style: draft.isKey ? .on : .value) {
                        SharpitMotion.run(SharpitMotion.selection) { draft.isKey.toggle() }
                    }
                }
                figures
                deroule
                descriptionField
                messages
            }
            .padding(.horizontal, SharpitSpacing.pageInset)
            .padding(.top, SharpitSpacing.md)
            .padding(.bottom, SharpitSpacing.xl)
            .animation(SharpitMotion.reveal, value: draft.isStrength)
        }
        .scrollDismissesKeyboard(.interactively)
        .cliniqueSheet(washColor: SharpitSportTone.hue(for: draft.sport).opacity(0.16), height: 240)
        .sheet(item: $picking) { picking in
            switch picking {
            case .day:
                SessionEditDaySheet(day: $draft.day)
            case .hour:
                hourSheet
            }
        }
    }

    // MARK: - Figures

    private var figures: some View {
        VStack(alignment: .leading, spacing: 0) {
            CliniqueDivider()
            SessionEditDurationRow(minutes: $draft.durationMin, fallback: PlannedSessionDraft.defaultDurationMin)
            CliniqueDivider()
            VStack(alignment: .leading, spacing: SharpitSpacing.xs) {
                SessionEditLabel("flame", String(localized: "Intensité"))
                LazyVGrid(columns: intensityColumns, spacing: 6) {
                    ForEach(PlannedSessionIntensity.allCases) { intensity in
                        intensityChip(intensity)
                    }
                }
                if let loadLine {
                    Text(loadLine)
                        .font(SharpitTypography.system(size: 13, weight: .regular, relativeTo: .footnote, digits: true))
                        .foregroundStyle(SharpitColor.slate)
                }
            }
            .padding(.vertical, 12)
            CliniqueDivider()
        }
    }

    private func intensityChip(_ intensity: PlannedSessionIntensity) -> some View {
        let isSelected = draft.intensity == intensity
        return Button {
            // A second tap on the pick takes it back: intensity is optional.
            SharpitMotion.run(SharpitMotion.selection) { draft.intensity = isSelected ? nil : intensity }
        } label: {
            HStack(spacing: 6) {
                Circle().fill(intensity.zoneColor).frame(width: 8, height: 8)
                Text(intensity.label)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .font(SharpitTypography.system(size: 14, weight: isSelected ? .semibold : .regular, relativeTo: .subheadline))
            .foregroundStyle(isSelected ? SharpitColor.primaryForeground : SharpitColor.foreground)
            .padding(.horizontal, 8)
            .frame(maxWidth: .infinity, minHeight: 36)
            .background(isSelected ? SharpitColor.primary : SharpitColor.tile, in: Capsule())
        }
        .buttonStyle(.sharpitPressable)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    /// « Charge 62 », and that it is worked out again once the duration or the intensity moves.
    private var loadLine: String? {
        guard let load else { return nil }
        let moved = original.map { $0.durationMin != draft.durationMin || $0.intensity != draft.intensity } ?? false
        let figure = Int(load.rounded())
        return moved
            ? String(localized: "Charge \(figure), recalculée à l’enregistrement")
            : String(localized: "Charge \(figure)")
    }

    // MARK: - Déroulé

    @ViewBuilder
    private var deroule: some View {
        if draft.isStrength {
            StrengthExercisesEditor(exercises: $draft.exercises)
        } else if let steps = Binding($draft.steps) {
            EnduranceStepsEditor(steps: steps, intensity: draft.intensity)
        } else if let stepsNote {
            Text(stepsNote)
                .font(SharpitTypography.meta)
                .foregroundStyle(SharpitColor.slate)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// What happens to a coach's steps this page cannot rewrite, or that a new sport drops.
    private var stepsNote: String? {
        guard let original, original.hasStructuredSteps else { return nil }
        return draft.sport == original.sport
            ? String(localized: "Les étapes détaillées du coach restent telles quelles.")
            : String(localized: "Changer de sport retire les étapes détaillées du coach.")
    }

    private var descriptionField: some View {
        VStack(alignment: .leading, spacing: 6) {
            SessionEditLabel("text.alignleft", draft.isStrength || draft.steps != nil ? String(localized: "Note") : String(localized: "Déroulé"))
            TextField(
                draft.steps != nil || draft.isStrength
                    ? String(localized: "Ce que tu veux garder en tête")
                    : String(localized: "Ex. : 15 min d’échauffement, 5 × 3 min au seuil, 10 min de retour au calme"),
                text: $draft.description,
                axis: .vertical
            )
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

    // MARK: - Hour

    private var hourSheet: some View {
        NavigationStack {
            DatePicker("Heure", selection: Binding(get: { draft.startTime ?? draft.day }, set: { draft.startTime = $0 }), displayedComponents: .hourAndMinute)
                .datePickerStyle(.wheel)
                .labelsHidden()
                .environment(\.locale, AppLanguage.locale)
                .padding(.horizontal, SharpitSpacing.pageInset)
                .navigationTitle("Heure")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Sans heure") {
                            draft.startTime = nil
                            picking = nil
                        }
                    }
                    ToolbarItem(placement: .confirmationAction) { Button("OK") { picking = nil } }
                }
        }
        .presentationDetents([.height(300)])
        .sharpitSheet()
    }
}

/// How the edit page words a day: « Lun. 26 oct. ».
enum PlannedSessionFormReadout {
    static func day(_ date: Date) -> String {
        date.sharpitFormatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated)).capitalizedFirst
    }
}

/// A strength session's exercises: each one named, its sets, reps and load.
struct StrengthExercisesEditor: View {
    @Binding var exercises: [StrengthExerciseDraft]

    var body: some View {
        VStack(alignment: .leading, spacing: SharpitSpacing.xs) {
            SharpitFieldLabel(String(localized: "Exercices"))
            ForEach($exercises) { $exercise in
                exerciseCard($exercise)
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
            Button {
                SharpitMotion.run(SharpitMotion.reveal) { exercises.append(StrengthExerciseDraft()) }
            } label: {
                Label("Ajouter un exercice", systemImage: "plus.circle.fill")
                    .font(SharpitTypography.bodyEmphasis)
                    .foregroundStyle(SharpitColor.primary)
                    .frame(maxWidth: .infinity, minHeight: SharpitSpacing.minimumTouchTarget, alignment: .leading)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
        }
        .onAppear {
            // An empty list opens on one row to fill rather than on a button to find.
            if exercises.isEmpty { exercises.append(StrengthExerciseDraft()) }
        }
    }

    private func exerciseCard(_ exercise: Binding<StrengthExerciseDraft>) -> some View {
        VStack(alignment: .leading, spacing: SharpitSpacing.xs) {
            HStack(spacing: SharpitSpacing.xs) {
                TextField("Exercice (ex. : squat)", text: exercise.name)
                    .font(SharpitTypography.bodyEmphasis)
                    .textInputAutocapitalization(.sentences)
                Button(role: .destructive) {
                    let id = exercise.wrappedValue.id
                    SharpitMotion.run(SharpitMotion.reveal) { exercises.removeAll { $0.id == id } }
                } label: {
                    Image(systemName: "minus.circle.fill")
                        .font(.title3)
                        .symbolRenderingMode(.hierarchical)
                        .foregroundStyle(SharpitColor.signalRisk)
                        .frame(width: SharpitSpacing.minimumTouchTarget, height: SharpitSpacing.minimumTouchTarget)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Retirer \(exercise.wrappedValue.name.isEmpty ? "l’exercice" : exercise.wrappedValue.name)")
            }
            Divider()
            Stepper(value: exercise.sets, in: StrengthExerciseDraft.setsRange) {
                Text("\(exercise.wrappedValue.sets) \(exercise.wrappedValue.sets > 1 ? "séries" : "série")")
                    .monospacedDigit()
            }
            Stepper(value: exercise.reps, in: StrengthExerciseDraft.repsRange) {
                Text("\(exercise.wrappedValue.reps) répétitions")
                    .monospacedDigit()
            }
            HStack {
                Text("Charge")
                Spacer()
                TextField("Poids du corps", value: exercise.weightKg, format: .number)
                    .sharpitKeyboard(.decimalPad)
                    .multilineTextAlignment(.trailing)
                    .frame(maxWidth: 140)
                Text("kg")
                    .foregroundStyle(SharpitColor.slate)
            }
        }
        .font(SharpitTypography.body)
    }
}

/// How the plan's forms word a figure.
enum PlannedSessionFormat {
    /// « 45 min », « 1 h 30 », « 2 h ».
    static func duration(_ minutes: Int) -> String {
        SharpitFigureFormat.duration(minutes: Double(minutes))
    }
}
