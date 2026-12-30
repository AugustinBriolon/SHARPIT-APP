import SwiftUI

/// What a programme says, in the app's words.
enum SteelProgrammeWords {
    /// « 3 fois 10, chaque côté », « 3 fois 30 s ».
    static func dose(_ exercise: V1Programme.Exercise) -> String {
        let once = exercise.seconds.map { String(localized: "\($0) s") } ?? "\(exercise.reps ?? 0)"
        let whole = exercise.sets > 1 ? String(localized: "\(exercise.sets) fois \(once)") : once
        return exercise.perSide ? String(localized: "\(whole), chaque côté") : whole
    }

    static func rhythm(_ phase: V1Programme.Phase) -> String {
        phase.perWeek >= 7 ? String(localized: "chaque jour") : String(localized: "\(phase.perWeek) fois par semaine")
    }

    static func mustSee(_ why: V1Programme.SeeSomeone) -> String {
        switch why {
        case .referral: String(localized: "Montre-le à un médecin avant de t’exercer.")
        case .tooSore: String(localized: "Trop douloureux pour s’exercer, montre-le à un médecin ou à un kiné.")
        case .notWorking: String(localized: "Ça ne baisse pas, montre-le à un kiné.")
        }
    }

    /// The phase as a session to follow; nil when it has nothing the app can play.
    static func session(_ programme: V1Programme) -> GuidedStrengthSession? {
        guard programme.mustSee != .referral, programme.mustSee != .tooSore, let phase = programme.phase else { return nil }
        let sets = phase.exercises.enumerated().map { order, exercise in
            JSONValue.object([
                "exercise": .string(exercise.name),
                "exerciseCatalogId": exercise.catalogId.map(JSONValue.string) ?? .null,
                "sets": .number(Double(exercise.sets)),
                "reps": .number(Double(exercise.reps ?? 0)),
                "durationSec": exercise.seconds.map { .number(Double($0)) } ?? .null,
                "perSide": .bool(exercise.perSide),
                "notes": .string(exercise.cue),
                "order": .number(Double(order)),
            ])
        }
        return GuidedStrengthSession.make(title: programme.name, plannedSessionId: nil, prescription: .object(["version": .number(1), "sets": .array(sets)]))
    }
}

/// A programme for a sore or stiff place: what can be hoped for, when to see someone, what to do now.
struct SteelProgrammePage: View {
    let store: SteelBodyStore
    let zoneId: String
    let programmeId: String
    let open: SteelOpener

    @State private var isStarting = false
    @State private var isStopping = false
    @State private var isConfirming = false

    private var zone: V1SensitiveZone? { store.zones.zone(zoneId) }
    private var programme: V1Programme? {
        zone.flatMap { zone in ([zone.programme].compactMap(\.self) + zone.proposals).first { $0.id == programmeId } }
    }
    private var isFollowed: Bool { zone?.programme?.id == programmeId }

    var body: some View {
        SteelLeaf(small: zone?.title ?? String(localized: "Programme")) {
            if let programme {
                head(programme).padding(.top, SharpitSpacing.xs)
                Text(programme.verdict).font(SteelType.label).lineSpacing(3).foregroundStyle(SharpitColor.slate).fixedSize(horizontal: false, vertical: true).padding(.top, SharpitSpacing.sm)
                // Read before the first exercise, then folded away.
                if !isFollowed || programme.mustSee != nil {
                    signs(programme).padding(.top, SharpitSpacing.xl)
                    worthAsking(programme).padding(.top, SharpitSpacing.lg)
                }
                if isFollowed, let next = programme.toConfirm, let phase = programme.phase { ready(for: next, after: phase).padding(.top, SharpitSpacing.xl) }
                if let phase = programme.phase { now(phase).padding(.top, SharpitSpacing.xl) }
                more(programme).padding(.top, SharpitSpacing.xl)
                if let error = store.zones.saveError { Text(error).font(SteelType.note).foregroundStyle(SharpitColor.slate).padding(.top, SharpitSpacing.md) }
            } else {
                SteelSentence(String(localized: "Ce programme n’est plus proposé."), size: 26).padding(.top, SharpitSpacing.xs)
            }
        } action: {
            if let programme, let zone { action(programme, zone) } else { Spacer(minLength: 0) }
        }
        .confirmationDialog("Arrêter ce programme ?", isPresented: $isStopping, titleVisibility: .visible) {
            Button("Arrêter", role: .destructive) { if let zone { Task { await store.zones.follow(nil, for: zone) } } }
        } message: {
            Text("Tes points de douleur restent. Tu pourras le reprendre du début.")
        }
    }

    @ViewBuilder
    private func head(_ programme: V1Programme) -> some View {
        let sentence = SteelSentence(programme.mustSee.map(SteelProgrammeWords.mustSee) ?? programme.name + ".", size: 26)
        if isFollowed {
            sentence.steelHead([SteelChoice(title: String(localized: "Arrêter ce programme"), isDestructive: true) { isStopping = true }])
        } else {
            sentence
        }
    }

    @ViewBuilder
    private func action(_ programme: V1Programme, _ zone: V1SensitiveZone) -> some View {
        if programme.phases.isEmpty {
            Spacer(minLength: 0)
        } else if !isFollowed {
            Button("Aucun de ces signes, commencer") {
                isStarting = true
                Task {
                    await store.zones.follow(programme.id, for: zone)
                    isStarting = false
                }
            }
            .buttonStyle(.steelTempered).disabled(isStarting)
        } else if let session = SteelProgrammeWords.session(programme) {
            Button("Faire la séance") { open(.workout(session)) }.buttonStyle(.steelTempered)
        }
    }

    private func signs(_ programme: V1Programme) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            SteelHead(title: String(localized: "Vois un médecin sans attendre si")).padding(.bottom, 4)
            ForEach(programme.urgent, id: \.self) { SteelItem($0) }
        }
    }

    /// The slower signs, shown before starting too: a focal pain on a bone is one of them (SHARPIT ADR-238).
    private func worthAsking(_ programme: V1Programme) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            SteelHead(title: String(localized: "Parles-en à un médecin ou à un kiné si")).padding(.bottom, 4)
            ForEach(programme.consult, id: \.self) { SteelItem($0) }
        }
    }

    /// A quiet pain opens the next phase; what the body can do, only the athlete can say.
    private func ready(for next: V1Programme.NextPhase, after phase: V1Programme.Phase) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            SteelHead(title: String(localized: "Prêt pour la suite ?"), trailing: next.title)
            Text(phase.nextWhen).font(SteelType.label).lineSpacing(3).foregroundStyle(SharpitColor.slate).fixedSize(horizontal: false, vertical: true).padding(.vertical, 6)
            Button("Oui, j’y arrive") {
                guard let zone else { return }
                isConfirming = true
                Task {
                    await store.zones.confirm(next, for: zone)
                    isConfirming = false
                }
            }
            .buttonStyle(.steelCold).disabled(isConfirming).padding(.top, SharpitSpacing.xs)
        }
    }

    private func now(_ phase: V1Programme.Phase) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            SteelHead(title: phase.title, trailing: SteelProgrammeWords.rhythm(phase))
            Text(phase.goal).font(SteelType.label).foregroundStyle(SharpitColor.slate).fixedSize(horizontal: false, vertical: true).padding(.vertical, 4)
            ForEach(phase.exercises, id: \.self) { SteelProgrammeExercise(exercise: $0) }
            if programme?.toConfirm == nil { SteelFoldedItem(name: String(localized: "Quand passer à la suite")) { Text(phase.nextWhen) } }
        }
    }

    private func more(_ programme: V1Programme) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            SteelHead(title: String(localized: "À savoir")).padding(.bottom, 4)
            if let check = programme.selfCheck { SteelFoldedItem(name: String(localized: "Regarde d’où ça vient")) { Text(check) } }
            if isFollowed, programme.mustSee == nil { SteelFoldedItem(name: String(localized: "Vois un médecin sans attendre si")) { lines(programme.urgent) } }
            if isFollowed, programme.mustSee == nil { SteelFoldedItem(name: String(localized: "Parles-en à un médecin ou à un kiné si")) { lines(programme.consult) } }
            SteelFoldedItem(name: String(localized: "Et tes séances")) {
                VStack(alignment: .leading, spacing: 10) {
                    sport(String(localized: "Course"), programme.training.run)
                    sport(String(localized: "Vélo"), programme.training.bike)
                    sport(String(localized: "Natation"), programme.training.swim)
                    sport(String(localized: "Renfo"), programme.training.strength)
                }
            }
            SteelFoldedItem(name: String(localized: "D’où ça vient")) {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Écrit à partir de ces sources, pas par un kiné qui t’a examiné.")
                    ForEach(programme.sources, id: \.self) { source in
                        if let url = URL(string: source.url) { Link(source.title, destination: url).multilineTextAlignment(.leading) }
                    }
                }
            }
        }
    }

    private func lines(_ said: [String]) -> some View {
        VStack(alignment: .leading, spacing: 10) { ForEach(said, id: \.self) { Text($0) } }
    }

    private func sport(_ name: String, _ says: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(name).font(SteelType.font(14, weight: .medium)).foregroundStyle(SharpitColor.foreground)
            Text(says)
        }
    }
}

/// An exercise, its picture and its dose; how it is done opens under it.
private struct SteelProgrammeExercise: View {
    let exercise: V1Programme.Exercise
    @State private var isOpen = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button { withAnimation(.snappy(duration: 0.28)) { isOpen.toggle() } } label: {
                HStack(spacing: 14) {
                    // No name handed over without a picture of its own: it would borrow a neighbour's.
                    ExerciseThumbView(catalogId: exercise.catalogId, name: exercise.catalogId == nil ? "" : exercise.name, size: 48)
                    SteelItem(name: exercise.name, note: SteelProgrammeWords.dose(exercise)) {
                        Image(systemName: "chevron.down").font(.system(size: 13, weight: .semibold)).opacity(0.6).rotationEffect(.degrees(isOpen ? 180 : 0))
                    }
                }
            }
            .buttonStyle(.plain)
            .accessibilityValue(isOpen ? String(localized: "Ouvert") : String(localized: "Fermé"))
            if isOpen {
                Text(exercise.cue).font(SteelType.label).lineSpacing(2).foregroundStyle(SharpitColor.slate).fixedSize(horizontal: false, vertical: true).padding(.vertical, 10)
                    .transition(.opacity.combined(with: .scale(scale: 0.96, anchor: .top)))
            }
        }
    }
}
