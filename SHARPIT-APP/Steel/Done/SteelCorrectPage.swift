import SwiftUI

/// A session done, corrected: a line a thing, its value in glass where it is chosen, in a tile where it is typed.
/// It leaves on the touch; what the server refuses is said by the app. The effort and the feeling are answered on
/// the session's own page, never twice.
struct SteelCorrectPage: View {
    let store: SteelDoneStore

    @State private var draft: ActivityDraft
    private let original: ActivityDraft
    @State private var asking: Word?
    @State private var isLifting = false
    @Environment(\.dismiss) private var dismiss

    /// What opens a panel of its own.
    private enum Word { case day, hour, length }

    init(store: SteelDoneStore, detail: V1ActivityDetail) {
        self.store = store
        original = ActivityDraft(detail: detail)
        _draft = State(initialValue: original)
    }

    var body: some View {
        SteelLeaf(small: String(localized: "Corriger la séance")) {
            title.padding(.top, SharpitSpacing.xs)
            VStack(alignment: .leading, spacing: 0) { moment }.padding(.top, SharpitSpacing.md)
            if draft.measuresDistance || draft.measuresElevation || draft.measuresHeartRate { SteelPart(title: String(localized: "Ses chiffres")) { figures } }
            if draft.isStrength { SteelPart(title: String(localized: "Tes exercices")) { lifts } }
            SteelPart(title: String(localized: "Notes")) {
                TextField("Ce qu’il faut retenir de la séance", text: $draft.notes, prompt: Text("Ce qu’il faut retenir de la séance").foregroundStyle(SteelColor.prompt), axis: .vertical)
                    .font(SteelType.label).lineLimit(3...8).padding(18).steelTile(in: .rect(cornerRadius: SharpitRadius.large)).padding(.top, SharpitSpacing.sm)
            }
            if let missing = draft.missingRequirement { Text(missing).font(SteelType.label).foregroundStyle(SharpitColor.slate).padding(.top, SharpitSpacing.md) }
        } action: {
            // Nothing to keep until something changes: greyed, it only covered the page.
            if draft != original {
                Button("Garder") {
                    store.correct(draft)
                    dismiss()
                }
                .buttonStyle(.steelTempered)
                .disabled(draft.missingRequirement != nil)
            }
        }
        // A half-made correction is not thrown away by a swipe.
        .interactiveDismissDisabled(draft != original)
        .steelSheet(isPresented: $isLifting) {
            SteelLiftEditPage(exercises: draft.exercises, small: String(localized: "Tes exercices"), tokenProvider: store.desk.tokenProvider) { draft.exercises = $0 }
        }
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
            GlassMenu(draft.sport.label.lowercasedFirst, size: 16, sign: .init(symbol: draft.sport.steelSymbol, ink: draft.sport.steelInk), choices: ActivityDraft.sports.map { sport in
                SteelChoice(title: sport.label, isChosen: sport == draft.sport) { withAnimation(.snappy) { draft.sport = sport } }
            })
        }
        SteelItem(name: String(localized: "Jour")) {
            GlassWord(SteelNewSessionPage.dayName(draft.date), size: 16) { asking = .day }
                .steelPopover(isPresented: asks(.day), width: 340) {
                    DatePicker("Le jour", selection: $draft.date, in: ...Date.now, displayedComponents: .date)
                        .datePickerStyle(.graphical).labelsHidden().environment(\.locale, AppLanguage.locale).padding(12)
                }
        }
        SteelItem(name: String(localized: "Début")) {
            GlassWord(SteelMomentLines.hour(of: draft.date), size: 16) { asking = .hour }
                .steelPopover(isPresented: asks(.hour), width: 260) {
                    DatePicker("Début", selection: $draft.date, in: ...Date.now, displayedComponents: .hourAndMinute)
                        .datePickerStyle(.wheel).labelsHidden().environment(\.locale, AppLanguage.locale).padding(.horizontal, 12)
                }
        }
        SteelItem(name: String(localized: "Durée")) {
            GlassWord(draft.durationMin.map(SteelWords.duration) ?? String(localized: "combien ?"), size: 16) { asking = .length }
                .steelRule(
                    String(localized: "Durée"), value: Binding(get: { draft.durationMin ?? 45 }, set: { draft.durationMin = $0 }),
                    in: ActivityDraft.durationRange, unit: .minutes, isPresented: asks(.length)
                )
        }
    }

    private func asks(_ word: Word) -> Binding<Bool> {
        Binding(get: { asking == word }, set: { if !$0, asking == word { asking = nil } })
    }

    // MARK: - Figures

    @ViewBuilder
    private var figures: some View {
        if draft.measuresDistance {
            typed(String(localized: "Distance"), $draft.distanceText, unit: draft.distanceUnit)
            if let rate = draft.sport == .bike ? draft.speedText : draft.paceText {
                SteelItem(draft.sport == .bike ? String(localized: "Vitesse") : String(localized: "Allure"), rate)
            }
        }
        if draft.measuresElevation { typed(String(localized: "Dénivelé"), $draft.elevationText, unit: "m", keyboard: .numberPad) }
        if draft.measuresHeartRate { typed(String(localized: "Cœur, en moyenne"), $draft.avgHrText, unit: "bpm", keyboard: .numberPad) }
    }

    /// Printed on a watch or a machine, it is typed as printed.
    private func typed(_ name: String, _ text: Binding<String>, unit: String, keyboard: UIKeyboardType = .decimalPad) -> some View {
        SteelItem(name: name) {
            HStack(spacing: 6) {
                TextField(name, text: text, prompt: Text(verbatim: "—").foregroundStyle(SteelColor.prompt))
                    .keyboardType(keyboard).multilineTextAlignment(.trailing).font(SteelType.row).monospacedDigit().frame(minWidth: 44, maxWidth: 76)
                Text(verbatim: unit).font(SteelType.note).foregroundStyle(SharpitColor.slate)
            }
            .padding(.horizontal, 14).frame(minHeight: 40).steelTile()
            .fixedSize(horizontal: true, vertical: false)
        }
    }

    // MARK: - Strength

    @ViewBuilder
    private var lifts: some View {
        ForEach(draft.exercises.filter(\.isNamed)) { exercise in
            SteelLiftRow(name: exercise.name, catalogId: exercise.exerciseCatalogId, note: SteelLiftWords.load(exercise)) { SteelItemValue(text: SteelLiftWords.dose(exercise)) }
        }
        SteelSoftButton(draft.exercises.isEmpty ? String(localized: "Choisir les exercices") : String(localized: "Les changer"), symbol: draft.exercises.isEmpty ? "plus" : nil) { isLifting = true }
            .padding(.top, SharpitSpacing.md)
    }
}
