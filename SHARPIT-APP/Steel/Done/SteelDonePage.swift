import SwiftUI

/// A session done. The engraved map grows out of the day and climbs to the top, the line under it comes
/// along; a figure touched changes what both say, a finger on the line reads the moment.
struct SteelDonePage: View {
    let store: SteelDoneStore
    let usualDay: Double?
    let back: String
    let flight: SteelFlight
    let close: () -> Void
    let open: SteelOpener

    @State private var from: SteelMeasure.Kind?
    @State private var shown: SteelMeasure.Kind?
    @State private var blend = 1.0
    @State private var finger: Double?
    @State private var against: SteelComparison.Against?
    @State private var asking: Question?
    @State private var showsAll = false
    @State private var showsWords = false
    @State private var isMapOpen = false
    @State private var isDeleting = false
    @State private var checking: PainReassessment?
    @State private var form: ActivityEditing?
    @State private var isPickingGoal = false
    @Namespace private var doors
    @Namespace private var figure
    @Environment(ProStore.self) private var pro: ProStore?
    @Environment(\.dynamicTypeSize) private var typeSize

    private enum Question { case effort, menu, sport, against, why }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                head.zIndex(4)
                if let recording = store.recording {
                    sentence(recording).padding(.top, 8).zIndex(3)
                    record
                    drawing(recording).padding(.top, 14)
                    below(recording).padding(.top, 16).opacity(flight.words)
                } else if let failure = store.failure {
                    SteelWordFlow {
                        SteelSentence(String(localized: "Je n’arrive pas à la lire,"), size: 26)
                        GlassWord(String(localized: "réessayer ?")) { Task { await store.load() } }
                    }
                    .padding(.top, 8)
                    Text(failure).font(SteelType.label).opacity(0.82).padding(.top, 10)
                } else {
                    SteelSentence(String(localized: "Je lis ta séance"), size: 26).padding(.top, 8).opacity(flight.words)
                }
            }
            .steelColumn()
            .padding(.top, 10)
            .padding(.bottom, 110)
        }
        .steelScroll()
        .steelPullsClosed(close: close)
        .overlay(alignment: .bottom) { SteelLeafBar(back: back, close: close, openCoach: discuss).opacity(flight.words) }
        .task { await store.load() }
        .onChange(of: store.recording?.opening, initial: true) { _, kind in if shown == nil || !isKnown(shown) { shown = kind } }
        .onChange(of: comparisons, initial: true) { _, found in if against.map(found.contains) != true { against = found.first } }
        .fullScreenCover(isPresented: $isMapOpen) {
            if let recording = store.recording {
                SteelMapPage(recording: recording, small: moment(recording), kind: shown).navigationTransition(.zoom(sourceID: "map", in: doors))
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
        .sheet(isPresented: Bindable(store).needsPro) { if let pro { SharpitProPaywallSheet(store: pro) } }
        .alert("Supprimer cette séance ?", isPresented: $isDeleting) {
            Button("Supprimer", role: .destructive) { Task { if await store.delete() { close() } } }
            Button("Annuler", role: .cancel) {}
        } message: {
            Text("Elle disparaît de ton historique, de ta charge et du plan qu’elle validait. Une séance synchronisée depuis une montre peut revenir à la prochaine synchronisation.")
        }
    }

    // MARK: - Head

    private var head: some View {
        Text(store.recording.map(moment) ?? " ")
            .font(SteelType.note).opacity(0.76)
            .steelLands(.when, size: 15)
            .frame(maxWidth: .infinity, minHeight: 20, alignment: .leading)
            .padding(.trailing, 60)
            .overlay(alignment: .topTrailing) { ball }
    }

    /// « Tempo, mercredi 9 à 18 h 31 ».
    private func moment(_ recording: SteelRecording) -> String {
        let detail = recording.detail
        let name = SteelSessionReading.titled(detail.plannedSession?.title ?? detail.title, sport: detail.type).name
        let parts = Calendar.current.dateComponents([.hour, .minute], from: detail.date)
        let clock = SteelWords.clock(Double(parts.hour ?? 0) + Double(parts.minute ?? 0) / 60)
        return String(localized: "\(name), \(SteelWords.inline(SteelWords.date(detail.date))) à \(clock)")
    }

    private var ball: some View {
        let detail = store.recording?.detail
        return Button { ask(.menu) } label: {
            SteelKnob(symbol: (detail?.type ?? .other).steelSymbol, heat: detail?.rpe.map { min(1, 0.4 + $0 / 10 * 0.6) } ?? 0.62, diameter: 36)
                .frame(width: 54, height: 54).contentShape(.circle)
        }
        .buttonStyle(.plain)
        .steelLands(.ball, size: 36)
        .accessibilityLabel(detail?.type.label ?? String(localized: "Séance"))
        .accessibilityHint("Corriger ou supprimer cette séance")
        .offset(x: 10, y: -14)
        .overlay(alignment: .topTrailing) {
            Color.clear.frame(width: 286, height: 1)
                .steelChoices(menu, isOpen: isAsking(.menu), width: 286, from: 0.9, drop: 46)
                .steelChoices(sports, isOpen: isAsking(.sport), width: 240, from: 0.9, drop: 46)
        }
    }

    /// « 40 min, c’était facile. »
    private func sentence(_ recording: SteelRecording) -> some View {
        let length = recording.detail.duration.map { SteelWords.duration(Int(($0 / 60).rounded())) }
        return SteelAsk(
            lead: length.map { String(localized: "\($0), c’était") } ?? String(localized: "C’était"),
            word: recording.detail.rpe.map { SteelEffortWord(rpe: $0).name.lowercasedFirst + "." } ?? String(localized: "comment ?"),
            choices: SteelEffortWord.allCases.map { word in
                SteelChoice(title: word.name, isChosen: recording.detail.rpe.map { SteelEffortWord(rpe: $0) } == word) {
                    withAnimation(.snappy) {
                        asking = nil
                        store.answer(word)
                    }
                }
            },
            isOpen: isAsking(.effort), width: 230
        ) { $0.opacity(flight.words) } word: { $0.opacity(flight.words) }
    }

    @ViewBuilder
    private var record: some View {
        if !store.records.isEmpty {
            HStack(spacing: 8) {
                SteelEngraving(mark: .symbol("trophy.fill"), ink: .gold, isLit: true, size: 22)
                Text("Record : \(store.records.map { $0.label.lowercasedFirst }.joined(separator: ", "))").font(SteelType.label)
            }
            .padding(.top, 10)
            .opacity(flight.words)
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
            if recording.detail.type == .strength {
                SteelWorkedBody(sets: recording.detail.strengthSets).opacity(flight.words)
            } else if showsLanes(recording) {
                SteelSwimLanes(recording: recording).opacity(flight.words)
            } else if recording.hasRoute, recording.detail.type != .hike {
                Button { isMapOpen = true } label: {
                    SteelRoutePlate(
                        ground: SteelGrounds.shared.ground(of: store.id, for: .plate), morph: morph, grown: flight.homes[.map] == nil ? 1 : flight.progress,
                        blend: blend, finger: finger, label: mapLabel(recording)
                    )
                }
                .buttonStyle(.plain)
                .matchedTransitionSource(id: "map", in: doors)
                .accessibilityHint("Ouvre la carte entière")
                .modifier(SteelRise(home: flight.homes[.map]?.frame, progress: flight.progress, words: flight.words))
                .task { await SteelGrounds.shared.cut(store.id, route: recording.route, for: .plate) }
            }
            // A lift's own figures stand under what was lifted: a strength session has no route and no pace.
            if recording.detail.type != .strength { figures(recording).padding(.top, 14).opacity(flight.words) }
            if measure(shown) != nil, !showsLanes(recording), recording.detail.type != .strength {
                trace(recording).padding(.top, 4)
                if recording.detail.type == .hike, recording.hasRoute {
                    SteelSoftButton(String(localized: "Voir la carte"), symbol: "map") { isMapOpen = true }
                        .matchedTransitionSource(id: "map", in: doors).padding(.top, 20).opacity(flight.words)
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
        let first = Array(recording.measures.prefix(4))
        let columns = Array(repeating: GridItem(.flexible(), spacing: 0), count: typeSize.isAccessibilitySize ? 2 : max(1, first.count))
        return LazyVGrid(columns: columns, spacing: 6) {
            ForEach(first) { measure in
                Button { show(measure) } label: {
                    VStack(spacing: 0) {
                        Text(finger.map(measure.reading) ?? measure.total).font(SteelType.font(21, weight: .medium, relativeTo: .title3)).tracking(-0.7)
                            .monospacedDigit().contentTransition(.numericText())
                        Text(finger == nil ? measure.unit : unit(of: measure, in: recording)).font(SteelType.font(12, relativeTo: .caption)).opacity(0.8)
                    }
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .frame(maxWidth: .infinity, minHeight: 56)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .allowsHitTesting(measure.isDrawn && !showsLanes(recording))
                .background {
                    if measure.kind == shown, measure.isDrawn, !showsLanes(recording) {
                        Color.clear.glassEffect(.regular.interactive(), in: .rect(cornerRadius: 20)).matchedGeometryEffect(id: "on", in: figure)
                    }
                }
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(measure.kind == shown ? .isSelected : [])
            }
        }
        .animation(.snappy, value: shown)
    }

    private func unit(of measure: SteelMeasure, in recording: SteelRecording) -> String {
        switch measure.kind {
        case .distance: String(localized: "à \(Int((finger ?? 0) * (recording.detail.duration ?? 0) / 60)) min")
        case .climb: String(localized: "d’altitude")
        default: measure.unit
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
                morph: morph, grown: flight.homes[.line] == nil ? 1 : flight.progress, blend: blend, share: share,
                ghost: ghost?.drawn, presence: ghost == nil ? 0 : flight.words, finger: finger, tall: traceHeight
            )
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
        .modifier(SteelRise(home: flight.homes[.line]?.frame, progress: flight.progress, words: flight.words))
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
            if let against {
                compared(recording, to: against).zIndex(3)
            } else if recording.detail.type == .strength {
                SteelLiftLines(report: SteelLiftReport(recording.detail.strengthSets), tokenProvider: store.desk.tokenProvider).padding(.top, 14)
            }
            if recording.detail.type == .strength { lifted(recording).padding(.top, 26) }
            SteelDoneRules(recording: recording, usualDay: usualDay).padding(.top, against == nil ? 10 : 38)
            if recording.measures.count > 4, let heart = recording.measures.first(where: { $0.kind == .heart }), heart.isDrawn {
                SteelSentence(String(localized: "Et ton cœur, \(heart.total) battements."), size: 26).padding(.top, 34)
                SteelRanLine(measure: heart.alone, ink: .rose).frame(height: 90).padding(.top, 8)
            }
            if recording.zones.contains(where: { $0.seconds > 0 }) { SteelZones(recording: recording).padding(.top, 40) }
            reading(recording).padding(.top, 40).zIndex(2)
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
            HStack(alignment: .center, spacing: 6) {
                SteelAsk(
                    lead: String(localized: "Comparée"), word: word(for: against), choices: comparisons.map { option in
                        SteelChoice(title: word(for: option).trimmingCharacters(in: ["."]).capitalizedStart, isChosen: option == against) {
                            withAnimation(.snappy) { asking = nil }
                            withAnimation(.smooth(duration: 0.6)) { self.against = option }
                        }
                    }, isOpen: isAsking(.against), opensUp: true
                )
                if against == .plan, let score = recording.detail.plannedSession?.analysis?.complianceScore {
                    VStack(alignment: .trailing, spacing: -1) {
                        Text(verbatim: "\(Int(score.rounded()))").font(SteelType.font(26, weight: .medium, relativeTo: .title2)).tracking(-1)
                        Text("conformité").font(SteelType.font(12, relativeTo: .caption)).opacity(0.8)
                    }
                    .fixedSize()
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Conformité, \(Int(score.rounded())) sur 100")
                }
            }
            if recording.detail.type == .strength {
                SteelLiftLines(
                    report: SteelLiftReport(
                        recording.detail.strengthSets, asked: against == .plan ? StrengthExerciseDraft.exercises(in: store.asked?.strengthPrescription) : [],
                        last: against == .last ? store.lastRecording?.detail.strengthSets ?? [] : []
                    ),
                    tokenProvider: store.desk.tokenProvider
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
            let findings = SteelFindings(analysis)
            VStack(alignment: .leading, spacing: 4) {
                SteelWordFlow {
                    SteelSentence(verdict.lead, size: 26)
                    GlassWord(verdict.word) { ask(.why) }
                }
                .steelPanel(isOpen: isAsking(.why), width: 340, from: 0.7, opensUp: true) { findings }
                if let next = analysis.recommendation ?? analysis.summary {
                    Text(next).font(SteelType.label).lineSpacing(2).opacity(0.8).fixedSize(horizontal: false, vertical: true)
                }
            }
        } else if let narrative = detail.narrativeAnalysis {
            VStack(alignment: .leading, spacing: 10) {
                SteelSentence(narrative.headline, size: 24)
                Text(narrative.narrative).font(SteelType.label).lineSpacing(2).opacity(0.82).lineLimit(showsWords ? nil : 3)
                    .fixedSize(horizontal: false, vertical: true)
                if !showsWords { GlassWord(String(localized: "Lire la suite"), size: 17) { withAnimation(.smooth) { showsWords = true } } }
            }
        } else if detail.plannedSession?.awaitsAnalysis(sessionDate: detail.date, duration: detail.duration) == true {
            Text("Ton coach lit ta séance.").font(SteelType.label).opacity(0.82)
        } else {
            VStack(alignment: .leading, spacing: 10) {
                SteelSoftButton(store.isAsking ? String(localized: "Ton coach lit ta séance") : String(localized: "Demander l’avis du coach")) { Task { await store.askCoach() } }
                    .disabled(store.isAsking).opacity(store.isAsking ? 0.6 : 1)
                if let notice = store.notice { Text(notice).font(SteelType.note).opacity(0.8) }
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
                    Text("Tous les chiffres").font(SteelType.font(17, weight: .medium))
                    Image(systemName: "chevron.down").font(.system(size: 13, weight: .semibold)).rotationEffect(.degrees(showsAll ? 180 : 0))
                }
                .padding(.horizontal, 20)
                .frame(minHeight: 48)
                .contentShape(.capsule)
            }
            .buttonStyle(.plain)
            .glassEffect(.regular.interactive(), in: .capsule)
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

    private func ask(_ question: Question) { withAnimation(.snappy) { asking = asking == question ? nil : question } }

    private func isAsking(_ question: Question) -> Binding<Bool> {
        Binding(get: { asking == question }, set: { asking = $0 ? question : nil })
    }

    private func discuss() {
        guard let detail = store.recording?.detail else { return }
        open(.discuss(CoachDiscuss.describe(.activity(activityId: detail.id), name: detail.title ?? detail.type.label)))
    }

    private var menu: [SteelChoice] {
        guard let detail = store.recording?.detail else { return [] }
        func choice(_ title: String, _ effect: String? = nil, _ act: @escaping () -> Void) -> SteelChoice {
            SteelChoice(title: title, effect: effect) {
                withAnimation(.snappy) { asking = nil }
                act()
            }
        }
        var choices: [SteelChoice] = []
        if store.mutator != nil {
            choices.append(SteelChoice(title: String(localized: "Changer de sport"), effect: String(localized: "Pour l’instant : \(detail.type.label.lowercasedFirst)")) { ask(.sport) })
        }
        if let planned = detail.plannedSession, planned.id != nil {
            choices.append(choice(String(localized: "La détacher du plan"), planned.title.map { String(localized: "Ce n’était pas « \($0) »") }) { withAnimation(.smooth) { store.detach() } })
        }
        if let mutator = store.mutator {
            choices.append(choice(String(localized: "Corriger les chiffres")) { form = ActivityEditing(id: detail.id, draft: ActivityDraft(detail: detail), mutator: mutator) })
            choices.append(detail.goal == nil
                ? choice(String(localized: "C’était une course"), String(localized: "La relier à un objectif")) { isPickingGoal = true }
                : choice(String(localized: "Ce n’était pas une course"), detail.goal?.title) { store.link(goal: nil) })
            choices.append(choice(String(localized: "Supprimer")) { isDeleting = true })
        }
        return choices
    }

    private var sports: [SteelChoice] {
        ActivityDraft.sports.map { sport in
            SteelChoice(title: sport.label, isChosen: store.recording?.detail.type == sport) {
                withAnimation(.snappy) { asking = nil }
                store.change(sport: sport)
            }
        }
    }
}

/// Climbs from where the day showed it, keeping its own size to the plate itself.
private struct SteelRise: ViewModifier, Animatable {
    let home: CGRect?
    var progress: Double
    let words: Double

    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    func body(content: Content) -> some View {
        let away = home == nil ? 0 : 1 - progress
        let from = home?.minY ?? 0
        return content
            .visualEffect { content, proxy in content.offset(y: (from - proxy.frame(in: .global).minY) * away) }
            .opacity(home == nil ? words : 1)
    }
}

/// What the coach read in it: what held, then what to watch.
private struct SteelFindings: View {
    private let lines: [(symbol: String, text: String)]

    init(_ analysis: V1PlannedSessionAnalysis) {
        let good = (analysis.strengths ?? []).prefix(3).map { ("checkmark", $0) }
        let watch = (analysis.improvements ?? []).prefix(2).map { ("arrow.up.right", $0) }
        let said = good + watch
        lines = said.isEmpty ? (analysis.remarks ?? [analysis.summary].compactMap(\.self)).prefix(3).map { ("circle.fill", $0) } : said
    }

    var body: some View {
        SteelPanel {
            ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                HStack(alignment: .firstTextBaseline, spacing: 14) {
                    Image(systemName: line.symbol).font(.system(size: line.symbol == "circle.fill" ? 6 : 14, weight: .semibold)).frame(width: 18).opacity(0.8)
                    Text(line.text).font(SteelType.font(16)).lineSpacing(1).fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 9)
                .accessibilityElement(children: .combine)
            }
        }
    }
}
