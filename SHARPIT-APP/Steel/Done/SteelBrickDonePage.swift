import SwiftUI

/// Sports done one after the other, in the cards of any done session (`docs/adr/0112`): what the athlete makes
/// of the chain, each leg with its change, the whole, and its muscles.
struct SteelBrickDonePage: View {
    let desk: SteelSessionDesk
    let brick: PlanDoneBrick
    let usualDay: Double?
    var evaluations: any BrickEvaluationServing = BrickEvaluationClient()
    let open: SteelOpener

    @State private var evaluation: BrickEvaluationStore?
    @State private var done: SteelDoneOpening?
    @State private var note = ""
    @State private var isNoting = false
    /// The head has gone under the bar, which then says the chain.
    @State private var isUnder = false

    private var preview: DoneBrickPreview { DoneBrickPreview(planned: brick) }
    private var chain: String { SteelChainHead.words(brick.sports) }

    var body: some View {
        let legs = Self.legs(of: brick)
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                SteelChainHead(name: String(localized: "Enchaînement fait"), chain: chain, moment: moment(legs)).padding(.top, SharpitSpacing.sm)
                SteelSides {
                    // A panel opens over what stands below its word.
                    if let evaluation, evaluation.phase == .ready { felt(evaluation).zIndex(1) }
                    SteelCardGroup(title: String(localized: "Tes étapes")) {
                        SteelDoneCard { SteelLegsTrack(legs: legs, open: { done = SteelDoneOpening(id: $0) }) }
                        SteelFiguresCard(figures: figures(legs))
                    }
                } trailing: {
                    let shares = SteelMuscleLoad.portions(of: SteelMuscleLoad.of(brick.legs.compactMap(\.activity).map { (sport: $0.type, load: $0.load, minutes: ($0.duration ?? 0) / 60) }))
                    if !shares.isEmpty { SteelCardGroup(title: SteelDoneGroup.muscles.title(of: .triathlon)) { SteelMusclesCard(shares: shares) } }
                }
            }
            // Cards stand nearer the edges than words do.
            .padding(.horizontal, -SharpitSpacing.xs)
            .steelColumn(.wide)
            .environment(\.sharpitElevation, .sheet)
            .padding(.top, 2)
            .padding(.bottom, 32)
        }
        .steelScroll()
        .onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y + $0.contentInsets.top > 100 } action: { _, next in
            withAnimation(SharpitMotion.gated(.easeOut(duration: 0.2))) { isUnder = next }
        }
        .steelBar(isUnder ? chain : "")
        .steelPage(isOfCards: true)
        .steelDone($done, desk: desk, usualDay: usualDay, open: open)
        .task { await readEvaluation() }
        .onDisappear { if let evaluation { Task { await evaluation.flush() } } }
    }

    private static func seconds(_ legs: [SteelLegsTrack.Leg]) -> Double { legs.reduce(0) { $0 + $1.seconds } }

    /// « Dimanche 27 décembre, de 9 h 31 à 10 h 48 ».
    private func moment(_ legs: [SteelLegsTrack.Leg]) -> String {
        let day = SteelWords.date(brick.date), start = SteelMomentLines.hour(of: brick.date), seconds = Self.seconds(legs)
        return seconds > 0 ? String(localized: "\(day), de \(start) à \(SteelMomentLines.hour(of: brick.date.addingTimeInterval(seconds)))") : "\(day), \(start)"
    }

    private func figures(_ legs: [SteelLegsTrack.Leg]) -> [SteelDoneFigure] {
        let loads = brick.legs.compactMap(\.activity?.load).filter { $0 > 0 }, seconds = Self.seconds(legs)
        var figures = [SteelDoneFigure(String(localized: "Durée totale"), seconds > 0 ? SteelMeasureWords.clock(seconds) : "—")]
        // Part of the legs' load would read as the whole's.
        if loads.count == brick.legs.count { figures.append(.load(loads.reduce(0, +), String(localized: "Charge"), usualDay: usualDay)) }
        return figures
    }

    /// Each leg with how far and how fast, and between them the change when both ends were recorded.
    static func legs(of brick: PlanDoneBrick) -> [SteelLegsTrack.Leg] {
        let preview = DoneBrickPreview(planned: brick)
        var found: [SteelLegsTrack.Leg] = []
        for (index, leg) in brick.legs.enumerated() {
            if index > 0, let change = preview.transition(before: index), change > 0 {
                found.append(.init(id: found.count, name: String(localized: "Transition"), seconds: Double(change)))
            }
            let sport = leg.activity?.type ?? leg.session.activityType
            found.append(.init(id: found.count, sport: sport, name: sport.label, seconds: leg.activity?.duration ?? 0, note: leg.activity.flatMap(said), activityId: leg.activity?.id))
        }
        return found
    }

    /// « 24,6 km, 25,1 km/h »; how it felt for a sport without a distance.
    private static func said(_ activity: V1ActivityListItem) -> String? {
        guard let metres = activity.distanceM, metres > 0 else { return activity.rpe.map { SteelEffortWord(rpe: $0).name } }
        let unit = switch activity.type {
        case .run, .hike: " /km"
        case .swim: " /100 m"
        default: ""
        }
        return "\(SteelMeasureWords.kilometres(metres)), \(SteelMeasureWords.pace(of: activity))\(unit)"
    }

    /// Only a chain done whole is judged as one.
    private func readEvaluation() async {
        guard evaluation == nil, preview.isComplete else { return }
        let store = BrickEvaluationStore(brickGroupId: brick.id, client: evaluations, tokenProvider: desk.tokenProvider)
        evaluation = store
        await store.load()
        note = store.notes
    }

    private func felt(_ store: BrickEvaluationStore) -> some View {
        SteelCardGroup(title: SteelDoneGroup.felt.title(of: .triathlon)) {
            SteelDoneCard {
                SteelFeltLine(asks: [
                    (.effort, store.rpe.flatMap { SteelEffortWord.allCases.firstIndex(of: SteelEffortWord(rpe: Double($0))) }),
                    (.feeling, store.feeling.flatMap { SessionFeeling.allCases.firstIndex(of: $0) }),
                    (.transitions, store.transitionRating.flatMap(BrickTransitionRating.init).flatMap { BrickTransitionRating.allCases.firstIndex(of: $0) }),
                ]) { ask, place in
                    switch ask {
                    case .effort: store.setRPE(SteelEffortWord.allCases[place].rawValue)
                    case .feeling: store.setFeeling(SessionFeeling.allCases[place])
                    case .transitions: store.setTransitionRating(BrickTransitionRating.allCases[place].rawValue)
                    }
                }
                if case .failed(let message) = store.status { Text(message).font(SteelType.note).foregroundStyle(SharpitColor.slate) }
            }
            .zIndex(1)
            Button { isNoting = true } label: {
                SteelDoneCard {
                    HStack(spacing: SharpitSpacing.sm) {
                        Text(note.isEmpty ? String(localized: "Ajouter une note") : note).font(SteelType.font(16)).foregroundStyle(note.isEmpty ? SharpitColor.slate : SharpitColor.foreground)
                            .multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
                        SteelPoint()
                    }
                }
            }
            .buttonStyle(.sharpitPressable)
            .steelPopover(isPresented: $isNoting) { SteelTextPanel(prompt: String(localized: "Ce que tu veux retenir"), text: $note, isLong: true) }
            .onChange(of: isNoting) { _, isOpen in if !isOpen { store.setNotes(note) } }
        }
    }
}
