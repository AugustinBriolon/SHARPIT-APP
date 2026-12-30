import SwiftUI

/// The race a session was run for, picked among the ones still to come: a touch links it and closes.
struct SteelRacePage: View {
    let linked: String?
    let date: Date
    let read: () async throws -> [V1Goal]
    let pick: (V1Goal) -> Void

    @State private var races: [V1Goal]?
    @State private var failure: String?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        SteelLeaf(small: String(localized: "Relier à un objectif")) {
            VStack(alignment: .leading, spacing: 0) {
                if let failure {
                    SteelWordFlow {
                        SteelSentence(String(localized: "Je n’arrive pas à les lire,"), size: 26)
                        GlassWord(String(localized: "réessayer ?")) { Task { await load() } }
                    }
                    Text(failure).font(SteelType.note).foregroundStyle(SharpitColor.slate).padding(.top, SharpitSpacing.xs)
                } else if let races {
                    SteelSentence(races.isEmpty ? String(localized: "Aucune course à venir.") : String(localized: "C’était quelle course ?"), size: 26)
                    if races.isEmpty {
                        Text("Ajoute ta course dans Objectifs pour y lier cette séance.").steelProse().padding(.top, SharpitSpacing.xs)
                    }
                    VStack(spacing: 0) { ForEach(races, content: row) }.padding(.top, SharpitSpacing.md)
                } else {
                    SteelSentence(String(localized: "Je lis tes courses"), size: 26)
                }
            }
            .padding(.top, SharpitSpacing.xs)
        }
        .task { await load() }
    }

    private func row(_ race: V1Goal) -> some View {
        let isLinked = race.id == linked
        return Button {
            pick(race)
            dismiss()
        } label: {
            SteelItem(
                name: race.title, note: GoalFormat.raceLine(race).replacingOccurrences(of: " · ", with: ", "),
                mark: .init(mark: .symbol("flag.checkered"), ink: .indigo, isLit: isLinked, size: 26, isInked: true)
            ) {
                if isLinked { Image(systemName: "checkmark").font(.system(size: 15, weight: .semibold)).accessibilityHidden(true) }
            }
        }
        .buttonStyle(.sharpitPressable)
        .accessibilityAddTraits(isLinked ? .isSelected : [])
    }

    private func load() async {
        failure = nil
        if races == nil, let kept = await SharpitLastAnswer.recalled(read) { races = ActivityGoalCandidates.ordered(kept, around: date, linked: linked) }
        do {
            races = ActivityGoalCandidates.ordered(try await SharpitLastAnswer.keeping(read), around: date, linked: linked)
        } catch {
            failure = SharpitErrorGuidance.message(for: error, subject: String(localized: "Tes objectifs"))
        }
    }
}
