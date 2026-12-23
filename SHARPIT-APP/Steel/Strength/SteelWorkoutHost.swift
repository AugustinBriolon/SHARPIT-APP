import StoreKit
import SwiftUI

/// Mounts the session being done over the whole app. It is a view that steps aside, not a cover: closing
/// one would lose the rest, the clock and the belt. Put aside, a glass word on the times brings it back.
struct SteelWorkoutHost: ViewModifier {
    let dock: GuidedWorkoutDock

    func body(content: Content) -> some View {
        content
            // What the session covers is neither read nor touched meanwhile.
            .accessibilityHidden(dock.active != nil && !dock.isMinimized)
            .overlay {
                if let active = dock.active {
                    SteelWorkoutPage(active: active, dock: dock).id(active.id).transition(.opacity)
                }
            }
            .animation(.smooth(duration: 0.35), value: dock.active?.id)
            .environment(dock)
    }
}

/// What the session shows now: a set, a rest, a hold, or how it went.
private struct SteelWorkoutPage: View {
    let dock: GuidedWorkoutDock
    @State private var workout: SteelWorkout
    @Environment(ShellRouter.self) private var router: ShellRouter?
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.requestReview) private var requestReview
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(active: GuidedWorkoutDock.Active, dock: GuidedWorkoutDock) {
        self.dock = dock
        _workout = State(initialValue: SteelWorkout(session: active.session, finish: active.finish) { [weak dock] in dock?.keep($0) })
    }

    var body: some View {
        let isAside = dock.isMinimized
        ZStack {
            // Under the crossfades: two pages half gone would let the times show through.
            SteelPlate().accessibilityHidden(true)
            switch workout.stage {
            case .sets: SteelSetPage(workout: workout, openCoach: openCoach, close: putAside).transition(.opacity)
            case .rest, .hold: SteelCountPage(workout: workout, openCoach: openCoach, close: putAside).transition(.opacity)
            case .end: SteelWorkoutEndPage(workout: workout, save: save) { withAnimation(.smooth) { workout.goBack() } }.transition(.opacity)
            }
        }
        .animation(.smooth(duration: 0.35), value: workout.stage)
        // Down to the word that brings it back.
        .scaleEffect(isAside && !reduceMotion ? 0.12 : 1, anchor: UnitPoint(x: 0.5, y: 0.84))
        .opacity(isAside ? 0 : 1)
        .animation(.smooth(duration: 0.38), value: isAside)
        .environment(\.steelIsAside, isAside)
        .allowsHitTesting(!isAside)
        .accessibilityHidden(isAside)
        .accessibilityAction(.escape, putAside)
        .task { await workout.readHistory() }
        .onAppear { workout.appear() }
        .onDisappear { workout.leave() }
        .onChange(of: scenePhase) { _, scene in
            if scene == .active { workout.catchUp() } else { workout.publish() }
        }
    }

    private func putAside() { dock.minimize() }

    private var openCoach: (() -> Void)? {
        guard let router, let planned = workout.session.plannedSessionId else { return nil }
        return {
            dock.minimize()
            router.discussWithCoach(about: CoachDiscuss.describe(.plannedSession(sessionId: planned), name: workout.session.title))
        }
    }

    private func save() {
        Task {
            guard let id = await workout.save() else { return }
            ReviewPrompt.askAfterWin(requestReview)
            workout.finish.onFinished(id)
            dock.end()
        }
    }
}

/// How it went, in one word, then exercise by exercise.
struct SteelWorkoutEndPage: View {
    let workout: SteelWorkout
    let save: () -> Void
    let goBack: () -> Void
    @State private var asking: String?

    private static let whole = "·"

    var body: some View {
        let recap = workout.recap
        SteelLeaf(small: small, back: String(localized: "La séance"), close: goBack) {
            SteelAsk(
                lead: String(localized: "\(recap.duration), c’était"), word: workout.rpe.map { $0.name.lowercasedFirst + "." } ?? String(localized: "comment ?"),
                choices: SteelEffortWord.allCases.map { word in
                    SteelChoice(title: word.name, isChosen: workout.rpe == word) { withAnimation(.snappy) { workout.rpe = word; asking = nil } }
                }, isOpen: isAsking(Self.whole), width: 230
            )
            .padding(.top, 8)
            .zIndex(3)
            SteelFacts(facts: facts(recap)).padding(.top, 24)
            VStack(spacing: 2) {
                ForEach(Array(recap.exercises.enumerated()), id: \.element.id) { index, exercise in
                    SteelLiftRow(name: exercise.name, catalogId: exercise.catalogId, note: SteelLiftWords.done(workout.session.targets.filter { $0.exerciseName == exercise.name && $0.isDone })) {
                        GlassWord(workout.efforts[exercise.name]?.label.lowercasedFirst ?? String(localized: "comment ?"), size: 17) {
                            withAnimation(.snappy) { asking = asking == exercise.name ? nil : exercise.name }
                        }
                    }
                    .steelChoices(StrengthSetEffort.allCases.map { effort in
                        SteelChoice(title: effort.label, isChosen: workout.efforts[exercise.name] == effort) {
                            withAnimation(.snappy) { workout.rate(exercise.name, effort); asking = nil }
                        }
                    }, isOpen: isAsking(exercise.name), width: 230, from: 0.9, drop: 78, opensUp: index > 2)
                }
            }
            .padding(.top, 20)
            if let failure = workout.failure { Text(failure).font(SteelType.label).opacity(0.85).padding(.top, 20) }
        } action: {
            Button(workout.isSaving ? "J’enregistre" : "Garder", action: save).buttonStyle(.steelTempered).disabled(workout.isSaving)
        }
        .interactiveDismissDisabled(workout.isSaving)
    }

    /// « Renfo, mercredi 16 à 17 h ».
    private var small: String {
        let start = workout.session.startedAt
        let parts = Calendar.current.dateComponents([.hour, .minute], from: start)
        let clock = SteelWords.clock(Double(parts.hour ?? 0) + Double(parts.minute ?? 0) / 60)
        return String(localized: "\(workout.session.title), \(SteelWords.inline(SteelWords.date(start))) à \(clock)")
    }

    private func facts(_ recap: GuidedStrengthRecap) -> [(value: String, name: String)] {
        var facts = [(value: "\(recap.sets)", name: recap.sets == 1 ? String(localized: "série") : String(localized: "séries"))]
        if recap.reps > 0 { facts.append(("\(recap.reps)", String(localized: "répétitions"))) }
        if recap.volumeKg > 0 { facts.append(("\(GuidedStrengthSetTarget.volumeFigure(recap.volumeKg)) kg", String(localized: "soulevés"))) }
        return facts
    }

    private func isAsking(_ name: String) -> Binding<Bool> { Binding(get: { asking == name }, set: { asking = $0 ? name : nil }) }
}
