import SwiftUI

/// One exercise being done. Its sets are steel balls, bare to do, tempered once done; the sentence says
/// the one in hand, and its two glass words are set on a rule.
struct SteelSetPage: View {
    let workout: SteelWorkout
    let openCoach: (() -> Void)?
    let close: () -> Void

    @State private var ruling: Figure?
    @State private var inner: Inner?
    @State private var isGivingUp = false
    @State private var removing: String?
    @State private var now = Date.now
    @Namespace private var doors
    @Environment(GuidedWorkoutDock.self) private var dock: GuidedWorkoutDock?

    /// The figure of the set being slid on its rule.
    private enum Figure { case reps, load, length }

    enum Inner: Identifiable, Hashable {
        case exercise(String), order, add, replace, heart
        var id: Self { self }
    }

    var body: some View {
        leaf
        .fullScreenCover(item: $inner) { page($0).navigationTransition(.zoom(sourceID: source(of: $0), in: doors)) }
        .alert("Arrêter la séance ?", isPresented: $isGivingUp) {
            if workout.session.completedCount > 0 { Button("Garder ce qui est fait") { withAnimation(.smooth) { workout.end() } } }
            Button("Tout effacer", role: .destructive) { giveUp() }
            Button("Continuer la séance", role: .cancel) {}
        } message: {
            Text(workout.session.completedCount == 0 ? "Rien ne sera enregistré." : "Tout effacer, c’est perdre les séries déjà faites.")
        }
        .alert(removing.map { String(localized: "Retirer « \($0) » ?") } ?? "", isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } })) {
            Button("Retirer", role: .destructive) { if let removing { withAnimation(.smooth) { workout.remove(removing) } } }
            Button("Annuler", role: .cancel) {}
        } message: {
            Text("Ses séries disparaissent de la séance, faites ou non.")
        }
        .onAppear { if workout.groups.isEmpty { inner = .add } }
        .task {
            // The minutes at the head of the page.
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(15))
                now = .now
            }
        }
    }

    private var leaf: some View {
        SteelLeaf(small: place(at: now), back: String(localized: "La séance"), close: close, openCoach: openCoach) {
            if let group = workout.shown {
                name(group).padding(.top, 8)
                figure(group)
                balls.padding(.top, 2)
                sentence(group).padding(.top, 16)
                foot(group).padding(.top, 20)
            } else {
                SteelWordFlow {
                    SteelSentence(String(localized: "Ta séance est vide,"), size: 30)
                    GlassWord(String(localized: "ajoute un exercice."), size: 30) { inner = .add }
                }
                .padding(.top, 14)
            }
        } action: {
            action.disabled(workout.shown == nil)
        }
    }

    private func giveUp() {
        workout.leave()
        dock?.end()
    }

    // MARK: - Head

    /// « Exercice 4 sur 8, depuis 21 min ».
    private func place(at date: Date) -> String {
        let groups = workout.groups
        let minutes = Int(workout.session.elapsed(at: date) / 60)
        if workout.session.isPaused { return String(localized: "En pause, à \(SteelWords.duration(minutes))") }
        guard let at = groups.firstIndex(where: { $0.id == workout.shown?.id }) else { return workout.session.title }
        return minutes < 1
            ? String(localized: "Exercice \(at + 1) sur \(groups.count)")
            : String(localized: "Exercice \(at + 1) sur \(groups.count), depuis \(SteelWords.duration(minutes))")
    }

    private func name(_ group: GuidedStrengthExerciseGroup) -> some View {
        HStack(alignment: .center, spacing: 12) {
            Button { inner = .exercise(group.name) } label: {
                SteelSentence(SteelLiftWords.name(group.name), size: SteelLiftWords.name(group.name).count > 22 ? 25 : 30).multilineTextAlignment(.leading).contentShape(.rect)
            }
            .buttonStyle(.plain)
            .matchedTransitionSource(id: "name", in: doors)
            .accessibilityHint("Comment faire, ton évolution, les muscles")
            Spacer(minLength: 0)
            SteelMore(choices: menu(group)).matchedTransitionSource(id: "menu", in: doors)
        }
    }

    @ViewBuilder
    private func figure(_ group: GuidedStrengthExerciseGroup) -> some View {
        ZStack {
            if let key = ExerciseMotionLibrary.key(catalogId: group.exerciseCatalogId, name: group.name) {
                SteelExerciseFigure(key: key)
            } else {
                // An exercise of the athlete's own, which no movement draws.
                SteelEngraving(mark: .symbol("dumbbell.fill"), ink: .plum, isLit: true, size: 96)
            }
        }
        .frame(height: 300)
        .frame(maxWidth: .infinity)
        .padding(.horizontal, -24)
        .transition(.opacity)
    }

    // MARK: - Sets

    private var balls: some View {
        let sets = workout.sets
        let inHand = workout.inHand?.id
        return ScrollViewReader { reader in
            ScrollView(.horizontal) {
                HStack(spacing: 0) {
                    ForEach(sets) { set in
                        SteelSetBall(set: set, isInHand: set.id == inHand, kinds: set.id == inHand ? kinds : []) {
                            withAnimation(.snappy) { workout.pick(set.id) }
                        }
                        .containerRelativeFrame(.horizontal) { width, _ in max(74, width / Double(min(5, max(sets.count, 4)))) }
                        .id(set.id)
                    }
                }
                .frame(minWidth: 0, maxWidth: .infinity)
            }
            .scrollIndicators(.hidden)
            .scrollDisabled(sets.count <= 5)
            .scrollClipDisabled()
            .onChange(of: inHand, initial: true) { _, id in if let id { withAnimation(.smooth) { reader.scrollTo(id, anchor: .center) } } }
        }
        .padding(.horizontal, -8)
    }

    private var kinds: [SteelChoice] {
        guard let set = workout.inHand else { return [] }
        func choice(_ title: String, _ effect: String? = nil, isChosen: Bool = false, _ act: @escaping () -> Void) -> SteelChoice {
            SteelChoice(title: title, effect: effect, isChosen: isChosen) { withAnimation(.snappy) { act() } }
        }
        var choices = StrengthSetKind.allCases.map { kind in
            choice(kind.label, Self.effect(of: kind), isChosen: set.kind == kind) { workout.set(kind: kind, of: set.id) }
        }
        choices.append(choice(set.isHold ? String(localized: "Compter en répétitions") : String(localized: "Compter en temps")) { workout.count(inTime: !set.isHold, set.id) })
        if workout.session.canRemoveSet(id: set.id) { choices.append(choice(String(localized: "Retirer cette série")) { workout.removeSet(set.id) }) }
        return choices
    }

    private static func effect(of kind: StrengthSetKind) -> String? {
        switch kind {
        case .warmup: String(localized: "Ne compte pas dans le total")
        case .drop: String(localized: "On baisse le poids sans repos")
        case .working, .failure: nil
        }
    }

    // MARK: - The sentence

    @ViewBuilder
    private func sentence(_ group: GuidedStrengthExerciseGroup) -> some View {
        if let set = workout.inHand {
            SteelWordFlow {
                SteelSentence(String(localized: "Série \(set.setNumber) :"), size: 26).contentTransition(.numericText())
                if set.isHold {
                    GlassWord(PlannedSessionFormat.durationSeconds(set.loggedDurationSec ?? 30) + (set.perSide ? "" : ".")) { ruling = .length }
                        .steelRule(String(localized: "Durée"), value: seconds(of: set), in: 1...120, unit: .fiveSeconds, isPresented: isRuling(.length))
                    if set.perSide { SteelSentence(String(localized: "par côté."), size: 26) }
                } else {
                    GlassWord(String(localized: "\(set.loggedReps) fois")) { ruling = .reps }
                        .steelRule(String(localized: "Répétitions"), value: reps(of: set), in: 1...100, isPresented: isRuling(.reps))
                    if set.perSide { SteelSentence(String(localized: "par côté"), size: 26) }
                    let kilograms = set.loggedWeightKg ?? 0
                    if kilograms > 0 { SteelSentence(SteelWords.at, size: 26) }
                    // One word whatever the load: its rule stays open as it leaves zero.
                    GlassWord(kilograms > 0 ? GuidedStrengthSetTarget.kilograms(kilograms) + "." : String(localized: "sans charge.")) { ruling = .load }
                        .steelRule(String(localized: "Charge"), value: load(of: set), in: 0...600, unit: .halfKilogram, isPresented: isRuling(.load))
                }
            }
        } else {
            SteelSentence(GuidedStrengthReadout.setsLine(done: group.doneCount(in: workout.session.targets), total: group.indices.count).capitalizedStart + ".", size: 26)
        }
    }

    private func isRuling(_ figure: Figure) -> Binding<Bool> {
        Binding(get: { ruling == figure }, set: { if !$0, ruling == figure { ruling = nil } })
    }

    private func reps(of set: GuidedStrengthSetTarget) -> Binding<Int> {
        Binding(get: { set.loggedReps }, set: { workout.set(reps: $0, of: set.id) })
    }

    private func load(of set: GuidedStrengthSetTarget) -> Binding<Int> {
        Binding(get: { Int(((set.loggedWeightKg ?? 0) * 2).rounded()) }, set: { workout.set(kilograms: Double($0) / 2, of: set.id) })
    }

    private func seconds(of set: GuidedStrengthSetTarget) -> Binding<Int> {
        Binding(get: { Int((Double(set.loggedDurationSec ?? 30) / 5).rounded()) }, set: { workout.set(seconds: $0 * 5, of: set.id) })
    }

    // MARK: - Foot

    private func foot(_ group: GuidedStrengthExerciseGroup) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                SteelHeartWord(monitor: workout.heart) { inner = .heart }.matchedTransitionSource(id: "heart", in: doors)
                Spacer(minLength: 0)
                if let rest = workout.rest {
                    GlassWord(String(localized: "Retour au repos"), size: 17) { withAnimation(.smooth) { workout.isLookingAway = false } }
                        .disabled(rest.held != nil)
                } else if let next = workout.next, next.id != group.id {
                    Button { withAnimation(.smooth(duration: 0.35)) { workout.go(to: next.name) } } label: {
                        HStack(spacing: 6) {
                            Text("Puis \(SteelLiftWords.name(next.name).lowercasedFirst), \(dose(of: next))").multilineTextAlignment(.trailing)
                            Image(systemName: "chevron.right").font(.system(size: 11, weight: .semibold)).opacity(0.7)
                        }
                        .frame(minHeight: 44)
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                }
            }
            .font(SteelType.note)
            .opacity(0.86)
            ForEach([group.notes, StrengthLibraryStore.shared.athleteNote(of: group.name)].compactMap(\.self).filter { !$0.isEmpty }, id: \.self) { note in
                Text(note).font(SteelType.label).lineSpacing(2).opacity(0.82).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func dose(of group: GuidedStrengthExerciseGroup) -> String {
        guard let first = group.indices.first.map({ workout.session.targets[$0] }) else { return "" }
        return SteelLiftWords.dose(sets: group.indices.count, reps: first.isHold ? 0 : first.loggedReps, seconds: first.isHold ? first.loggedDurationSec : nil)
    }

    // MARK: - Bar

    @ViewBuilder
    private var action: some View {
        if workout.session.isPaused {
            Button("Reprendre") { withAnimation(.smooth) { workout.togglePause() } }.buttonStyle(.steelTempered)
        } else if let set = workout.inHand {
            if set.isDone {
                Button("Pas encore faite") { withAnimation(.snappy) { workout.undo(set.id) } }.buttonStyle(.steelCold)
            } else {
                Button(set.isHold ? "Commencer" : "Série faite") { withAnimation(.spring(duration: 0.5, bounce: 0.2)) { workout.act() } }.buttonStyle(.steelTempered)
            }
        } else if let next = workout.next {
            Button("Exercice suivant") { withAnimation(.smooth(duration: 0.35)) { workout.go(to: next.name) } }.buttonStyle(.steelTempered)
        } else {
            Button("Terminer") { withAnimation(.smooth) { workout.end() } }.buttonStyle(.steelTempered).disabled(workout.session.completedCount == 0)
        }
    }

    // MARK: - More

    private func menu(_ group: GuidedStrengthExerciseGroup) -> [SteelChoice] {
        func choice(_ title: String, _ effect: String? = nil, _ act: @escaping () -> Void) -> SteelChoice {
            SteelChoice(title: title, effect: effect, action: act)
        }
        return [
            choice(String(localized: "Une série de plus")) { withAnimation(.snappy) { workout.addSet() } },
            choice(String(localized: "Un autre à la place"), String(localized: "Tes séries restent")) { inner = .replace },
            choice(String(localized: "Retirer cet exercice")) { removing = group.name },
            choice(String(localized: "Tous les exercices"), String(localized: "En ajouter, changer l’ordre")) { inner = .order },
            choice(workout.session.isPaused ? String(localized: "Reprendre") : String(localized: "Mettre en pause")) { withAnimation(.smooth) { workout.togglePause() } },
            SteelChoice(title: String(localized: "Arrêter la séance"), isDestructive: true) { isGivingUp = true },
        ]
    }

    private func source(of inner: Inner) -> String {
        switch inner {
        case .exercise: "name"
        case .heart: "heart"
        default: "menu"
        }
    }

    @ViewBuilder
    private func page(_ inner: Inner) -> some View {
        let token = workout.finish.tokenProvider
        switch inner {
        case .exercise(let name):
            SteelExercisePage(name: name, catalogId: workout.groups.first { $0.name == name }?.exerciseCatalogId, back: String(localized: "La séance"), tokenProvider: token)
        case .order:
            SteelOrderPage(workout: workout, small: String(localized: "\(workout.session.title), les exercices")) { name in
                workout.go(to: name)
                self.inner = nil
            } stop: {
                self.inner = nil
                isGivingUp = true
            }
        case .add:
            SteelPickerPage(taken: taken, tokenProvider: token) { workout.add($0) }
        case .replace:
            SteelPickerPage(taken: taken, isReplacing: true, tokenProvider: token) { picks in if let pick = picks.first { workout.replaceShown(with: pick) } }
        case .heart: SteelSensorPage(monitor: workout.heart)
        }
    }

    private var taken: Set<String> { Set(workout.groups.map { StrengthExerciseKey.of($0.name) }) }
}

/// A set as a ball: what it asks written on it, its load under it.
private struct SteelSetBall: View {
    let set: GuidedStrengthSetTarget
    let isInHand: Bool
    /// What the set in hand can become; the others are only taken in hand.
    let kinds: [SteelChoice]
    let touch: () -> Void

    var body: some View {
        Group {
            if isInHand { SteelMenu(choices: kinds) { ball } } else { Button(action: touch) { ball }.buttonStyle(.plain) }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Série \(set.setNumber), \(set.readoutLine)")
        .accessibilityValue(set.isDone ? String(localized: "faite") : isInHand ? String(localized: "en cours") : "")
        .accessibilityHint(isInHand ? String(localized: "Change ce que cette série était") : "")
        .accessibilityAddTraits(isInHand ? [.isButton, .isSelected] : .isButton)
    }

    private var ball: some View {
            VStack(spacing: 1) {
                SteelBall(heat: set.isDone ? 0.7 : nil)
                    .frame(width: 78, height: 78)
                    .overlay {
                        Text(verbatim: "\(set.isHold ? set.loggedDurationSec ?? 0 : set.loggedReps)")
                            .font(.custom(SteelType.family, fixedSize: 21).weight(.semibold)).tracking(-0.5).monospacedDigit()
                            .foregroundStyle(set.isDone ? .white : SteelColor.onBall)
                            .contentTransition(.numericText())
                    }
                    .scaleEffect(isInHand ? 1.12 : 1)
                Text(caption).font(SteelType.font(13, weight: isInHand ? .medium : .regular, relativeTo: .footnote)).opacity(isInHand ? 1 : 0.76)
                    .lineLimit(1).minimumScaleFactor(0.7).contentTransition(.numericText())
            }
            .contentShape(.rect)
    }

    private var caption: String {
        switch set.kind {
        case .warmup: String(localized: "échauffement")
        case .drop: String(localized: "dégressive")
        case .failure: String(localized: "à l’échec")
        case .working:
            if set.isHold { String(localized: "secondes") }
            else if let kilograms = set.loggedWeightKg, kilograms > 0 { GuidedStrengthSetTarget.kilograms(kilograms) }
            else { String(localized: "fois") }
        }
    }
}
