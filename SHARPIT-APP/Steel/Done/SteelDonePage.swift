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
    @State private var findings: V1PlannedSessionAnalysis?
    @State private var showsWords = false
    @State private var isCelebrating = false
    @State private var isMapOpen = false
    @State private var isDeleting = false
    @State private var checking: PainReassessment?
    @State private var isCorrecting = false
    @State private var isPickingGoal = false
    @State private var isSharing = false
    /// « lines » : every line together, pushed over this page.
    @State private var leaf: Leaf?
    /// The name while it is written.
    @State private var naming: String?
    @FocusState private var isNaming: Bool
    /// The head has gone under the bar, which then says the session's name.
    @State private var isUnder = false
    @State private var isMoved = false
    @State private var barHeight: CGFloat = 116

    private enum Leaf: Hashable { case lines }

    /// The sport of a race the whole page reads; nil for the race itself.
    @State private var leg: Int?
    private var read: SteelRecording? { store.recording.map { race in leg.flatMap { race.legs[$0] } ?? race } }

    @Environment(ProStore.self) private var pro: ProStore?
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var run = 0.0

    var body: some View {
        ScrollView {
            if let recording = read, recording.hasRoute { hero(recording).id(recording.groundId) }
            VStack(alignment: .leading, spacing: 0) {
                if let recording = read {
                    head(recording).padding(.top, recording.hasRoute ? 20 : 10)
                    if leg == nil {
                        record
                        reached(recording)
                    }
                    let order = leg == nil ? SteelDonePart.order(of: recording.detail.type, isLift: recording.detail.isLift) : SteelDonePart.read(of: recording.detail.type)
                    // What is said of it, then what was measured.
                    let said = order.prefix { [.felt, .pains, .coach].contains($0) }
                    SteelSides(lift: 16) {
                    if let race = store.recording, SteelRace.legs(of: race.detail).count > 1 {
                        SteelRacedLegs(recording: race, picked: $leg) { open(.activity($0)) }.padding(.top, SharpitSpacing.lg)
                    }
                    if let score = recording.detail.plannedSession?.analysis?.complianceScore {
                        SteelScore(score: Int(score.rounded()), why: store.asked.flatMap { SteelComparison.why(recording, asked: $0) }).padding(.top, SharpitSpacing.lg)
                    }
                    Group { if recording.detail.isLift { lifted(recording) } else { figures(recording) } }.padding(.top, SharpitSpacing.xl)
                    // A panel opens over what stands below its word.
                    ForEach(Array(said.enumerated()), id: \.element) { index, part in section(part, of: recording).zIndex(part == .felt ? 100 : Double(order.count - index)) }
                    } trailing: {
                        ForEach(Array(order.dropFirst(said.count).enumerated()), id: \.element) { index, part in section(part, of: recording).zIndex(Double(order.count - index)) }
                    }
                } else if let failure = store.failure {
                    SteelWordFlow {
                        SteelSentence(String(localized: "Je n’arrive pas à la lire,"), size: 26)
                        GlassWord(String(localized: "réessayer ?")) { Task { await store.load() } }
                    }
                    .padding(.top, SharpitSpacing.xs)
                    Text(failure).font(SteelType.label).foregroundStyle(SharpitColor.slate).padding(.top, SharpitSpacing.sm)
                } else {
                    SteelDonePending()
                }
            }
            .steelColumn(.wide)
            .padding(.top, 2)
            .padding(.bottom, 32)
        }
        .steelScroll()
        // At rest over the map the bar has nothing to hide.
        .scrollEdgeEffectHidden(read?.hasRoute == true && !isMoved, for: .top)
        .onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y + $0.contentInsets.top > 12 } action: { _, next in isMoved = next }
        // The bar takes the name once the sentence has gone under it.
        .onScrollGeometryChange(for: Bool.self) { [head = headDepth] in $0.contentOffset.y + $0.contentInsets.top > head } action: { _, next in
            withAnimation(SharpitMotion.gated(.easeOut(duration: 0.2))) { isUnder = next }
        }
        .onGeometryChange(for: CGFloat.self) { $0.safeAreaInsets.top } action: { barHeight = $0 }
        .steelBar(isUnder ? read?.detail.said.name ?? "" : "", choices: menu, openCoach: discuss)
        .toolbar {
            if store.recording != nil {
                ToolbarItem(placement: .topBarTrailing) { Button("Partager", systemImage: "square.and.arrow.up") { isSharing = true } }
            }
        }
        .steelPage()
        .sharpitOnscreenEntity(WidgetSnapshot.link("/activity/\(store.id)"))
        .task { await store.load() }
        // A fresh record is a win: paper falls once, the first time its session is seen (ADR 0045).
        .overlay { if isCelebrating { GuidedConfetti().ignoresSafeArea() } }
        .onChange(of: store.recording != nil && ActivityWinsReadout.isFresh(store.records), initial: true) { _, isWin in
            guard isWin, ActivityCelebrations.claim(store.id) else { return }
            SharpitHaptics.play(.success)
            isCelebrating = true
        }
        .onChange(of: store.recording?.opening, initial: true) { _, kind in if shown == nil || !isKnown(shown) { shown = kind } }
        // Another sport opens on its own line.
        .onChange(of: leg) { (from, shown, finger, run) = (nil, read?.opening, nil, 0) }
        .steelSheet(isPresented: $isMapOpen) {
            if let recording = read {
                SteelMapPage(recording: recording, small: moment(recording), kind: shown)
            }
        }
        .steelSheet(isPresented: $isSharing) { if let recording = store.recording { SteelDoneSharePage(recording: recording) } }
        .steelPush(item: $leaf) { _ in if let recording = read { SteelLinesPage(recording: recording, small: recording.detail.said.name) } }
        .steelSheet(item: $checking) { pain in
            if let zones = store.zones { SteelCheckPage(zones: zones, zone: pain.zone, after: store.zoneSession) { await store.checkin(pain, $0) } }
        }
        .steelSheet(isPresented: $isCorrecting) {
            if let detail = store.recording?.detail { SteelCorrectPage(store: store, detail: detail) }
        }
        .steelSheet(isPresented: $isPickingGoal) {
            if let detail = store.recording?.detail { SteelRacePage(linked: detail.goalId, date: detail.date, read: store.readGoals) { store.link(goal: $0) } }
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
        return String(localized: "\(name), \(SteelWords.inline(SteelWords.date(detail.date))) à \(SteelMomentLines.hour(of: detail.date))")
    }

    /// Between two parts of the page.
    private static let gap: CGFloat = 40

    /// How far down the sentence stands.
    private var headDepth: CGFloat {
        read?.hasRoute == true ? SteelDoneHero.height(isWide: sizeClass == .regular) - barHeight + 50 : 60
    }

    private func hero(_ recording: SteelRecording) -> some View {
        SteelDoneHero(recording: recording, ground: SteelGrounds.shared.ground(of: recording.groundId, for: .head), morph: morph, blend: blend, run: run) { isMapOpen = true }
        // From the very top of the screen: a scroll view starts its content under the bar.
        .padding(.top, -barHeight)
        // The route is run once, when its map is there.
        .onChange(of: SteelGrounds.shared.ground(of: recording.groundId, for: .head) != nil, initial: true) { _, isThere in
            guard isThere, run == 0 else { return }
            withAnimation(reduceMotion ? nil : .easeInOut(duration: 1.6)) { run = 1 }
        }
        .task { await SteelGrounds.shared.cut(recording.groundId, route: recording.route, for: .head) }
    }

    /// The session in a sentence, as Jour and Saison open, its sign as tall as two lines of it.
    private func head(_ recording: SteelRecording) -> some View {
        let detail = recording.detail
        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 14) {
                SteelSportTile(sport: detail.face, type: detail.type, size: 64, isGlass: true)
                if let naming {
                    TextField("Titre", text: Binding(get: { naming }, set: { self.naming = $0 }))
                        .font(SteelType.font(26, weight: .semibold, relativeTo: .title2)).tracking(-0.4)
                        .submitLabel(.done).focused($isNaming)
                        .onAppear { isNaming = true }
                        .onSubmit(rename)
                        .onChange(of: isNaming) { _, isWriting in if !isWriting { rename() } }
                } else {
                    SteelSentence(SteelDoneFacts.sentence(of: recording)).accessibilityAddTraits(.isHeader)
                }
            }
            VStack(alignment: .leading, spacing: 5) {
                Label {
                    Text(SteelMomentLines.time(of: detail)).fixedSize(horizontal: false, vertical: true)
                } icon: { Image(systemName: "calendar").frame(width: 18) }
                if let credit = detail.credit {
                    Label { Text(credit) } icon: { Image("Provider/Garmin").resizable().scaledToFit().frame(width: 16, height: 16).clipShape(.rect(cornerRadius: 4, style: .continuous)).frame(width: 18).alignmentGuide(.firstTextBaseline) { $0[.bottom] - 3 } }
                }
            }
            .labelStyle(SteelSignedLine())
            .font(SteelType.note).foregroundStyle(SharpitColor.slate)
        }
    }

    /// A quiet line behind its sign, the signs one under the other.
    private struct SteelSignedLine: LabelStyle {
        func makeBody(configuration: Configuration) -> some View {
            HStack(alignment: .firstTextBaseline, spacing: 7) {
                configuration.icon.accessibilityHidden(true)
                configuration.title
            }
        }
    }

    private func rename() {
        guard let name = naming?.trimmingCharacters(in: .whitespacesAndNewlines), let detail = store.recording?.detail else { return }
        naming = nil
        guard !name.isEmpty else { return }
        var draft = ActivityDraft(detail: detail)
        draft.title = name
        store.correct(draft)
    }

    /// The two answers only the athlete has, on one line.
    private func felt(_ recording: SteelRecording) -> some View {
        let detail = recording.detail
        return SteelFeltLine(
            effort: detail.rpe.flatMap { SteelEffortWord.allCases.firstIndex(of: SteelEffortWord(rpe: $0)) },
            feeling: SessionFeeling(stored: detail.feeling).flatMap { SessionFeeling.allCases.firstIndex(of: $0) }
        ) { ask, place in
            switch ask {
            case .effort: store.answer(SteelEffortWord.allCases[place])
            case .feeling: store.answer(SessionFeeling.allCases[place])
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
            .padding(.top, SharpitSpacing.sm)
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
            .padding(.top, SharpitSpacing.sm)
            .accessibilityElement(children: .combine)
        }
    }

    // MARK: - The plate, the figures, the line

    private func measure(_ kind: SteelMeasure.Kind?) -> SteelMeasure? {
        kind.flatMap { kind in read?.measures.first { $0.kind == kind } }
    }

    private func isKnown(_ kind: SteelMeasure.Kind?) -> Bool { measure(kind)?.isDrawn == true }

    private var morph: SteelMorph { SteelMorph(from: measure(from), to: measure(shown)) }

    /// A pool has no map and no line: its lanes say both.
    private func showsLanes(_ recording: SteelRecording) -> Bool { recording.detail.type == .swim && !recording.swim.isEmpty }

    /// Every figure of the session, to be read: none of them is a button, the line has its own choice.
    private func figures(_ recording: SteelRecording) -> some View {
        let columns = Array(repeating: GridItem(.flexible(), spacing: 12, alignment: .topLeading), count: typeSize.isAccessibilitySize ? 1 : 3)
        return LazyVGrid(columns: columns, alignment: .leading, spacing: 18) {
            // The distance and the time are in the sentence.
            ForEach(recording.measures.filter { $0.kind != .distance }) { SteelFact(value: $0.total, name: $0.unit) }
            ForEach(recording.figures + SteelDoneFacts.facts(of: recording), id: \.name) { SteelFact(value: $0.value, name: $0.name) }
        }
    }

    /// The lines, one at a time, and the way to all of them.
    @ViewBuilder
    private func graphs(_ recording: SteelRecording) -> some View {
        let lines = recording.lines
        if !lines.isEmpty, !recording.detail.isLift {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 12) {
                    SteelHead(title: String(localized: "Tes graphiques"))
                    if lines.count > 1 { SteelExpandButton(name: String(localized: "Toutes les courbes")) { leaf = .lines } }
                }
                if lines.count > 1 { SteelLinePicker(lines: lines, shown: shown, pick: show).padding(.top, SharpitSpacing.sm) }
                SteelDeferred { graph(recording) }.padding(.top, SharpitSpacing.sm)
            }
            .padding(.top, Self.gap)
        }
    }

    @ViewBuilder
    private func graph(_ recording: SteelRecording) -> some View {
        if let measure = measure(shown) {
            let ghost = ghost(for: recording), axis = max(ghost?.axis ?? 1, 0.01)
            VStack(alignment: .leading, spacing: 0) {
                Text(finger.map { recording.moment(of: measure, at: $0) } ?? measure.summary ?? measure.kind.name).font(SteelType.row).monospacedDigit().minimumScaleFactor(0.75)
                if ghost != nil {
                    Text(hasPlan ? "En fond, ce qui était prévu" : "En fond, la fois d’avant").font(SteelType.caption).foregroundStyle(SharpitColor.slate)
                }
                SteelChart(
                    morph: morph, blend: blend, seconds: (recording.detail.duration ?? 0) * axis, share: min(1, 1 / axis), ghost: ghost?.drawn, finger: finger,
                    tall: recording.detail.type == .hike ? 200 : 150
                ) { finger = $0 }
                    .accessibilityElement()
                    .accessibilityLabel("Ta séance minute par minute")
                    .accessibilityValue(finger.map { recording.moment(of: measure, at: $0) } ?? "")
                    .accessibilityAdjustableAction { finger = min(1, max(0, (finger ?? 0) + ($0 == .increment ? 0.05 : -0.05))) }
            }
            .lineLimit(1)
        }
    }

    private func show(_ measure: SteelMeasure) {
        guard measure.kind != shown, measure.isDrawn else { return }
        from = shown
        shown = measure.kind
        blend = 0
        withAnimation(.smooth(duration: 0.55)) { blend = 1 }
    }

    /// What stands behind the line, and how long the axis is against this session.
    private func ghost(for recording: SteelRecording) -> (drawn: SteelTrace.Ghost, axis: Double)? {
        // A plan, or the time before, speaks of the whole race.
        guard leg == nil, let measure = measure(shown), let done = recording.detail.duration, done > 0 else { return nil }
        if hasPlan {
            // Only an effort is asked: a height or a kilometre is not.
            guard measure.kind == .heart || measure.kind == .power, let asked = store.asked,
                  let shape = SteelLegReading.shape(of: SteelLegReading.legs(of: asked)) else { return nil }
            let length = shape.reduce(0) { $0 + $1.seconds }
            let profile = SteelProfile(shape)
            let axis = max(done, length)
            return (.init(rise: profile.rise.map { pow($0, 1.4) }, heat: profile.heat, share: length / axis), axis / done)
        } else {
            guard let last = store.lastRecording, let length = last.detail.duration,
                  let other = last.measures.first(where: { $0.kind == measure.kind }), other.isDrawn else { return nil }
            let axis = max(done, length)
            return (.init(rise: measure.rise(of: other), share: length / axis), axis / done)
        }
    }

    // MARK: - Further down

    private var hasPlan: Bool { store.asked != nil || store.recording?.detail.plannedSession?.analysis != nil }

    /// One part of the page; nothing where the session has none of it.
    @ViewBuilder
    private func section(_ part: SteelDonePart, of recording: SteelRecording) -> some View {
        let detail = recording.detail
        switch part {
        case .felt: felt(recording).padding(.top, Self.gap)
        case .pains: pains
        case .coach: reading(recording).padding(.top, Self.gap)
        case .lanes:
            if showsLanes(recording) {
                VStack(alignment: .leading, spacing: 14) {
                    SteelHead(title: String(localized: "Tes blocs"), trailing: String(localized: "aux 100 m"))
                    SteelSwimLanes(recording: recording)
                }
                .padding(.top, Self.gap)
            }
        case .exercises:
            VStack(alignment: .leading, spacing: 10) {
                SteelHead(title: String(localized: "Tes exercices"))
                SteelLiftLines(
                    report: SteelLiftReport(
                        detail.strengthSets, asked: StrengthExerciseDraft.exercises(in: store.asked?.strengthPrescription), last: store.lastRecording?.detail.strengthSets ?? []
                    ),
                    sets: detail.strengthSets, tokenProvider: store.desk.tokenProvider
                )
            }
            .padding(.top, Self.gap)
        case .muscles:
            let loads = detail.isLift ? SteelMuscleLoad.of(detail.strengthSets) : SteelMuscleLoad.of(detail.type)
            if !loads.isEmpty { SteelWorkedMuscles(loads: loads).padding(.top, Self.gap) }
        case .zones: if !recording.heartZones.isEmpty || !recording.powerZones.isEmpty { SteelZones(recording: recording).padding(.top, Self.gap) }
        case .graphs: graphs(recording)
        case .load: SteelDoneRules(recording: recording, usualDay: usualDay).padding(.top, Self.gap)
        case .kilometres: if !recording.splits.isEmpty { SteelKilometres(recording: recording).padding(.top, Self.gap) }
        case .routines: SteelDoneDoors(store: store, recording: recording, small: moment(recording))
        case .notes: notes(recording)
        case .goal: goal(recording)
        }
    }

    private func lifted(_ recording: SteelRecording) -> some View {
        let report = SteelLiftReport(recording.detail.strengthSets)
        var facts: [(value: String, name: String)] = []
        if report.sets > 0 { facts.append(("\(report.sets)", String(localized: "séries"))) }
        if report.kilograms > 0 { facts.append(("\(GuidedStrengthSetTarget.volumeFigure(report.kilograms)) kg", String(localized: "soulevés"))) }
        if let heart = recording.detail.avgHr, heart > 0 { facts.append(("\(Int(heart.rounded()))", String(localized: "battements"))) }
        return SteelFacts(facts: facts + SteelDoneFacts.facts(of: recording))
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
                if let narrative = detail.narrativeAnalysis { SteelFoldedItem(name: narrative.headline) { Text(narrative.narrative) } }
                if let asking = store.isAsking ? String(localized: "Ton coach lit ta séance.") : store.notice {
                    Text(asking).font(SteelType.note).foregroundStyle(SharpitColor.slate).padding(.top, SharpitSpacing.xs)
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
        if !store.pains.isEmpty || store.adaptFocus != nil || store.health != nil {
            VStack(alignment: .leading, spacing: 0) {
                if let health = store.health { SteelHealthAsked(asked: health) { answer in withAnimation(.snappy) { store.answerHealth(answer) } } }
                ForEach(store.pains) { pain in
                    SteelItem(name: pain.zone.title, note: pain.standing, mark: SteelEngraving(mark: .symbol("bandage.fill"), ink: .rose, isLit: true)) {
                        GlassWord(String(localized: "comment ?"), size: 17) { checking = pain }
                    }
                }
                if let focus = store.adaptFocus {
                    SteelSoftButton(String(localized: "Alléger la suite")) { open(.adapter(focus)) }.padding(.top, SharpitSpacing.md)
                }
            }
            .padding(.top, SharpitSpacing.xl)
        }
    }

    @ViewBuilder
    private func notes(_ recording: SteelRecording) -> some View {
        if let notes = recording.detail.notes, !notes.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                SteelHead(title: String(localized: "Tes notes"))
                Text(notes).font(SteelType.label).lineSpacing(2).fixedSize(horizontal: false, vertical: true)
            }
            .padding(.top, Self.gap)
        }
    }

    /// What it was for.
    @ViewBuilder
    private func goal(_ recording: SteelRecording) -> some View {
        if let goal = recording.detail.goal ?? nil {
            SteelItem(String(localized: "Courue pour"), goal.title).padding(.top, SharpitSpacing.lg)
        } else if let goal = recording.detail.plannedSession?.goal {
            SteelItem(String(localized: "Prépare"), goal.title).padding(.top, SharpitSpacing.lg)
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
        if let planned = detail.plannedSession, planned.id != nil {
            choices.append(choice(String(localized: "La détacher du plan"), planned.title.map { String(localized: "Ce n’était pas « \($0) »") }, symbol: "calendar.badge.minus") { withAnimation(.smooth) { store.detach() } })
        }
        // A session of the plan wears the plan's name: another one would not show.
        if store.mutator != nil, detail.plannedSession?.title == nil {
            choices.append(choice(String(localized: "Modifier le titre"), symbol: "character.cursor.ibeam") { naming = detail.title ?? detail.said.name })
        }
        if store.mutator != nil {
            choices.append(choice(String(localized: "Corriger les chiffres"), symbol: "pencil") { isCorrecting = true })
            choices.append(detail.goal == nil
                ? choice(String(localized: "C’était une course"), String(localized: "La relier à un objectif"), symbol: "flag.checkered") { isPickingGoal = true }
                : choice(String(localized: "Ce n’était pas une course"), detail.goal?.title, symbol: "flag.slash") { store.link(goal: nil) })
            choices.append(SteelChoice(title: String(localized: "Supprimer"), isDestructive: true) { isDeleting = true })
        }
        return choices
    }
}
