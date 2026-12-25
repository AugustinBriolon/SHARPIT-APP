import SwiftUI

/// A session done, one named part after the other: what it was, where, its figures, the line of the one
/// touched, how it felt, what the coach says, then what it is compared to.
struct SteelDonePage: View {
    let store: SteelDoneStore
    let usualDay: Double?
    let close: () -> Void
    let open: SteelOpener

    @State private var from: SteelMeasure.Kind?
    @State private var shown: SteelMeasure.Kind?
    @State private var blend = 1.0
    @State private var held = SteelHeld<Double>()
    private var finger: Double? {
        get { held.value }
        nonmutating set { held.value = newValue }
    }
    @State private var against: SteelComparison.Against?
    @State private var findings: V1PlannedSessionAnalysis?
    @State private var showsAll = false
    @State private var showsWords = false
    @State private var isMapOpen = false
    @State private var isDeleting = false
    @State private var checking: PainReassessment?
    @State private var form: ActivityEditing?
    @State private var isPickingGoal = false
    @Namespace private var figure
    @Environment(ProStore.self) private var pro: ProStore?
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var run = 0.0


    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if let recording = store.recording {
                    head(recording).padding(.top, 10)
                    record
                    reached(recording)
                    SteelDeferred { drawing(recording) }.padding(.top, 18)
                    if SteelRace.legs(of: recording.detail).count > 1 {
                        SteelRacedLegs(detail: recording.detail) { open(.activity($0)) }.padding(.top, 34)
                    }
                    felt(recording).padding(.top, Self.gap)
                    below(recording)
                } else if let failure = store.failure {
                    SteelWordFlow {
                        SteelSentence(String(localized: "Je n’arrive pas à la lire,"), size: 26)
                        GlassWord(String(localized: "réessayer ?")) { Task { await store.load() } }
                    }
                    .padding(.top, 8)
                    Text(failure).font(SteelType.label).foregroundStyle(SharpitColor.slate).padding(.top, 10)
                } else {
                    SteelDonePending().padding(.top, 10)
                }
            }
            .animation(SharpitMotion.gated(.smooth(duration: 0.3)), value: store.recording == nil)
            .steelColumn()
            .padding(.top, 2)
            .padding(.bottom, 32)
        }
        .steelScroll()
        .steelBar(store.recording.map { SteelWords.date($0.detail.date) } ?? "", choices: menu, openCoach: discuss)
        .steelPage()
        .task { await store.load() }
        .onChange(of: store.recording?.opening, initial: true) { _, kind in if shown == nil || !isKnown(shown) { shown = kind } }
        .onChange(of: comparisons, initial: true) { _, found in if against.map(found.contains) != true { against = found.first } }
        .steelSheet(isPresented: $isMapOpen) {
            if let recording = store.recording {
                SteelMapPage(recording: recording, small: moment(recording), kind: shown)
            }
        }
        .sheet(item: $checking) { pain in
            ZoneCheckinSheet(
                zone: pain.zone, prompt: pain.question, sessions: store.zoneSession.map { [$0] } ?? [],
                start: ZoneCheckinDraft(moment: .after, session: store.zoneSession)
            ) { await store.checkin(pain, $0) }
        }
        .sheet(item: $form) { form in
            ActivityFormSheet(mode: .edit(id: form.id), draft: form.draft, client: form.mutator, tokenProvider: store.desk.tokenProvider) { _ in
                Task { await store.readAgain() }
            }
        }
        .sheet(isPresented: $isPickingGoal) {
            if let detail = store.recording?.detail {
                ActivityGoalPickerSheet(currentGoalId: detail.goalId, activityDate: detail.date, loadGoals: store.readGoals) { goal in
                    isPickingGoal = false
                    store.link(goal: goal)
                }
                .presentationDetents([.medium, .large])
                .sharpitSheet()
            }
        }
        .sheet(isPresented: Bindable(store).needsPro) { if let pro { SteelProPage(store: pro) } }
        .alert("Supprimer cette séance ?", isPresented: $isDeleting) {
            Button("Supprimer", role: .destructive) { Task { if await store.delete() { close() } } }
            Button("Annuler", role: .cancel) {}
        } message: {
            Text("Elle disparaît de ton historique, de ta charge et du plan qu’elle validait. Une séance synchronisée depuis une montre peut revenir à la prochaine synchronisation.")
        }
    }

    // MARK: - Head

    /// « Tempo, mercredi 9 à 18 h 31 ».
    private func moment(_ recording: SteelRecording) -> String {
        let detail = recording.detail
        let name = detail.said.name
        return String(localized: "\(name), \(SteelWords.inline(SteelWords.date(detail.date))) à \(SteelMomentLine.hour(of: detail.date))")
    }

    /// Between two parts of the page.
    private static let gap: CGFloat = 40

    /// What it was and when: its name, never a question.
    private func head(_ recording: SteelRecording) -> some View {
        let detail = recording.detail
        return HStack(alignment: .center, spacing: 14) {
            SteelSportTile(sport: detail.face, type: detail.type)
            VStack(alignment: .leading, spacing: 0) {
                Text(detail.said.name)
                    .font(SteelType.font(24, weight: .semibold, relativeTo: .title2)).tracking(-0.4).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
                SteelMomentLine(detail: detail).padding(.vertical, -8)
            }
        }
    }

    /// The two answers only the athlete has.
    private func felt(_ recording: SteelRecording) -> some View {
        let detail = recording.detail, feeling = SessionFeeling(stored: detail.feeling)
        return VStack(alignment: .leading, spacing: 0) {
            SteelHead(title: String(localized: "Ton ressenti")).padding(.bottom, 4)
            SteelItem(name: String(localized: "L’effort")) {
                GlassFaces(
                    name: String(localized: "Ton effort"), text: detail.rpe.map { SteelEffortWord(rpe: $0).name.lowercasedFirst } ?? String(localized: "comment ?"), faces: .efforts,
                    chosen: detail.rpe.flatMap { SteelEffortWord.allCases.firstIndex(of: SteelEffortWord(rpe: $0)) }, size: 16
                ) { place in withAnimation(.snappy) { store.answer(SteelEffortWord.allCases[place]) } }
            }
            SteelItem(name: String(localized: "Tes sensations")) {
                GlassFaces(
                    name: String(localized: "Ton ressenti"), text: feeling?.storedValue.lowercasedFirst ?? String(localized: "comment ?"), faces: .feelings,
                    chosen: feeling.flatMap { SessionFeeling.allCases.firstIndex(of: $0) }, size: 16
                ) { place in withAnimation(.snappy) { store.answer(SessionFeeling.allCases[place]) } }
            }
        }
    }

    @ViewBuilder
    private var record: some View {
        if !store.records.isEmpty {
            HStack(spacing: 8) {
                SteelEngraving(mark: .symbol("trophy.fill"), ink: .gold, isLit: true, size: 22)
                Text("Record : \(store.records.map { $0.label.lowercasedFirst }.joined(separator: ", "))").font(SteelType.label)
            }
            .padding(.top, 10)
            .accessibilityElement(children: .combine)
        }
    }

    @ViewBuilder
    private func reached(_ recording: SteelRecording) -> some View {
        if recording.detail.goal?.achieved == true {
            HStack(spacing: 8) {
                SteelEngraving(mark: .symbol("flag.checkered"), ink: .indigo, isLit: true, size: 22)
                Text("Objectif atteint").font(SteelType.label)
            }
            .padding(.top, 10)
            .accessibilityElement(children: .combine)
        }
    }

    // MARK: - The plate, the figures, the line

    private func measure(_ kind: SteelMeasure.Kind?) -> SteelMeasure? {
        kind.flatMap { kind in store.recording?.measures.first { $0.kind == kind } }
    }

    private func isKnown(_ kind: SteelMeasure.Kind?) -> Bool { measure(kind)?.isDrawn == true }

    private var morph: SteelMorph { SteelMorph(from: measure(from), to: measure(shown)) }

    @ViewBuilder
    private func drawing(_ recording: SteelRecording) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if recording.detail.isLift {
                SteelWorkedBody(sets: recording.detail.strengthSets)
            } else if showsLanes(recording) {
                SteelSwimLanes(recording: recording)
            } else if recording.hasRoute, recording.detail.type != .hike {
                Button { isMapOpen = true } label: {
                    SteelRoutePlate(
                        ground: SteelGrounds.shared.ground(of: store.id, for: .plate), morph: morph, grown: 1,
                        blend: blend, run: run, finger: finger, label: mapLabel(recording)
                    )
                }
                .buttonStyle(.plain)
                .accessibilityHint("Ouvre la carte entière")
                // The route is run again once, when its map is there.
                .onChange(of: SteelGrounds.shared.ground(of: store.id, for: .plate) != nil, initial: true) { _, isThere in
                    guard isThere, run == 0 else { return }
                    withAnimation(reduceMotion ? nil : .easeInOut(duration: 1.6)) { run = 1 }
                }
                .task { await SteelGrounds.shared.cut(store.id, route: recording.route, for: .plate) }
            }
            // A lift's own figures stand under what was lifted: a strength session has no route and no pace.
            if !recording.detail.isLift { figures(recording).padding(.top, 14) }
            if measure(shown) != nil, !showsLanes(recording), !recording.detail.isLift {
                // Named: without it, nobody knew whether the line was a pulse or a relief.
                SteelHead(title: Self.title(of: measure(shown)?.kind)).contentTransition(.opacity).padding(.top, 28)
                if let summary = measure(shown)?.summary {
                    Text(summary).font(SteelType.note).foregroundStyle(SharpitColor.slate).monospacedDigit().contentTransition(.opacity).padding(.top, 2)
                }
                trace(recording).padding(.top, 2)
                if ghost(for: recording) != nil {
                    Text(against == .plan ? "En fond, ce qui était prévu" : "En fond, la fois d’avant").font(SteelType.caption).foregroundStyle(SharpitColor.slate).padding(.top, 8)
                }
                if recording.detail.type == .hike, recording.hasRoute {
                    SteelSoftButton(String(localized: "Voir la carte"), symbol: "map") { isMapOpen = true }
                        .padding(.top, 20)
                }
            }
        }
    }

    /// A pool has no map and no line: its lanes say both.
    private func showsLanes(_ recording: SteelRecording) -> Bool { recording.detail.type == .swim && !recording.swim.isEmpty }

    /// A hike is its relief.
    private var traceHeight: CGFloat { store.recording?.detail.type == .hike ? 220 : SteelTrace.large }

    private func mapLabel(_ recording: SteelRecording) -> String {
        String(localized: "Ton parcours, \(recording.detail.distanceM.map(SteelMeasureWords.kilometres) ?? "")")
    }

    private func figures(_ recording: SteelRecording) -> some View {
        let first = SteelMeasureReading.heartStandsApart(recording.measures) ? recording.measures.filter { $0.kind != .heart } : recording.measures
        let columns = Array(repeating: GridItem(.flexible(), spacing: 0), count: typeSize.isAccessibilitySize ? 2 : 3)
        return LazyVGrid(columns: columns, spacing: 10) {
            if let length = SteelRace.length(of: recording.detail) { figure(length, String(localized: "durée")) }
            ForEach(first) { measure in
                Button { show(measure) } label: {
                    figure(finger.map(measure.reading) ?? measure.total, finger == nil ? measure.unit : unit(of: measure, in: recording))
                }
                .buttonStyle(.plain)
                .allowsHitTesting(measure.isDrawn && !showsLanes(recording))
                .background {
                    if measure.kind == shown, measure.isDrawn, !showsLanes(recording), first.count > 1 {
                        Color.clear.steelGlass(in: .rect(cornerRadius: 20)).matchedGeometryEffect(id: "on", in: figure)
                    }
                }
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(measure.kind == shown ? .isSelected : [])
            }
            ForEach(recording.figures, id: \.name) { figure($0.value, $0.name).accessibilityElement(children: .combine) }
        }
        .animation(.snappy, value: shown)
    }

    private func figure(_ value: String, _ name: String) -> some View {
        VStack(spacing: 1) {
            Text(value).font(SteelType.font(22, weight: .semibold, relativeTo: .title3)).tracking(-0.4).monospacedDigit().contentTransition(.numericText())
            Text(name).font(SteelType.font(13, relativeTo: .caption)).foregroundStyle(SharpitColor.slate)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.8)
        .frame(maxWidth: .infinity, minHeight: 58)
        .contentShape(.rect)
    }

    private func unit(of measure: SteelMeasure, in recording: SteelRecording) -> String {
        switch measure.kind {
        case .distance: String(localized: "à \(Int((finger ?? 0) * (recording.detail.duration ?? 0) / 60)) min")
        case .climb: String(localized: "d’altitude")
        default: measure.unit
        }
    }

    private static func title(of kind: SteelMeasure.Kind?) -> String {
        switch kind {
        case .heart: String(localized: "Ton cœur, minute par minute")
        case .pace, .swimPace: String(localized: "Ton allure, minute par minute")
        case .speed: String(localized: "Ta vitesse, minute par minute")
        case .power: String(localized: "Ta puissance, minute par minute")
        case .climb: String(localized: "Le relief")
        case .cadence: String(localized: "Ta cadence, minute par minute")
        case .distance, nil: String(localized: "Ta séance, minute par minute")
        }
    }

    private func show(_ measure: SteelMeasure) {
        guard measure.kind != shown, measure.isDrawn else { return }
        from = shown
        shown = measure.kind
        blend = 0
        withAnimation(.smooth(duration: 0.55)) { blend = 1 }
    }

    private func trace(_ recording: SteelRecording) -> some View {
        let ghost = ghost(for: recording)
        let share = ghost.map { min(1, 1 / max($0.axis, 0.01)) } ?? 1
        return GeometryReader { proxy in
            SteelTrace(
                morph: morph, grown: 1, blend: blend, share: share,
                ghost: ghost?.drawn, presence: ghost == nil ? 0 : 1, finger: finger, tall: traceHeight
            )
            .steelTraced(duration: 1.6)
            .contentShape(.rect)
            .overlay {
                Color.clear.contentShape(.rect).gesture(
                    DragGesture(minimumDistance: 6)
                        .onChanged { touch in
                            let next = min(1, max(0, touch.location.x / (proxy.size.width * share)))
                            if Int(next * 40) != finger.map({ Int($0 * 40) }) { SharpitHaptics.play(.notch(major: false)) }
                            finger = next
                        }
                        .onEnded { _ in withAnimation(.snappy) { finger = nil } }
                )
            }
        }
        .frame(height: SteelTrace.head + traceHeight)
        .accessibilityElement()
        .accessibilityLabel("Ta séance minute par minute")
        .accessibilityValue(finger.flatMap { at in measure(shown).map { "\($0.reading(at: at)) \($0.unit)" } } ?? "")
        .accessibilityAdjustableAction { finger = min(1, max(0, (finger ?? 0) + ($0 == .increment ? 0.05 : -0.05))) }
    }

    /// What stands behind the line, and how long the axis is against this session.
    private func ghost(for recording: SteelRecording) -> (drawn: SteelTrace.Ghost, axis: Double)? {
        guard let measure = measure(shown), let done = recording.detail.duration, done > 0 else { return nil }
        switch against {
        case .plan:
            // Only an effort is asked: a height or a kilometre is not.
            guard measure.kind == .heart || measure.kind == .power, let asked = store.asked,
                  let shape = SteelLegReading.shape(of: SteelLegReading.legs(of: asked)) else { return nil }
            let length = shape.reduce(0) { $0 + $1.seconds }
            let profile = SteelProfile(shape)
            let axis = max(done, length)
            return (.init(rise: profile.rise.map { pow($0, 1.4) }, heat: profile.heat, share: length / axis), axis / done)
        case .last:
            guard let last = store.lastRecording, let length = last.detail.duration,
                  let other = last.measures.first(where: { $0.kind == measure.kind }), other.isDrawn else { return nil }
            let axis = max(done, length)
            return (.init(rise: measure.rise(of: other), share: length / axis), axis / done)
        case nil: return nil
        }
    }

    // MARK: - Further down

    private var comparisons: [SteelComparison.Against] {
        guard let recording = store.recording else { return [] }
        var found: [SteelComparison.Against] = []
        if store.asked != nil || recording.detail.plannedSession?.analysis != nil { found.append(.plan) }
        if store.lastRecording != nil { found.append(.last) }
        return found
    }

    @ViewBuilder
    private func below(_ recording: SteelRecording) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            reading(recording).padding(.top, Self.gap).zIndex(2)
            if let against {
                compared(recording, to: against).padding(.top, Self.gap).zIndex(3)
            } else if recording.detail.isLift {
                SteelLiftLines(report: SteelLiftReport(recording.detail.strengthSets), sets: recording.detail.strengthSets, tokenProvider: store.desk.tokenProvider).padding(.top, Self.gap)
            }
            if recording.detail.isLift { lifted(recording).padding(.top, 26) }
            if !recording.heartZones.isEmpty || !recording.powerZones.isEmpty { SteelZones(recording: recording).padding(.top, Self.gap) }
            if SteelMeasureReading.heartStandsApart(recording.measures), let heart = recording.measures.first(where: { $0.kind == .heart }), heart.isDrawn {
                SteelHead(title: String(localized: "Ton cœur"), trailing: String(localized: "\(heart.total) battements")).padding(.top, Self.gap)
                SteelRanLine(measure: heart.alone, ink: .rose).frame(height: 90).padding(.top, 8)
            }
            SteelDoneRules(recording: recording, usualDay: usualDay).padding(.top, Self.gap)
            SteelDoneDoors(store: store, recording: recording, small: moment(recording))
            pains
            all(recording).padding(.top, 34)
        }
    }

    private func compared(_ recording: SteelRecording, to against: SteelComparison.Against) -> some View {
        let rows = switch against {
        case .plan: store.asked.map { SteelComparison.toPlan(recording, asked: $0) } ?? []
        case .last: store.lastRecording.map { SteelComparison.toLast(recording, last: $0) } ?? []
        }
        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center, spacing: 8) {
                SteelHead(title: String(localized: "Comparée")).fixedSize()
                GlassMenu(word(for: against), size: 17, choices: comparisons.map { option in
                    SteelChoice(title: word(for: option).trimmingCharacters(in: ["."]).capitalizedStart, isChosen: option == against) {
                        withAnimation(.smooth(duration: 0.6)) { self.against = option }
                    }
                })
                Spacer(minLength: 0)
                if against == .plan, let score = recording.detail.plannedSession?.analysis?.complianceScore { SteelScore(score: Int(score.rounded())) }
            }
            if recording.detail.isLift {
                SteelLiftLines(
                    report: SteelLiftReport(
                        recording.detail.strengthSets, asked: against == .plan ? StrengthExerciseDraft.exercises(in: store.asked?.strengthPrescription) : [],
                        last: against == .last ? store.lastRecording?.detail.strengthSets ?? [] : []
                    ),
                    sets: recording.detail.strengthSets, tokenProvider: store.desk.tokenProvider
                )
            } else {
                VStack(spacing: 0) { ForEach(rows) { SteelVersusRow(versus: $0) } }
            }
        }
    }

    private func lifted(_ recording: SteelRecording) -> some View {
        let report = SteelLiftReport(recording.detail.strengthSets)
        var facts: [(value: String, name: String)] = []
        if report.sets > 0 { facts.append(("\(report.sets)", String(localized: "séries"))) }
        if report.kilograms > 0 { facts.append(("\(GuidedStrengthSetTarget.volumeFigure(report.kilograms)) kg", String(localized: "soulevés"))) }
        if let heart = recording.detail.avgHr, heart > 0 { facts.append(("\(Int(heart.rounded()))", String(localized: "battements"))) }
        return SteelFacts(facts: facts)
    }

    private func word(for against: SteelComparison.Against) -> String {
        switch against {
        case .plan: String(localized: "au plan.")
        case .last: String(localized: "au \(store.last?.date.formatted(.dateTime.day().month(.wide).locale(AppLanguage.locale)) ?? "").")
        }
    }

    /// What the coach made of it, or the way to ask.
    @ViewBuilder
    private func reading(_ recording: SteelRecording) -> some View {
        let detail = recording.detail
        if let analysis = detail.plannedSession?.analysis {
            let verdict = SteelComparison.verdict(analysis)
            VStack(alignment: .leading, spacing: 8) {
                SteelHead(title: String(localized: "L’avis du coach"))
                SteelWordFlow {
                    SteelSentence(verdict.lead, size: 20)
                    GlassWord(verdict.word, size: 17) { findings = analysis }
                }
                if let next = analysis.recommendation ?? analysis.summary {
                    Text(next).font(SteelType.font(16)).lineSpacing(3).fixedSize(horizontal: false, vertical: true)
                }
                if let asking = store.isAsking ? String(localized: "Ton coach lit ta séance.") : store.notice {
                    Text(asking).font(SteelType.note).foregroundStyle(SharpitColor.slate).padding(.top, 6)
                }
            }
            .steelPush(item: $findings) { SteelFindingsPage(analysis: $0, small: moment(recording)) }
        } else if let narrative = detail.narrativeAnalysis {
            VStack(alignment: .leading, spacing: 8) {
                SteelHead(title: String(localized: "L’avis du coach"))
                Text(narrative.headline).font(SteelType.font(17, weight: .semibold)).fixedSize(horizontal: false, vertical: true)
                Text(narrative.narrative).font(SteelType.font(16)).lineSpacing(3).lineLimit(showsWords ? nil : 3)
                    .fixedSize(horizontal: false, vertical: true)
                if !showsWords { GlassWord(String(localized: "Lire la suite"), size: 17) { withAnimation(.smooth) { showsWords = true } } }
            }
        } else if detail.plannedSession?.awaitsAnalysis(sessionDate: detail.date, duration: detail.duration) == true {
            Text("Ton coach lit ta séance.").font(SteelType.label).foregroundStyle(SharpitColor.slate)
        } else {
            VStack(alignment: .leading, spacing: 10) {
                SteelSoftButton(store.isAsking ? String(localized: "Ton coach lit ta séance") : String(localized: "Demander l’avis du coach")) { Task { await store.askCoach() } }
                    .disabled(store.isAsking).opacity(store.isAsking ? 0.6 : 1)
                if let notice = store.notice { Text(notice).font(SteelType.note).foregroundStyle(SharpitColor.slate) }
            }
        }
    }

    @ViewBuilder
    private var pains: some View {
        if !store.pains.isEmpty || store.adaptFocus != nil {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(store.pains) { pain in
                    SteelItem(name: pain.zone.title, note: pain.standing, mark: SteelEngraving(mark: .symbol("bandage.fill"), ink: .rose, isLit: true)) {
                        GlassWord(String(localized: "comment ?"), size: 17) { checking = pain }
                    }
                }
                if let focus = store.adaptFocus {
                    SteelSoftButton(String(localized: "Alléger la suite")) { open(.adapter(focus)) }.padding(.top, 14)
                }
            }
            .padding(.top, 30)
        }
    }

    private func all(_ recording: SteelRecording) -> some View {
        VStack(alignment: .leading, spacing: 22) {
            Button { withAnimation(.snappy) { showsAll.toggle() } } label: {
                HStack(spacing: 8) {
                    Text("Tous les chiffres").font(SteelType.font(16, weight: .medium))
                    Image(systemName: "chevron.down").font(.system(size: 13, weight: .semibold)).rotationEffect(.degrees(showsAll ? 180 : 0))
                }
                .padding(.horizontal, 20)
                .frame(minHeight: 48)
                .contentShape(.capsule)
            }
            .buttonStyle(.plain)
            .steelGlass()
            .accessibilityValue(showsAll ? String(localized: "Ouvert") : String(localized: "Fermé"))
            if showsAll {
                SteelFacts(facts: SteelDoneFacts.facts(of: recording)).transition(.scale(scale: 0.9, anchor: .topLeading).combined(with: .opacity))
                if let notes = recording.detail.notes, !notes.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        SteelHead(title: String(localized: "Tes notes"))
                        Text(notes).font(SteelType.label).lineSpacing(2).fixedSize(horizontal: false, vertical: true)
                    }
                }
                if let goal = recording.detail.goal ?? nil {
                    SteelItem(String(localized: "Courue pour"), goal.title)
                } else if let goal = recording.detail.plannedSession?.goal {
                    SteelItem(String(localized: "Prépare"), goal.title)
                }
            }
        }
    }

    // MARK: - Asking

    private func discuss() {
        guard let detail = store.recording?.detail else { return }
        var context = CoachDiscuss.describe(.activity(activityId: detail.id), name: detail.title ?? detail.type.label)
        context.symbol = detail.face.symbol
        open(.discuss(context))
    }

    private var menu: [SteelChoice] {
        guard let detail = store.recording?.detail else { return [] }
        func choice(_ title: String, _ effect: String? = nil, symbol: String, _ act: @escaping () -> Void) -> SteelChoice {
            SteelChoice(title: title, effect: effect, symbol: symbol, action: act)
        }
        var choices: [SteelChoice] = []
        if let goal = store.openGoal {
            choices.append(choice(String(localized: "Objectif atteint"), goal.title, symbol: "checkmark.seal") { withAnimation(.smooth) { store.reachGoal() } })
        }
        if detail.plannedSession?.analysis != nil, detail.plannedSession?.id != nil, !store.isAsking {
            choices.append(choice(String(localized: "Relire ma séance"), symbol: "arrow.clockwise") { Task { await store.askCoach() } })
        }
        if store.mutator != nil {
            choices.append(SteelChoice(title: String(localized: "Changer de sport"), effect: String(localized: "Pour l’instant : \(detail.type.label.lowercasedFirst)"), symbol: "arrow.triangle.2.circlepath", children: sports))
        }
        if let planned = detail.plannedSession, planned.id != nil {
            choices.append(choice(String(localized: "La détacher du plan"), planned.title.map { String(localized: "Ce n’était pas « \($0) »") }, symbol: "calendar.badge.minus") { withAnimation(.smooth) { store.detach() } })
        }
        if let mutator = store.mutator {
            choices.append(choice(String(localized: "Corriger les chiffres"), symbol: "pencil") { form = ActivityEditing(id: detail.id, draft: ActivityDraft(detail: detail), mutator: mutator) })
            choices.append(detail.goal == nil
                ? choice(String(localized: "C’était une course"), String(localized: "La relier à un objectif"), symbol: "flag.checkered") { isPickingGoal = true }
                : choice(String(localized: "Ce n’était pas une course"), detail.goal?.title, symbol: "flag.slash") { store.link(goal: nil) })
            choices.append(SteelChoice(title: String(localized: "Supprimer"), isDestructive: true) { isDeleting = true })
        }
        return choices
    }

    private var sports: [SteelChoice] {
        ActivityDraft.sports.map { sport in
            SteelChoice(title: sport.label, isChosen: store.recording?.detail.type == sport) {
                store.change(sport: sport)
            }
        }
    }
}
