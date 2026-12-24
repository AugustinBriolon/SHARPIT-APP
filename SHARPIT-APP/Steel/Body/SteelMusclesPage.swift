import SwiftUI

/// Which muscles still have to recover: warm on the figure, named beside it, then all of them.
struct SteelMusclesPage: View {
    let store: SteelBodyStore


    var body: some View {
        let tired = store.tired
        SteelLeaf(small: String(localized: "Tes muscles")) {
            sentence(tired).padding(.top, 8)
            HStack(spacing: 20) {
                ForEach([true, false], id: \.self) { front in
                    VStack(spacing: 6) {
                        SteelMuscleFigure(muscles: store.muscles.reading?.muscles ?? [], isFront: front).frame(maxHeight: 340)
                        Text(front ? "Face" : "Dos").font(SteelType.note).foregroundStyle(SharpitColor.slate)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .padding(.top, 20)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Fraîcheur de tes muscles, de face et de dos")
            list.padding(.top, 22)
        }
        .toolbar {
            ToolbarItem(placement: .principal) {
                SteelDayTitle(day: store.muscles.trainingDayId, name: { $0 == TrainingDayId.today() ? String(localized: "Tes muscles") : TrainingDayId.displayName($0) }) { day in
                    Task { await store.muscles.show(day: day) }
                }
            }
        }
        .task { await store.muscles.load() }
        // Corps and the coach speak of the muscles as they are now.
        .onDisappear { Task { await store.muscles.show(day: TrainingDayId.today()) } }
    }

    @ViewBuilder
    private func sentence(_ tired: [V1MuscleFreshnessEntry]) -> some View {
        if let first = tired.first, let muscle = Muscle(rawValue: first.muscle) {
            SteelWordFlow {
                SteelSentence(String(localized: "Ménage"), size: 26)
                GlassMenu(SteelMuscles.said(muscle) + ".", choices: feelings(first))
            }
        } else if store.hasMuscles {
            SteelSentence(String(localized: "Tous tes muscles sont frais."), size: 26)
        } else if case .failed(let message) = store.muscles.phase {
            SteelWordFlow {
                SteelSentence(String(localized: "Je n’arrive pas à les lire,"), size: 26)
                GlassWord(String(localized: "réessayer ?")) { Task { await store.muscles.load() } }
            }
            Text(message).font(SteelType.label).foregroundStyle(SharpitColor.slate).padding(.top, 10)
        } else {
            SteelSentence(String(localized: "Après ta prochaine séance, chaque muscle aura son état ici."), size: 26)
        }
    }

    // MARK: - All of them

    @ViewBuilder
    private var list: some View {
        let known = MuscleFreshnessReadout.ranked(store.muscles.reading?.muscles ?? []).filter { $0.state != .calibrating }
        if !known.isEmpty {
            Text("Touche un muscle pour dire comment tu le sens").font(SteelType.note).foregroundStyle(SharpitColor.slate).padding(.bottom, 4)
            ForEach(known) { entry in
                SteelMenu(choices: feelings(entry)) {
                    SteelItem(MuscleFreshnessReadout.name(entry), "\(entry.freshnessPct) %", note: entry.overriddenAt == nil ? nil : String(localized: "selon toi"))
                }
            }
        }
    }

    private func feelings(_ entry: V1MuscleFreshnessEntry) -> [SteelChoice] {
        MuscleFreshnessReadout.feelings.map { feeling in
            SteelChoice(title: feeling.label, isChosen: entry.overriddenAt != nil && entry.freshnessPct == feeling.freshnessPct) { say(entry, feeling.freshnessPct) }
        } + (entry.overriddenAt == nil ? [] : [SteelChoice(title: String(localized: "Revenir au calcul"), symbol: "arrow.counterclockwise") { say(entry, nil) }])
    }

    private func say(_ entry: V1MuscleFreshnessEntry, _ percent: Int?) {
        Task { await store.muscles.adjust(muscle: entry.muscle, to: percent) }
    }
}
