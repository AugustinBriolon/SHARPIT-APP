import SwiftUI

/// Everything a session to come holds, a line a thing, as a session done is corrected. It starts from what
/// the page shows, a change not yet kept included.
struct SteelWholeSessionPage: View {
    let item: V1PlannedSessionItem
    let original: PlannedSessionDraft
    let tokenProvider: () async throws -> String
    let keep: (PlannedSessionDraft) -> Void

    @State private var draft: PlannedSessionDraft
    @State private var asking: Word?
    @State private var inner: Inner?
    private let shown: PlannedSessionDraft
    @Environment(\.dismiss) private var dismiss

    /// What opens a panel of its own.
    private enum Word { case day, hour, length }

    private enum Inner: String, Identifiable {
        case steps, exercises
        var id: Self { self }
    }

    init(
        item: V1PlannedSessionItem, original: PlannedSessionDraft, shown: PlannedSessionDraft,
        tokenProvider: @escaping () async throws -> String, keep: @escaping (PlannedSessionDraft) -> Void
    ) {
        self.item = item
        self.original = original
        self.shown = shown
        self.tokenProvider = tokenProvider
        self.keep = keep
        _draft = State(initialValue: shown)
    }

    var body: some View {
        // Asked in the words of a new session: the server wants the déroulé of a sport it is given.
        let kept = SteelSessionWords.told(draft, from: original), missing = kept.missingRequirement(editing: original)
        SteelLeaf(small: String(localized: "Modifier la séance")) {
            title.padding(.top, SharpitSpacing.xs)
            VStack(alignment: .leading, spacing: 0) { moment }.padding(.top, SharpitSpacing.md)
            if draft.isStrength { SteelPart(title: String(localized: "Tes exercices")) { lifts } } else { SteelPart(title: String(localized: "Le déroulé")) { course } }
            if let missing { Text(missing).font(SteelType.label).foregroundStyle(SharpitColor.slate).padding(.top, SharpitSpacing.md) }
        } action: {
            if draft != original {
                Button("Garder") {
                    keep(kept)
                    dismiss()
                }
                .buttonStyle(.steelTempered)
                .disabled(missing != nil)
            }
        }
        .interactiveDismissDisabled(draft != shown)
        .steelSheet(item: $inner) { inner in
            switch inner {
            case .exercises: SteelLiftEditPage(exercises: draft.exercises, small: String(localized: "Tes exercices"), tokenProvider: tokenProvider) { draft.exercises = $0 }
            case .steps:
                let edit = edit
                SteelStepsPage(edit: edit, small: edit.name) { steps in
                    edit.change(steps)
                    draft = edit.draft
                }
            }
        }
    }

    /// The session as this page has it, for the page of its steps.
    private var edit: SteelSessionEdit {
        let edit = SteelSessionEdit(item: item)
        edit.draft = draft
        return edit
    }

    private var title: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            TextField("Titre", text: $draft.title, prompt: Text(draft.sport.label).foregroundStyle(SteelColor.prompt), axis: .vertical)
                .font(SteelType.font(26, weight: .semibold, relativeTo: .title2)).tracking(-0.4).lineLimit(1...3)
            Image(systemName: "pencil").font(.system(size: 15, weight: .semibold)).foregroundStyle(SharpitColor.slate).accessibilityHidden(true)
        }
    }

    // MARK: - What and when

    @ViewBuilder
    private var moment: some View {
        SteelItem(name: String(localized: "Sport")) {
            GlassMenu(draft.sport.label.lowercasedFirst, size: 16, sign: .init(symbol: draft.sport.steelSymbol, ink: draft.sport.steelInk), choices: PlannedSessionDraft.sports.map { sport in
                SteelChoice(title: sport.label, isChosen: sport == draft.sport) { withAnimation(.snappy) { change(to: sport) } }
            })
        }
        SteelItem(name: String(localized: "Jour")) {
            GlassWord(SteelNewSessionPage.dayName(draft.day), size: 16) { asking = .day }
                .steelPopover(isPresented: asks(.day), width: 340) {
                    DatePicker("Le jour", selection: Binding(get: { draft.day }, set: { draft.day = Calendar.current.startOfDay(for: $0) }), displayedComponents: .date)
                        .datePickerStyle(.graphical).labelsHidden().environment(\.locale, AppLanguage.locale).padding(12)
                }
        }
        SteelItem(name: String(localized: "Heure")) {
            GlassWord(draft.startTime.map(SteelMomentLines.hour(of:)) ?? String(localized: "Sans heure").lowercasedFirst, size: 16) { asking = .hour }
                .steelPopover(isPresented: asks(.hour), width: 260) { hours }
        }
        SteelItem(name: String(localized: "Durée")) {
            GlassWord(draft.durationMin.map(SteelWords.duration) ?? String(localized: "combien ?"), size: 16) { asking = .length }
                .steelRule(
                    String(localized: "Durée"), value: Binding(get: { draft.durationMin ?? PlannedSessionDraft.defaultDurationMin }, set: { draft.durationMin = $0 }),
                    in: ActivityDraft.durationRange, unit: .minutes, isPresented: asks(.length)
                )
        }
        SteelItem(name: String(localized: "Intensité")) {
            GlassMenu(draft.intensity.map(SteelNewSessionPage.word) ?? String(localized: "Non précisée").lowercasedFirst, size: 16, choices: PlannedSessionIntensity.allCases.map { intensity in
                SteelChoice(title: SteelNewSessionPage.word(intensity).capitalizedStart, isChosen: intensity == draft.intensity) { withAnimation(.snappy) { draft.intensity = intensity } }
            } + [SteelChoice(title: String(localized: "Non précisée"), isChosen: draft.intensity == nil) { withAnimation(.snappy) { draft.intensity = nil } }])
        }
        Toggle(isOn: $draft.isKey) { Text("Séance clé").font(SteelType.row).tracking(-0.4) }.toggleStyle(.steel).frame(minHeight: 48)
    }

    private var hours: some View {
        VStack(spacing: 0) {
            DatePicker("Heure", selection: Binding(
                get: { draft.startTime ?? Calendar.current.date(bySettingHour: 18, minute: 0, second: 0, of: draft.day) ?? draft.day }, set: { draft.startTime = $0 }
            ), displayedComponents: .hourAndMinute)
                .datePickerStyle(.wheel).labelsHidden().environment(\.locale, AppLanguage.locale).padding(.horizontal, 12)
            if draft.startTime != nil {
                Button("Sans heure") {
                    asking = nil
                    withAnimation(.snappy) { draft.startTime = nil }
                }
                .font(SteelType.label).padding(.bottom, 16)
            }
        }
    }

    private func asks(_ word: Word) -> Binding<Bool> {
        Binding(get: { asking == word }, set: { if !$0, asking == word { asking = nil } })
    }

    /// What was written for a sport says nothing of another; it comes back with it.
    private func change(to sport: V1ActivityType) {
        draft.changeSport(to: sport, from: original)
        if sport == original.sport { draft.description = original.description } else if draft.description == original.description { draft.description = "" }
    }

    // MARK: - What it holds

    @ViewBuilder
    private var course: some View {
        if draft.sport == original.sport {
            if draft.steps != nil {
                SteelSoftButton(String(localized: "Changer les étapes"), symbol: "list.bullet") { inner = .steps }.padding(.top, SharpitSpacing.md)
            } else if original.hasStructuredSteps {
                note(String(localized: "Les étapes détaillées du coach restent telles quelles."))
            }
        } else if original.hasStructuredSteps {
            note(String(localized: "Changer de sport retire les étapes détaillées du coach."))
        }
        TextField("Ce que tu veux garder en tête", text: $draft.description, prompt: Text("Ce que tu veux garder en tête").foregroundStyle(SteelColor.prompt), axis: .vertical)
            .font(SteelType.label).lineLimit(3...8).padding(18).steelTile(in: .rect(cornerRadius: SharpitRadius.large)).padding(.top, SharpitSpacing.md)
    }

    private func note(_ text: String) -> some View {
        Text(text).font(SteelType.note).foregroundStyle(SharpitColor.slate).fixedSize(horizontal: false, vertical: true).padding(.top, SharpitSpacing.sm)
    }

    @ViewBuilder
    private var lifts: some View {
        ForEach(draft.exercises.filter(\.isNamed)) { exercise in
            SteelLiftRow(name: exercise.name, catalogId: exercise.exerciseCatalogId, note: SteelLiftWords.load(exercise)) { SteelItemValue(text: SteelLiftWords.dose(exercise)) }
        }
        SteelSoftButton(draft.exercises.isEmpty ? String(localized: "Choisir les exercices") : String(localized: "Les changer"), symbol: draft.exercises.isEmpty ? "plus" : nil) { inner = .exercises }
            .padding(.top, SharpitSpacing.md)
    }
}

/// A session in words, for the server, which asks for them where no step is written.
enum SteelSessionWords {
    /// « 45 min, au seuil »: the length and the intensity.
    static func told(_ draft: PlannedSessionDraft) -> String {
        "\(SteelWords.longDuration(draft.durationMin ?? PlannedSessionDraft.defaultDurationMin)), \(SteelNewSessionPage.word(draft.intensity))"
    }

    /// The draft as it leaves: a session given another sport is told in words unless the athlete wrote some.
    static func told(_ draft: PlannedSessionDraft, from original: PlannedSessionDraft) -> PlannedSessionDraft {
        guard draft.sport != original.sport, !draft.isStrength, draft.steps?.isEmpty ?? true,
              draft.description.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return draft }
        var draft = draft
        draft.description = told(draft)
        return draft
    }
}
