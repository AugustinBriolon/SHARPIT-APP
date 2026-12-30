import SwiftUI

/// A session done, in cards under four names (`docs/adr/0109`): how it felt, what it was, the heart, the muscles.
struct SteelDonePage: View {
    let store: SteelDoneStore
    let usualDay: Double?
    let close: () -> Void
    let open: SteelOpener

    @State private var from: SteelMeasure.Kind?
    @State private var shown: SteelMeasure.Kind?
    @State private var blend = 1.0
    @State private var held = SteelHeld<Double>()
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
                    SteelSides {
                        if let race = store.recording, SteelRace.legs(of: race.detail).count > 1 {
                            SteelDoneCard(title: String(localized: "Tes étapes"), symbol: "flag.checkered") {
                                SteelRacedLegs(recording: race, picked: $leg) { open(.activity($0)) }
                            }
                            .padding(.top, SharpitSpacing.lg)
                        }
                        // A panel opens over what stands below its word.
                        group(.felt, of: recording).zIndex(1)
                        group(.session, of: recording)
                    } trailing: {
                        ForEach([SteelDoneGroup.heart, .muscles, .around], id: \.self) { group($0, of: recording) }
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
        .steelPage(isOfCards: true)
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
        .onChange(of: leg) { (from, shown, held.value, run) = (nil, read?.opening, nil, 0) }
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

    /// How far down the name stands.
    private var headDepth: CGFloat {
        read?.hasRoute == true ? SteelDoneHero.height(isWide: sizeClass == .regular) - barHeight + 100 : 100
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

    /// Its sign, its sport in its hue, its name, then when it was.
    private func head(_ recording: SteelRecording) -> some View {
        let detail = recording.detail, name = detail.said.name
        return VStack(alignment: .leading, spacing: SharpitSpacing.sm) {
            SteelSportTile(sport: detail.face, type: detail.type, size: 56, isGlass: true)
            VStack(alignment: .leading, spacing: 2) {
                // With a third of ink, a hue is read as text on both grounds.
                if name != detail.face.label { Text(detail.face.label).font(SteelType.row).foregroundStyle(hue(of: detail).mix(with: SharpitColor.foreground, by: 0.35)) }
                if let naming {
                    TextField("Titre", text: Binding(get: { naming }, set: { self.naming = $0 }))
                        .font(SteelType.font(26, weight: .semibold, relativeTo: .title2)).tracking(-0.4)
                        .submitLabel(.done).focused($isNaming)
                        .onAppear { isNaming = true }
                        .onSubmit(rename)
                        .onChange(of: isNaming) { _, isWriting in if !isWriting { rename() } }
                } else {
                    SteelSentence(name).accessibilityAddTraits(.isHeader)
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

    private func hue(of detail: V1ActivityDetail) -> Color { detail.face.ink.color }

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

    // MARK: - The lines

    private func measure(_ kind: SteelMeasure.Kind?) -> SteelMeasure? {
        kind.flatMap { kind in read?.measures.first { $0.kind == kind } }
    }

    private func isKnown(_ kind: SteelMeasure.Kind?) -> Bool { measure(kind)?.isDrawn == true }

    /// The course takes the colours of the line last chosen, the effort's until then.
    private var morph: SteelMorph { SteelMorph(from: measure(from), to: measure(shown)) }

    /// The heart has a card of its own.
    private func lines(of recording: SteelRecording) -> [SteelMeasure] { recording.detail.isLift ? [] : recording.lines.filter { $0.kind != .heart } }

    /// One line at a time, and the way to all of them.
    @ViewBuilder
    private func graph(_ recording: SteelRecording) -> some View {
        let lines = lines(of: recording), ink = hue(of: recording.detail)
        if let line = lines.first(where: { $0.kind == shown }) ?? lines.first {
            SteelDoneCard(title: lines.count > 1 ? String(localized: "Tes graphiques") : line.kind.name, symbol: lines.count > 1 ? "chart.xyaxis.line" : line.kind.symbol) {
                if lines.count > 1 { SteelLinePicker(lines: lines, shown: line.kind, pick: show) }
                SteelReadLine(recording: recording, measure: line, held: held)
                SteelDeferred {
                    SteelDoneLine(
                        recording: recording, measure: line, morph: SteelMorph(from: lines.first { $0.kind == from }?.inked(ink), to: line.inked(ink)), blend: line.kind == shown ? blend : 1,
                        ghost: ghost(of: line, in: recording), held: held
                    )
                }
            } accessory: {
                if recording.lines.count > 1 { SteelExpandButton(name: String(localized: "Toutes les courbes")) { leaf = .lines }.padding(.vertical, -SharpitSpacing.xs) }
            }
        }
    }

    private func show(_ measure: SteelMeasure) {
        guard measure.kind != shown, measure.isDrawn else { return }
        from = shown == .heart ? nil : shown
        shown = measure.kind
        blend = 0
        withAnimation(.smooth(duration: 0.55)) { blend = 1 }
    }

    /// What was asked, else the last session alike, behind a line.
    private func ghost(of measure: SteelMeasure, in recording: SteelRecording) -> SteelDoneGhost? {
        // A plan, or the time before, speaks of the whole race.
        guard leg == nil, let done = recording.detail.duration, done > 0 else { return nil }
        if hasPlan {
            // Only an effort is asked: a height or a kilometre is not.
            guard measure.kind == .heart || measure.kind == .power, let asked = store.asked,
                  let shape = SteelLegReading.shape(of: SteelLegReading.legs(of: asked)) else { return nil }
            let length = shape.reduce(0) { $0 + $1.seconds }
            let profile = SteelProfile(shape)
            let axis = max(done, length)
            return .init(drawn: .init(rise: profile.rise.map { pow($0, 1.4) }, heat: profile.heat, share: length / axis), axis: axis / done, name: String(localized: "En fond, ce qui était prévu"))
        }
        guard let last = store.lastRecording, let length = last.detail.duration,
              let other = last.measures.first(where: { $0.kind == measure.kind }), other.isDrawn else { return nil }
        let axis = max(done, length)
        return .init(drawn: .init(rise: measure.rise(of: other), share: length / axis), axis: axis / done, name: String(localized: "En fond, la fois d’avant"))
    }

    // MARK: - Further down

    private var hasPlan: Bool { store.asked != nil || store.recording?.detail.plannedSession?.analysis != nil }

    /// The cards of one group under its name; nothing at all where the session has none of them.
    @ViewBuilder
    private func group(_ group: SteelDoneGroup, of recording: SteelRecording) -> some View {
        let parts = group.parts(of: recording.detail.type, isLift: recording.detail.isLift).filter { (leg == nil || !$0.isOfTheWhole) && has($0, recording) }
        if !parts.isEmpty {
            SteelCardGroup(title: group.title) {
                ForEach(Array(parts.enumerated()), id: \.element) { index, part in card(part, of: recording).zIndex(Double(parts.count - index)) }
            }
        }
    }

    private func has(_ part: SteelDonePart, _ recording: SteelRecording) -> Bool {
        let detail = recording.detail
        return switch part {
        case .felt, .figures, .coach: true
        case .pains: !store.pains.isEmpty || store.adaptFocus != nil || store.health != nil
        case .plan: detail.plannedSession?.analysis?.complianceScore != nil
        case .effort: effort(of: recording) != nil || (detail.load ?? 0) > 0
        case .lanes: !recording.swim.isEmpty
        case .regularity: SteelDoneRule.regularity(of: recording) != nil
        case .exercises: !detail.strengthSets.isEmpty || store.asked != nil
        case .lines: !lines(of: recording).isEmpty
        case .powerZones: !recording.powerZones.isEmpty
        case .descent: SteelDoneRule.descent(of: recording) != nil
        case .kilometres: !recording.splits.isEmpty
        case .heart: recording.measure(.heart)?.isDrawn == true
        case .zones: !recording.heartZones.isEmpty
        case .recovery: recording.recovery != nil
        case .drift: SteelDoneRule.drift(of: recording) != nil
        case .muscles: !muscles(of: detail).isEmpty
        case .routines: store.routines.map(SessionRoutinesReadout.hasMoves) == true
        case .notes: detail.notes?.isEmpty == false
        case .goal: detail.goal != nil || detail.plannedSession?.goal != nil
        }
    }

    /// The heart is read the same in every sport; a ride without it is read on its power.
    private func effort(of recording: SteelRecording) -> SteelEffortReading? { SteelEffortReading(recording.heartZones) ?? SteelEffortReading(recording.powerZones) }

    private func muscles(of detail: V1ActivityDetail) -> [SteelMuscleLoad.Portion] {
        SteelMuscleLoad.portions(of: detail.isLift ? SteelMuscleLoad.of(detail.strengthSets) : SteelMuscleLoad.of(detail.type))
    }

    @ViewBuilder
    private func card(_ part: SteelDonePart, of recording: SteelRecording) -> some View {
        let detail = recording.detail
        switch part {
        case .felt: SteelDoneCard { felt(recording) }
        case .pains: SteelDoneCard { pains }
        case .plan:
            if let score = detail.plannedSession?.analysis?.complianceScore {
                SteelDoneCard { SteelScore(score: Int(score.rounded()), why: store.asked.flatMap { SteelComparison.why(recording, asked: $0) }) }
            }
        case .effort: SteelEffortCard(effort: effort(of: recording), load: SteelDoneRule.load(of: recording, usualDay: usualDay), bareLoad: detail.load.flatMap { $0 > 0 ? $0 : nil })
        case .figures: SteelFiguresCard(figures: SteelDoneFigure.all(of: recording))
        case .coach: SteelDoneCard(title: String(localized: "L’avis du coach"), symbol: "text.bubble") { reading(recording) }
        case .lanes:
            SteelDoneCard(title: String(localized: "Tes blocs"), symbol: "list.bullet") { SteelSwimLanes(recording: recording) } accessory: { Text("aux 100 m").font(SteelType.note) }
        case .regularity: ruled(SteelDoneRule.regularity(of: recording), symbol: "metronome")
        case .exercises:
            SteelDoneCard(title: String(localized: "Tes exercices"), symbol: "dumbbell") {
                SteelLiftLines(
                    report: SteelLiftReport(
                        detail.strengthSets, asked: StrengthExerciseDraft.exercises(in: store.asked?.strengthPrescription), last: store.lastRecording?.detail.strengthSets ?? []
                    ),
                    sets: detail.strengthSets, tokenProvider: store.desk.tokenProvider
                )
            }
        case .lines: graph(recording)
        case .powerZones: SteelZonesCard(title: String(localized: "Puissance par zone"), symbol: "bolt", zones: recording.powerZones, unit: "W")
        case .descent: ruled(SteelDoneRule.descent(of: recording), symbol: "arrow.down.right")
        case .kilometres: SteelKilometres(recording: recording, color: hue(of: detail))
        case .heart: if let heart = recording.measure(.heart) { SteelHeartCard(recording: recording, heart: heart, ghost: ghost(of: heart, in: recording), held: held) }
        case .zones: SteelZonesCard(title: String(localized: "Temps dans chaque zone"), symbol: "chart.bar", zones: recording.heartZones, unit: "bpm")
        case .recovery: if let recovery = recording.recovery { SteelRecoveryCard(recovery: recovery, date: detail.date) }
        case .drift: ruled(SteelDoneRule.drift(of: recording), symbol: "waveform.path.ecg")
        case .muscles: SteelMusclesCard(shares: muscles(of: detail), color: hue(of: detail))
        case .routines: SteelDoneDoors(store: store, recording: recording, small: moment(recording))
        case .notes: SteelDoneCard(title: String(localized: "Tes notes"), symbol: "note.text") { Text(detail.notes ?? "").font(SteelType.label).lineSpacing(2).fixedSize(horizontal: false, vertical: true) }
        case .goal: goal(detail)
        }
    }

    @ViewBuilder
    private func ruled(_ rule: SteelWideRule?, symbol: String) -> some View {
        if let rule { SteelDoneCard(title: rule.name, symbol: symbol) { rule } }
    }

    /// What the coach made of it, or the way to ask.
    @ViewBuilder
    private func reading(_ recording: SteelRecording) -> some View {
        let detail = recording.detail
        if let analysis = detail.plannedSession?.analysis {
            let verdict = SteelComparison.verdict(analysis)
            VStack(alignment: .leading, spacing: 8) {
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

    private var pains: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let health = store.health { SteelHealthAsked(asked: health) { answer in withAnimation(.snappy) { store.answerHealth(answer) } }.environment(\.steelIsLastRow, store.pains.isEmpty) }
            ForEach(store.pains) { pain in
                SteelItem(name: pain.zone.title, note: pain.standing, mark: SteelEngraving(mark: .symbol("bandage.fill"), ink: .rose, isLit: true)) {
                    GlassWord(String(localized: "comment ?"), size: 17) { checking = pain }
                }
                .environment(\.steelIsLastRow, pain.id == store.pains.last?.id)
            }
            if let focus = store.adaptFocus {
                SteelSoftButton(String(localized: "Alléger la suite")) { open(.adapter(focus)) }.padding(.top, SharpitSpacing.md)
            }
        }
    }

    /// What it was for.
    @ViewBuilder
    private func goal(_ detail: V1ActivityDetail) -> some View {
        if let title = detail.goal?.title ?? detail.plannedSession?.goal?.title {
            SteelDoneCard(title: detail.goal == nil ? String(localized: "Prépare") : String(localized: "Courue pour"), symbol: "target") { Text(title).font(SteelType.row).fixedSize(horizontal: false, vertical: true) }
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
