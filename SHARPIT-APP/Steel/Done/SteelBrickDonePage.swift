import SwiftUI

/// Sports done one after the other: the whole on one track, each leg with its change, and what the
/// athlete makes of the chain.
struct SteelBrickDonePage: View {
    let desk: SteelSessionDesk
    let brick: DoneBrickPreview
    let sports: [V1ActivityType]
    let usualDay: Double?
    let small: String
    let back: String
    let flight: SteelFlight
    let close: () -> Void
    let open: SteelOpener

    @State private var evaluation: BrickEvaluationStore?
    @State private var done: SteelDoneOpening?
    @State private var note = ""
    @State private var isNoting = false
    @Namespace private var doors

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text(small).font(SteelType.note).opacity(0.78 * flight.words).frame(minHeight: 44)
                SteelTitle(sport: .triathlon) {
                    SteelSentence(brick.chain, size: 26).steelLands(.name, size: 26)
                    if seconds > 0 { SteelSentence(SteelWords.longDuration(Int((seconds / 60).rounded())), size: 26).opacity(0.78 * flight.words) }
                }
                .padding(.top, 4)
                VStack(alignment: .leading, spacing: 0) {
                    SteelLegsTrack(legs: legs, doors: doors) { done = SteelDoneOpening(id: $0) }.padding(.top, 26)
                    if let evaluation, evaluation.phase == .ready { asks(evaluation).padding(.top, 34) }
                }
                .opacity(flight.words)
            }
            .steelColumn()
            .padding(.top, 2)
            .padding(.bottom, 110)
        }
        .steelScroll()
        .steelPullsClosed(close: leave)
        .overlay(alignment: .bottom) { SteelLeafBar(back: back, close: leave).opacity(flight.words) }
        .steelDone($done, desk: desk, usualDay: usualDay, back: String(localized: "L’enchaînement"), doors: doors, open: open)
        .task { await readEvaluation() }
    }

    private func leave() {
        if let evaluation { Task { await evaluation.flush() } }
        close()
    }

    private var seconds: Double { legs.reduce(0) { $0 + $1.seconds } }

    /// Each leg, and between them the change when both ends were recorded.
    private var legs: [SteelLegsTrack.Leg] {
        var found: [SteelLegsTrack.Leg] = []
        for (index, leg) in brick.legs.enumerated() {
            if index > 0, let change = brick.transition(before: index), change > 0 {
                found.append(.init(id: found.count, name: String(localized: "Transition"), seconds: Double(change)))
            }
            found.append(.init(
                id: found.count, sport: sports.indices.contains(index) ? sports[index] : .other, name: leg.title,
                seconds: Double(leg.actual?.durationSec ?? 0), note: leg.actual?.rpe.map { SteelEffortWord(rpe: Double($0)).name }, activityId: leg.activityId
            ))
        }
        return found
    }

    /// Only a chain done whole is judged as one.
    private func readEvaluation() async {
        guard evaluation == nil, brick.isComplete, let group = brick.brickGroupId else { return }
        let store = BrickEvaluationStore(brickGroupId: group, client: BrickEvaluationClient(), tokenProvider: desk.tokenProvider)
        evaluation = store
        await store.load()
        note = store.notes
    }

    private func asks(_ store: BrickEvaluationStore) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            SteelAsk(
                lead: String(localized: "D’un bout à l’autre, c’était"), word: store.rpe.map { SteelEffortWord(rpe: Double($0)).name.lowercasedFirst + "." } ?? String(localized: "comment ?"),
                choices: SteelEffortWord.allCases.map { word in
                    SteelChoice(title: word.name, isChosen: store.rpe.map { SteelEffortWord(rpe: Double($0)) } == word) { withAnimation(.snappy) { store.setRPE(word.rawValue) } }
                }
            )
            SteelAsk(
                lead: String(localized: "Tes transitions,"), word: store.transitionRating.flatMap(BrickTransitionRating.init)?.label.lowercasedFirst.appending(".") ?? String(localized: "comment ?"),
                choices: BrickTransitionRating.allCases.map { rating in
                    SteelChoice(title: rating.label, effect: rating.hint, isChosen: store.transitionRating == rating.rawValue) { withAnimation(.snappy) { store.setTransitionRating(rating.rawValue) } }
                }
            )
            SteelAsk(
                lead: String(localized: "Tu t’es senti"), word: store.feeling?.storedValue.lowercasedFirst.appending(".") ?? String(localized: "comment ?"),
                choices: SessionFeeling.allCases.map { feeling in
                    SteelChoice(title: feeling.storedValue, isChosen: store.feeling == feeling) { withAnimation(.snappy) { store.setFeeling(feeling) } }
                }
            )
            GlassWord(note.isEmpty ? String(localized: "Ajouter une note") : note, size: 20) { isNoting = true }
                .steelPopover(isPresented: $isNoting) { SteelTextPanel(prompt: String(localized: "Ce que tu veux retenir"), text: $note, isLong: true) }
                .onChange(of: isNoting) { _, isOpen in if !isOpen { store.setNotes(note) } }
                .padding(.top, 12)
            if case .failed(let message) = store.status { Text(message).font(SteelType.note).opacity(0.85).padding(.top, 6) }
        }
    }
}
