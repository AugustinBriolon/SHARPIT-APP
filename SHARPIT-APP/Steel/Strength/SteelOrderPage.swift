import SwiftUI

/// What a list of exercises to put in order needs of each.
struct SteelOrderItem: Identifiable, Equatable {
    var id: String
    var name: String
    var catalogId: String?
    var note: String
}

/// The exercises in a column, each moved by its handle. A row touched is gone to; pulled out, it is
/// asked about first. What is `opened` shows its detail under its row, and folds as soon as a row moves.
struct SteelOrderList<Detail: View>: View {
    let items: [SteelOrderItem]
    let move: (_ from: Int, _ to: Int) -> Void
    let touch: (SteelOrderItem) -> Void
    var remove: ((SteelOrderItem) -> Void)?
    var opened: Binding<String?> = .constant(nil)
    @ViewBuilder let detail: (SteelOrderItem) -> Detail

    @Environment(\.dynamicTypeSize) private var typeSize
    private var rowHeight: CGFloat { typeSize.isAccessibilitySize ? 168 : 84 }

    var body: some View {
        SteelDragColumn(items: items, rowHeight: rowHeight, name: { $0.name }, move: move, lifted: { opened.wrappedValue = nil }) { item in
            HStack(spacing: 8) {
                Button { touch(item) } label: { SteelLiftRow(name: item.name, catalogId: item.catalogId, note: item.note) { EmptyView() } }.buttonStyle(.plain)
                if let remove {
                    Button { remove(item) } label: { Image(systemName: "minus").font(.system(size: 15, weight: .semibold)).frame(width: 44, height: 44).contentShape(.circle) }
                        .buttonStyle(.plain).opacity(0.6).accessibilityLabel("Retirer \(item.name)")
                }
            }
            .frame(height: rowHeight)
        } below: { item in
            if opened.wrappedValue == item.id { detail(item).padding(.bottom, 14).transition(.opacity.combined(with: .scale(scale: 0.96, anchor: .top))) }
        }
    }
}

extension SteelOrderList where Detail == EmptyView {
    init(items: [SteelOrderItem], move: @escaping (Int, Int) -> Void, touch: @escaping (SteelOrderItem) -> Void) {
        self.init(items: items, move: move, touch: touch) { _ in EmptyView() }
    }
}

/// The exercises of a session to come: put in order, taken out, added, their sets counted.
struct SteelLiftEditPage: View {
    let small: String
    let tokenProvider: () async throws -> String
    let keep: ([StrengthExerciseDraft]) -> Void

    @State private var exercises: [StrengthExerciseDraft]
    @State private var picked: String?
    @State private var isAdding = false
    @Environment(\.dismiss) private var dismiss
    private let original: [StrengthExerciseDraft]

    init(
        exercises: [StrengthExerciseDraft], small: String, tokenProvider: @escaping () async throws -> String,
        keep: @escaping ([StrengthExerciseDraft]) -> Void
    ) {
        original = exercises
        _exercises = State(initialValue: exercises)
        self.small = small
        self.tokenProvider = tokenProvider
        self.keep = keep
    }

    var body: some View {
        SteelLeaf(small: small) {
            if exercises.isEmpty {
                SteelWordFlow {
                    SteelSentence(String(localized: "Rien encore,"), size: 26)
                    GlassWord(String(localized: "ajoute un exercice.")) { isAdding = true }
                }
                .padding(.top, SharpitSpacing.xs)
            } else {
                SteelSentence(exercises.count == 1 ? String(localized: "Un exercice.") : String(localized: "\(exercises.count) exercices."), size: 26)
                    .frame(minHeight: 44, alignment: .leading).contentTransition(.numericText()).padding(.top, SharpitSpacing.xs)
            }
            SteelOrderList(items: items, move: { from, to in
                exercises.insert(exercises.remove(at: from), at: to)
            }, touch: { item in
                withAnimation(.snappy(duration: 0.32)) { picked = picked == item.id ? nil : item.id }
            }, remove: { item in
                withAnimation(.smooth) { exercises.removeAll { $0.id.uuidString == item.id } }
            }, opened: $picked) { item in
                if let index = exercises.firstIndex(where: { $0.id.uuidString == item.id }) { figures(index) }
            }
            .padding(.top, SharpitSpacing.sm)
            .zIndex(1)
            SteelSoftButton(String(localized: "Ajouter"), symbol: "plus") { isAdding = true }
                .padding(.top, SharpitSpacing.md)
        } action: {
            Button("Garder") {
                keep(exercises)
                dismiss()
            }
            .buttonStyle(.steelTempered)
            .disabled(exercises.isEmpty || exercises == original)
        }
        // The list of the session under way, the same one: there is one way to choose an exercise.
        .sheet(isPresented: $isAdding) {
            ExercisePickerSheet(
                library: StrengthLibraryStore.shared.exercises, title: String(localized: "Ajouter à ta séance"),
                taken: Set(exercises.map { StrengthExerciseKey.of($0.name) }), tokenProvider: tokenProvider
            ) { picks in
                withAnimation(.smooth) { exercises += picks.map(Self.draft) }
            }
        }
        .task { await StrengthLibraryStore.shared.load(tokenProvider: tokenProvider) }
        .onAppear { if exercises.isEmpty { isAdding = true } }
    }

    private var items: [SteelOrderItem] {
        exercises.map { exercise in
            SteelOrderItem(
                id: exercise.id.uuidString, name: exercise.name, catalogId: exercise.exerciseCatalogId,
                note: SteelLiftWords.done(sets: exercise.sets, reps: exercise.reps, seconds: exercise.durationSec, kilograms: exercise.weightKg)
            )
        }
    }

    /// The one touched, its figures under the list where nothing covers them.
    private func figures(_ index: Int) -> some View {
        let exercise = exercises[index]
        let isHeld = (exercise.durationSec ?? 0) > 0 && exercise.reps <= 1
        return VStack(alignment: .leading, spacing: 10) {
            line(String(localized: "Séries"), "\(exercise.sets)") { exercises[index].sets = min(20, max(1, exercise.sets + $0)) }
            if isHeld {
                line(String(localized: "Durée"), PlannedSessionFormat.durationSeconds(exercise.durationSec ?? 30)) { exercises[index].durationSec = min(600, max(5, (exercise.durationSec ?? 30) + $0 * 5)) }
            } else {
                line(String(localized: "Répétitions"), "\(exercise.reps)") { exercises[index].reps = min(100, max(1, exercise.reps + $0)) }
                line(String(localized: "Charge"), exercise.weightKg.map(GuidedStrengthSetTarget.kilograms) ?? "—") { direction in
                    let next = (exercise.weightKg ?? 0) + Double(direction) * 0.5
                    exercises[index].weightKg = next > 0 ? next : nil
                }
            }
        }
    }

    private func line(_ name: String, _ value: String, step: @escaping (Int) -> Void) -> some View {
        SteelItem(name: name) { SteelStepper(name: name, value: value) { direction in withAnimation(.snappy(duration: 0.16)) { step(direction) } } }
    }

    /// Opens on what the athlete last did of it, else three sets of ten.
    static func draft(_ pick: ExercisePick) -> StrengthExerciseDraft {
        let last = pick.history?.last
        let seconds = last?.durationSec.flatMap { $0 > 0 && (last?.reps ?? 0) <= 1 ? $0 : nil }
        return StrengthExerciseDraft(name: pick.name, sets: last?.sets ?? 3, reps: seconds == nil ? last?.reps ?? 10 : 0, weightKg: last?.weightKg, durationSec: seconds, notes: pick.note)
    }
}
