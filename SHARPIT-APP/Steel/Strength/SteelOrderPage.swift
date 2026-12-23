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

    @State private var held: String?
    /// Where the row was taken from, and where it stands now: the list the finger began on is not read
    /// again before it lifts.
    @State private var grabbed = 0
    @State private var seat = 0
    @State private var pull: CGFloat = 0
    @GestureState private var isGripping = false

    @Environment(\.dynamicTypeSize) private var typeSize
    private var rowHeight: CGFloat { typeSize.isAccessibilitySize ? 168 : 84 }

    var body: some View {
        VStack(spacing: 0) {
            ForEach(items) { item in
                let isHeld = held == item.id
                HStack(spacing: 8) {
                    Button { touch(item) } label: { SteelLiftRow(name: item.name, catalogId: item.catalogId, note: item.note) { EmptyView() } }.buttonStyle(.plain)
                    if let remove {
                        Button { remove(item) } label: { Image(systemName: "minus").font(.system(size: 15, weight: .semibold)).frame(width: 44, height: 44).contentShape(.circle) }
                            .buttonStyle(.plain).opacity(0.6).accessibilityLabel("Retirer \(item.name)")
                    }
                    Image(systemName: "line.3.horizontal").font(.system(size: 18, weight: .medium)).opacity(isHeld ? 1 : 0.45)
                        .frame(width: 44, height: rowHeight).contentShape(.rect)
                        // Ahead of the page's own scroll, which would take a finger going down.
                        .highPriorityGesture(grip(item.id))
                        .accessibilityLabel("Déplacer \(item.name)")
                        .accessibilityAdjustableAction { shift(item.id, by: $0 == .increment ? 1 : -1) }
                        .padding(.trailing, -10)
                }
                .frame(height: rowHeight)
                .padding(.horizontal, 12)
                .background { if isHeld { Color.clear.glassEffect(.regular, in: .rect(cornerRadius: 28)) } }
                .padding(.horizontal, -12)
                .scaleEffect(isHeld ? 1.03 : 1)
                .offset(y: isHeld ? pull : 0)
                .zIndex(isHeld ? 3 : 0)
                if opened.wrappedValue == item.id { detail(item).padding(.bottom, 14).transition(.opacity.combined(with: .scale(scale: 0.96, anchor: .top))) }
            }
        }
        // Let go or taken away by a call, the row lands either way.
        .onChange(of: isGripping) { _, isGripping in if !isGripping { drop() } }
    }

    private func drop() { withAnimation(.spring(duration: 0.4, bounce: 0.2)) { held = nil; pull = 0 } }

    private func shift(_ id: String, by direction: Int) {
        guard let at = items.firstIndex(where: { $0.id == id }), items.indices.contains(at + direction) else { return }
        withAnimation(.snappy) { move(at, at + direction) }
    }

    private func grip(_ id: String) -> some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .global)
            .updating($isGripping) { _, isGripping, _ in isGripping = true }
            .onChanged { finger in
                if held == nil {
                    guard let at = items.firstIndex(where: { $0.id == id }) else { return }
                    SharpitHaptics.prepare()
                    (grabbed, seat) = (at, at)
                    withAnimation(.snappy(duration: 0.2)) { held = id; opened.wrappedValue = nil }
                }
                let wanted = min(items.count - 1, max(0, grabbed + Int((finger.translation.height / rowHeight).rounded())))
                if wanted != seat {
                    SharpitHaptics.play(.notch(major: false))
                    withAnimation(.snappy(duration: 0.24)) { move(seat, wanted) }
                    seat = wanted
                }
                pull = finger.translation.height - CGFloat(wanted - grabbed) * rowHeight
            }
    }
}

extension SteelOrderList where Detail == EmptyView {
    init(items: [SteelOrderItem], move: @escaping (Int, Int) -> Void, touch: @escaping (SteelOrderItem) -> Void) {
        self.init(items: items, move: move, touch: touch) { _ in EmptyView() }
    }
}

/// The exercises of the session being done.
struct SteelOrderPage: View {
    let workout: SteelWorkout
    let small: String
    let go: (String) -> Void
    let stop: () -> Void
    @State private var isAdding = false
    @Namespace private var doors

    var body: some View {
        SteelLeaf(small: small, back: String(localized: "La séance")) {
            SteelSentence(String(localized: "Fais-les glisser."), size: 26).frame(minHeight: 44, alignment: .leading).padding(.top, 8)
            SteelOrderList(items: items, move: workout.move) { go($0.name) }.padding(.top, 14).zIndex(1)
            HStack(spacing: 10) {
                SteelSoftButton(String(localized: "Ajouter"), symbol: "plus") { isAdding = true }.matchedTransitionSource(id: "add", in: doors)
                SteelSoftButton(String(localized: "Arrêter la séance"), action: stop)
            }
            .padding(.top, 20)
        }
        .fullScreenCover(isPresented: $isAdding) {
            SteelPickerPage(taken: Set(items.map { StrengthExerciseKey.of($0.name) }), tokenProvider: workout.finish.tokenProvider) { workout.add($0) }
                .navigationTransition(.zoom(sourceID: "add", in: doors))
        }
    }

    private var items: [SteelOrderItem] {
        workout.groups.map { group in
            SteelOrderItem(
                id: group.id, name: group.name, catalogId: group.exerciseCatalogId,
                note: GuidedStrengthReadout.setsLine(done: group.doneCount(in: workout.session.targets), total: group.indices.count)
            )
        }
    }
}

/// The exercises of a session to come: put in order, taken out, added, their sets counted.
struct SteelLiftEditPage: View {
    let small: String
    let back: String
    let tokenProvider: () async throws -> String
    let keep: ([StrengthExerciseDraft]) -> Void

    @State private var exercises: [StrengthExerciseDraft]
    @State private var picked: String?
    @State private var isAdding = false
    @Namespace private var doors
    @Environment(\.dismiss) private var dismiss
    private let original: [StrengthExerciseDraft]

    init(
        exercises: [StrengthExerciseDraft], small: String, back: String, tokenProvider: @escaping () async throws -> String,
        keep: @escaping ([StrengthExerciseDraft]) -> Void
    ) {
        original = exercises
        _exercises = State(initialValue: exercises)
        self.small = small
        self.back = back
        self.tokenProvider = tokenProvider
        self.keep = keep
    }

    var body: some View {
        SteelLeaf(small: small, back: back) {
            if exercises.isEmpty {
                SteelWordFlow {
                    SteelSentence(String(localized: "Rien encore,"), size: 26)
                    GlassWord(String(localized: "ajoute un exercice.")) { isAdding = true }
                }
                .padding(.top, 8)
            } else {
                SteelSentence(exercises.count == 1 ? String(localized: "Un exercice.") : String(localized: "\(exercises.count) exercices."), size: 26)
                    .frame(minHeight: 44, alignment: .leading).contentTransition(.numericText()).padding(.top, 8)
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
            .padding(.top, 10)
            .zIndex(1)
            SteelSoftButton(String(localized: "Ajouter"), symbol: "plus") { isAdding = true }
                .matchedTransitionSource(id: "add", in: doors).padding(.top, 18)
        } action: {
            Button("Garder") {
                keep(exercises)
                dismiss()
            }
            .buttonStyle(.steelTempered)
            .disabled(exercises.isEmpty || exercises == original)
        }
        .fullScreenCover(isPresented: $isAdding) {
            SteelPickerPage(taken: Set(exercises.map { StrengthExerciseKey.of($0.name) }), tokenProvider: tokenProvider) { picks in
                withAnimation(.smooth) { exercises += picks.map(Self.draft) }
            }
            .navigationTransition(.zoom(sourceID: "add", in: doors))
        }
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
