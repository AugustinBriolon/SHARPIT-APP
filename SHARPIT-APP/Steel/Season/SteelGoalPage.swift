import SwiftUI

/// One goal. A race says where it would finish, against its aim, leg by leg; a figure says what is left
/// to win.
struct SteelGoalPage: View {
    let store: SteelSeasonStore
    let id: String
    let usualDay: Double?
    /// Where the athlete's days are changed; without it the page only says what they cannot hold.
    var me: SteelMeStore?
    let open: SteelOpener

    @State private var isToday = false
    @State private var isEditing = false
    @State private var isDeleting = false
    @State private var isNoting = false
    @State private var note = ""
    /// How the plan asked for from here is coming.
    @State private var planNote: String?
    @State private var linked: [V1GoalLinkedActivity] = []
    @State private var done: SteelDoneOpening?
    /// The days, pushed over this page.
    @State private var leaf: SteelSeasonLeaf?
    @Environment(\.dismiss) private var dismiss

    private var goal: V1Goal? { store.goals.goal(id: id) }

    var body: some View {
        SteelLeaf(small: "", openCoach: discuss) {
            if let goal {
                Text(small(goal)).font(SteelType.note).foregroundStyle(SharpitColor.slate).steelHead(choices(goal)).padding(.top, -20)
                if let planNote { Text(planNote).font(SteelType.note).foregroundStyle(SharpitColor.slate).padding(.top, SharpitSpacing.xs) }
                if goal.raceStatus == .awaitingResult {
                    result(goal)
                } else if goal.raceStatus == .done {
                    ran(goal)
                } else if goal.kind == .race {
                    race(goal)
                } else {
                    figure(goal)
                }
                raced
                season(goal)
                notes(goal).padding(.top, SharpitSpacing.md)
            }
        }
        .onChange(of: goal == nil) { _, isGone in if isGone { dismiss() } }
        .task {
            linked = await SharpitLastAnswer.recalled { await store.goals.linkedActivities(goalId: id) } ?? []
            linked = await SharpitLastAnswer.keeping { await store.goals.linkedActivities(goalId: id) }
        }
        .steelPush(item: $leaf) { _ in
            // The days changed there are what the gap on this page is read from.
            if let me { SteelFreePage(store: me).onDisappear { Task { await store.load() } } }
        }
        .steelSheet(isPresented: $isEditing) { SteelGoalFormPage(store: store, goal: goal) }
        .steelDone($done, desk: store.desk, usualDay: usualDay, open: open)
        .steelGoalDeletion(isPresented: $isDeleting) {
            dismiss()
            Task { await store.delete(goal: id) }
        }
    }

    /// « Triathlon L, Versailles, 25 avril ».
    private func small(_ goal: V1Goal) -> String {
        let place = goal.location.flatMap { goal.title.localizedCaseInsensitiveContains($0) ? nil : $0 }
        let format = goal.raceFormat.flatMap { goal.title.localizedCaseInsensitiveContains($0) ? nil : $0 }
        return [format, place, goal.targetDate.map { SteelSeasonWords.day($0) }].compactMap(\.self).joined(separator: ", ")
    }

    private func choices(_ goal: V1Goal) -> [SteelChoice] {
        [SteelChoice(title: String(localized: "Modifier"), symbol: "pencil") { isEditing = true }]
            + planning(goal)
            + [store.reaching(goal), SteelChoice(title: String(localized: "Supprimer"), isDestructive: true) { isDeleting = true }]
    }

    /// A plan leads to one dated goal at a time: drawn toward this one, it takes the place of the other.
    private func planning(_ goal: V1Goal) -> [SteelChoice] {
        guard !goal.isReached, let days = goal.daysRemaining, days >= 0, !store.isPlanning else { return [] }
        let isAlreadyIts = store.plan?.goalId == goal.id
        let other = isAlreadyIts ? nil : store.plan.flatMap { store.goals.goal(id: $0.goalId) }
        return [SteelChoice(
            title: isAlreadyIts ? String(localized: "Refaire le plan") : String(localized: "Faire le plan jusqu’à \(goal.title)"),
            effect: other.map { String(localized: "À la place du plan vers \($0.title)") }, symbol: "calendar"
        ) {
            Task {
                planNote = String(localized: "Je dessine tes semaines")
                await store.draw(for: goal.id)
                planNote = store.notice ?? String(localized: "Ton plan est prêt.")
            }
        }]
    }

    private func discuss() {
        open(.discuss(CoachDiscussContext(target: .planning(horizonDays: 14), label: goal?.title ?? String(localized: "Ta saison"), symbol: "flag.checkered")))
    }

    // MARK: - A race ahead

    @ViewBuilder
    private func race(_ goal: V1Goal) -> some View {
        SteelSentence(goal.title + (goal.daysRemaining.map { ", " + SteelSeasonWords.countdown($0) } ?? "") + ".", size: 30).padding(.top, SharpitSpacing.xs)
        if let projection = goal.projection {
            let finish = isToday ? projection.todaySec ?? projection.finishSec : projection.finishSec
            forecast(projection, finish: finish).padding(.top, SharpitSpacing.md)
            aim(goal, finish: finish).padding(.top, SharpitSpacing.lg)
            SteelTimeScale(low: projection.lowSec, high: projection.highSec, finish: finish, aim: projection.targetSec).padding(.top, SharpitSpacing.md)
            days(goal)
            SteelLegsTrack(legs: Self.legs(projection)).padding(.top, SharpitSpacing.xl)
            trajectory(projection)
            missing(projection)
        } else {
            aim(goal, finish: nil).padding(.top, SharpitSpacing.lg)
            Text("Encore quelques séances, et je pourrai te dire ton temps d’arrivée.").font(SteelType.label).foregroundStyle(SharpitColor.slate).padding(.top, SharpitSpacing.md)
            days(goal)
        }
    }

    /// What the athlete's week cannot hold of this race, and the days that would.
    @ViewBuilder
    private func days(_ goal: V1Goal) -> some View {
        if store.plan?.goalId == goal.id, let gap = store.gap {
            SteelWordFlow {
                SteelSentence(gap.lead, size: 20)
                if me != nil { GlassWord(gap.word, size: 20) { leaf = .availability } }
            }
            .padding(.top, SharpitSpacing.xl)
        }
    }

    private func forecast(_ projection: V1RaceProjection, finish: Double) -> some View {
        let day = SteelSeasonWords.time(projection.finishSec)
        var choices = [SteelChoice(title: String(localized: "\(day) le jour de la course"), effect: String(localized: "En suivant ton plan"), isChosen: !isToday) { withAnimation(.smooth) { isToday = false } }]
        if let today = projection.todaySec {
            choices.append(SteelChoice(title: String(localized: "\(SteelSeasonWords.time(today)) aujourd’hui"), effect: String(localized: "Avec ta forme du moment"), isChosen: isToday) { withAnimation(.smooth) { isToday = true } })
        }
        return VStack(alignment: .leading, spacing: 6) {
            SteelAsk(lead: isToday ? String(localized: "Aujourd’hui, tu finirais en") : String(localized: "Tu finirais en"), word: SteelSeasonWords.time(finish) + ".", choices: choices)
            if let trust = RaceProjectionReadout(projection).confidenceLabel { Text(trust.capitalizedFirst).font(SteelType.note).foregroundStyle(SharpitColor.slate) }
        }
    }

    @ViewBuilder
    private func aim(_ goal: V1Goal, finish: Double?) -> some View {
        if let target = goal.projection?.targetSec ?? RaceTime.targetSeconds(from: goal.targetPerformance) {
            HStack(alignment: .top, spacing: 16) {
                SteelFigure(name: String(localized: "Ton objectif"), value: SteelSeasonWords.time(target))
                if let finish {
                    SteelFigure(
                        name: finish > target ? String(localized: "Encore à gagner") : String(localized: "D’avance"), value: SteelSeasonWords.gap(finish - target)
                    )
                }
            }
        } else {
            GlassWord(String(localized: "Vise un temps"), size: 20) { isEditing = true }
        }
    }

    static func legs(_ projection: V1RaceProjection) -> [SteelLegsTrack.Leg] {
        let legs = RaceProjectionReadout(projection).legs.map { leg in
            SteelLegsTrack.Leg(id: leg.id, sport: leg.segment.sport, name: leg.segment.sport?.label ?? String(localized: "Transition"), seconds: leg.segment.durationSec)
        }
        guard let share = aimShare(legs, target: projection.targetSec) else { return legs }
        return legs.map { leg in
            guard leg.sport != nil else { return leg }
            var leg = leg
            leg.note = String(localized: "\(RaceTime.clock((leg.seconds * share).rounded())) pour ton objectif")
            return leg
        }
    }

    /// What each sport must come down to for the race to hold its target, all by the same share; nil when it
    /// is held already, or so far that the split would mean nothing.
    static func aimShare(_ legs: [SteelLegsTrack.Leg], target: Double?) -> Double? {
        let sport = legs.filter { $0.sport != nil }.reduce(0) { $0 + $1.seconds }, rest = legs.filter { $0.sport == nil }.reduce(0) { $0 + $1.seconds }
        guard let target, legs.count > 1, sport > 0 else { return nil }
        let share = (target - rest) / sport
        return (0.85..<0.998).contains(share) ? share : nil
    }

    @ViewBuilder
    private func trajectory(_ projection: V1RaceProjection) -> some View {
        let points = RaceProjectionReadout(projection).trajectory
        if points.count > 1, let first = points.first {
            VStack(alignment: .leading, spacing: 6) {
                SteelHead(title: String(localized: "Ta prévision, semaine après semaine"))
                SteelCurve(values: points.map(\.finishSec), ink: .copper, aim: projection.targetSec).frame(height: 110)
                HStack {
                    Text("\(SteelSeasonWords.day(first.date)), \(SteelSeasonWords.time(first.finishSec))")
                    Spacer()
                    Text(String(localized: "Aujourd’hui").lowercasedFirst)
                }
                .font(SteelType.caption).foregroundStyle(SharpitColor.slate)
            }
            .padding(.top, SharpitSpacing.xl)
        }
    }

    @ViewBuilder
    private func missing(_ projection: V1RaceProjection) -> some View {
        let missing = RaceProjectionReadout(projection).missing
        if !missing.isEmpty {
            SteelFoldedItem(name: String(localized: "Pour une prévision plus sûre")) {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(missing, id: \.self) { Text($0) }
                    SteelSoftButton(String(localized: "Compléter mes seuils")) { open(.settings(.thresholds)) }.foregroundStyle(SharpitColor.foreground).padding(.top, SharpitSpacing.xxs)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.top, SharpitSpacing.lg)
        }
    }

    // MARK: - A race run

    @ViewBuilder
    private func ran(_ goal: V1Goal) -> some View {
        SteelSentence(goal.title + ".", size: 30).padding(.top, SharpitSpacing.xs)
        if let time = goal.result?.durationSec {
            let target = RaceTime.targetSeconds(from: goal.targetPerformance)
            HStack(alignment: .top, spacing: 16) {
                SteelFigure(name: String(localized: "Ton temps"), value: SteelSeasonWords.time(time))
                if let target { SteelFigure(name: String(localized: "Ton objectif"), value: SteelSeasonWords.time(target)) }
            }
            .padding(.top, SharpitSpacing.lg)
            if let target { Text(SteelRace.against(time - target).capitalizedStart).font(SteelType.label).foregroundStyle(SharpitColor.slate).padding(.top, SharpitSpacing.xs) }
        }
        if let id = goal.result?.activityId, !linked.contains(where: { $0.id == id }) {
            SteelSoftButton(String(localized: "Voir la séance")) { done = SteelDoneOpening(id: id) }.padding(.top, SharpitSpacing.lg)
        }
    }

    // MARK: - A race run, its session still to be found

    @ViewBuilder
    private func result(_ goal: V1Goal) -> some View {
        let found = store.goals.raceDayActivities(for: goal)
        SteelWordFlow {
            SteelSentence(String(localized: "\(goal.title) est passée,"), size: 30)
            if found.isEmpty {
                GlassWord(String(localized: "c’est fait."), size: 30) { Task { await store.toggleReached(goal) } }
            } else {
                GlassMenu(String(localized: "quelle séance ?"), size: 30, choices: found.map { activity in
                    let time = activity.duration.map(SteelSeasonWords.time)
                    return SteelChoice(title: activity.title ?? activity.type.label, effect: [activity.type.label, time].compactMap(\.self).joined(separator: ", ")) {
                        Task { await store.goals.linkResult(activity, to: goal) }
                    }
                })
            }
        }
        .padding(.top, SharpitSpacing.xs)
        Text(found.isEmpty ? String(localized: "Aucune séance ce jour-là. Elle arrivera à la prochaine synchronisation.") : String(localized: "Ton temps et tes étapes viendront d’elle."))
            .font(SteelType.label).foregroundStyle(SharpitColor.slate).padding(.top, SharpitSpacing.sm)
    }

    // MARK: - A figure

    @ViewBuilder
    private func figure(_ goal: V1Goal) -> some View {
        SteelSentence(goal.title + ".", size: 30).padding(.top, SharpitSpacing.xs)
        let facts = facts(of: goal)
        if !facts.isEmpty { SteelFacts(facts: facts).padding(.top, SharpitSpacing.lg) }
        if let share = goal.progressFraction, goal.targetValue != nil {
            SteelTrack(parts: [.init(amount: max(0.02, share), color: SteelColor.fill)], total: 1).padding(.top, SharpitSpacing.lg)
                .accessibilityElement().accessibilityLabel("Chemin parcouru").accessibilityValue("\(Int((share * 100).rounded())) %")
        }
    }

    private func facts(of goal: V1Goal) -> [(value: String, name: String)] {
        [
            goal.currentValue.map { (SteelFigureGoal.words($0, unit: goal.unit), String(localized: "Aujourd’hui").lowercasedFirst) },
            goal.currentValue.flatMap { now in goal.targetValue.map { (SteelFigureGoal.words(abs($0 - now), unit: goal.unit), String(localized: "à gagner")) } },
            goal.daysRemaining.flatMap { $0 > 0 ? (String(localized: "\($0) jours"), String(localized: "devant toi")) : nil },
        ].compactMap(\.self)
    }

    // MARK: - Around it

    @ViewBuilder
    private var raced: some View {
        if !linked.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                SteelHead(title: String(localized: "Courues pour lui")).padding(.bottom, 4)
                    .onAppear { store.desk.recordings.prepare(linked.map(\.id)) }
                ForEach(linked) { activity in
                    Button { done = SteelDoneOpening(id: activity.id) } label: {
                        SteelItem(activity.title ?? activity.type.label, activity.duration.map(SteelSeasonWords.time) ?? "", note: SteelSeasonWords.day(activity.date), mark: SteelEngraving(mark: .symbol(activity.type.steelSymbol), ink: activity.type.steelInk, isLit: true))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.top, SharpitSpacing.xl)
        }
    }

    @ViewBuilder
    private func season(_ goal: V1Goal) -> some View {
        let volume = store.goals.volumeStats(for: goal)
        VStack(alignment: .leading, spacing: 4) {
            if let role = goal.role, !goal.isReached, goal.raceStatus != .awaitingResult {
                SteelAsk(lead: String(localized: "C’est"), word: SteelGoalWords.role(role), choices: SteelGoalWords.roles(chosen: role) { picked in
                    withAnimation(.smooth) { store.goals.setPriority(picked.priority, of: goal) }
                })
                if let consequence = goal.roleConsequence { Text(consequence).font(SteelType.label).foregroundStyle(SharpitColor.slate).fixedSize(horizontal: false, vertical: true) }
            }
            if volume.sessionsDone > 0 {
                SteelItem(String(localized: "Déjà fait pour elle"), "\(volume.sessionsDone) séances", note: SteelWords.duration(Int((volume.durationSeconds / 60).rounded()))).padding(.top, SharpitSpacing.xs)
            }
        }
        .padding(.top, SharpitSpacing.xl)
    }

    private func notes(_ goal: V1Goal) -> some View {
        SteelWordFlow {
            if let written = goal.notes, !written.isEmpty { SteelSentence(String(localized: "Note :"), size: 20) }
            GlassWord(goal.notes.flatMap { $0.isEmpty ? nil : $0 } ?? String(localized: "Ajouter une note"), size: 20) {
                note = goal.notes ?? ""
                isNoting = true
            }
            .steelPopover(isPresented: $isNoting) { SteelTextPanel(prompt: String(localized: "Ce que tu veux retenir"), text: $note, isLong: true) }
        }
        .onChange(of: isNoting) { _, isOpen in
            guard !isOpen else { return }
            let original = GoalDraft(goal: goal)
            var draft = original
            draft.notes = note
            store.goals.update(goal, with: draft, from: original)
        }
    }
}

/// One line to write, out of the word that asked for it.
struct SteelTextPanel: View {
    let prompt: String
    @Binding var text: String
    var isLong = false
    var keyboard: UIKeyboardType = .default
    @FocusState private var isWriting: Bool

    var body: some View {
        TextField(prompt, text: $text, axis: isLong ? .vertical : .horizontal)
            .lineLimit(isLong ? 3...8 : 1...1)
            .keyboardType(keyboard)
            .font(SteelType.row)
            .focused($isWriting)
            .padding(18)
            .onAppear { isWriting = true }
    }
}

enum SteelGoalWords {
    /// « 11 octobre, 20 min d’avance ».
    static func after(_ goal: V1Goal) -> String? {
        let gap = goal.result?.durationSec.flatMap { time in RaceTime.targetSeconds(from: goal.targetPerformance).map { time - $0 } }
        return [goal.targetDate.map { SteelSeasonWords.day($0) }, gap.map(SteelRace.against)].compactMap(\.self).joined(separator: ", ")
    }

    /// « 25 avril, dans 116 jours »; nil without a day.
    static func ahead(_ goal: V1Goal) -> String? {
        goal.targetDate.map { day in [SteelSeasonWords.day(day), goal.daysRemaining.map(SteelSeasonWords.countdown)].compactMap(\.self).joined(separator: ", ") }
    }

    static func role(_ role: GoalRole) -> String {
        switch role {
        case .primary: String(localized: "ton grand objectif.")
        case .step: String(localized: "une course étape.")
        case .training: String(localized: "un entraînement.")
        }
    }

    static func roles(chosen: GoalRole, pick: @escaping (GoalRole) -> Void) -> [SteelChoice] {
        GoalRole.allCases.map { option in
            SteelChoice(title: role(option).trimmingCharacters(in: ["."]).capitalizedStart, effect: option.consequence, isChosen: option == chosen) { pick(option) }
        }
    }
}

/// A figure goal's value as the athlete says it: minutes read as a time.
nonisolated enum SteelFigureGoal {
    static func words(_ value: Double, unit: String?) -> String {
        guard unit != "min" else { return RaceTime.clock(value * 60) }
        let figure = value.formatted(.number.precision(.fractionLength(0...1)).locale(AppLanguage.locale))
        return [figure, unit].compactMap(\.self).joined(separator: " ")
    }
}
