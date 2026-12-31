import SwiftUI

/// Sports done one after the other, read as any done session (`docs/adr/0112`): what the athlete makes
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
                SteelChainHead(name: String(localized: "Enchaînement fait"), chain: chain, moment: moment).padding(.top, SharpitSpacing.sm)
                let isFelt = evaluation?.phase == .ready
                SteelSides(lift: SharpitSpacing.chapter - (isFelt ? SharpitSpacing.sm : SharpitSpacing.part)) {
                    // A panel opens over what stands below its word.
                    if let evaluation, evaluation.phase == .ready { felt(evaluation).zIndex(1) }
                    SteelSessionSection(title: String(localized: "Tes étapes"), above: SharpitSpacing.part) {
                        SteelFiguresCard(lead: figures[0], others: Array(figures.dropFirst()))
                        SteelSessionPart { SteelLegsTrack(legs: legs, open: { done = SteelDoneOpening(id: $0) }) }
                    }
                } trailing: {
                    let shares = SteelMuscleLoad.portions(of: SteelMuscleLoad.of(brick.legs.compactMap(\.activity).map { (sport: $0.type, load: $0.load, minutes: ($0.duration ?? 0) / 60) }))
                    if !shares.isEmpty { SteelSessionSection(title: SteelDoneGroup.muscles.title(of: .triathlon)) { SteelMusclesCard(shares: shares) } }
                }
            }
            .steelSessionColumn(.wide)
        }
        .steelScroll()
        .steelHeadPasses($isUnder)
        .steelBar(isUnder ? chain : "")
        .steelPage()
        .steelDone($done, desk: desk, usualDay: usualDay, open: open)
        .task { await readEvaluation() }
        .onDisappear { if let evaluation { Task { await evaluation.flush() } } }
    }

    /// « Dimanche 27 décembre, de 9 h 31 à 10 h 48 ».
    private var moment: String {
        let day = SteelWords.date(brick.date), start = SteelMomentLines.hour(of: brick.date)
        guard let end = Self.end(of: brick) else { return "\(day), \(start)" }
        return String(localized: "\(day), de \(start) à \(SteelMomentLines.hour(of: end))")
    }

    /// When the last leg recorded ended: a leg missing in between leaves a gap no sum of legs counts.
    static func end(of brick: PlanDoneBrick) -> Date? {
        brick.legs.compactMap(\.activity).compactMap { leg in leg.duration.flatMap { $0 > 0 ? leg.date.addingTimeInterval($0) : nil } }.max()
    }

    private var figures: [SteelDoneFigure] {
        let loads = brick.legs.compactMap(\.activity?.load).filter { $0 > 0 }, end = Self.end(of: brick)
        var figures = [SteelDoneFigure(String(localized: "Durée totale"), end.map { SteelMeasureWords.clock($0.timeIntervalSince(brick.date)) } ?? "—")]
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
        guard preview.isComplete, evaluation?.phase != .ready else { return }
        // A read cut by a leg opened over the page is asked again on the way back.
        let store = evaluation ?? BrickEvaluationStore(brickGroupId: brick.id, client: evaluations, tokenProvider: desk.tokenProvider)
        evaluation = store
        await store.load()
        note = store.notes
    }

    private func felt(_ store: BrickEvaluationStore) -> some View {
        SteelSessionSection(above: SharpitSpacing.sm, between: SharpitSpacing.md) {
            SteelSessionPart {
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
                SteelSessionPart {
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
