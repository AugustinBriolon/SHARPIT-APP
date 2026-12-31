import SwiftUI

/// A session to come, read in cards as a done one is (`docs/adr/0112`): what it is, how to get ready, what it
/// asks of the muscles, what it is for. Its length, its steps, its day are changed where they are read;
/// nothing leaves before « Garder ».
struct SteelPlannedPage: View {
    let desk: SteelSessionDesk
    let item: V1PlannedSessionItem
    /// Days ahead that already hold a session.
    let taken: Set<Date>
    /// What a usual day costs the athlete; nil before it is known.
    let usualDay: Double?
    let close: () -> Void
    /// How a session followed here is written; nil when nothing can be.
    let finish: () -> GuidedStrengthFinishContext?
    let open: SteelOpener
    /// The session as a change just left it, nil once deleted: for a page that shows it too.
    let onChanged: (V1PlannedSessionItem?) -> Void

    @State private var edit: SteelSessionEdit
    @State private var picked: Int?
    @State private var looked: StrengthExerciseDraft?
    @State private var asking: Question?
    @State private var inner: Inner?
    @State private var isDeleting = false
    @State private var isShowingPro = false
    @Namespace private var glass
    @State private var watchNotice: String?
    @State private var last: V1ActivityListItem?
    @State private var goal: V1Goal?
    /// The head has gone under the bar, which then says the session's name.
    @State private var isUnder = false
    @State private var lineWidth: CGFloat = 0
    @Environment(ProStore.self) private var pro: ProStore?
    @Environment(GuidedWorkoutDock.self) private var workout: GuidedWorkoutDock?

    /// The day, asked from the head or from the bar's menu, which may be read far down the page.
    private enum Question { case day, dayFromBar }

    enum Inner: String, Identifiable {
        case whole, steps, exercises, link, routines
        var id: String { rawValue }
    }

    init(
        desk: SteelSessionDesk, item: V1PlannedSessionItem, taken: Set<Date>, usualDay: Double?,
        close: @escaping () -> Void, finish: @escaping () -> GuidedStrengthFinishContext?, open: @escaping SteelOpener,
        onChanged: @escaping (V1PlannedSessionItem?) -> Void = { _ in }
    ) {
        self.desk = desk
        self.item = item
        self.taken = taken
        self.usualDay = usualDay
        self.close = close
        self.finish = finish
        self.open = open
        self.onChanged = onChanged
        let edit = SteelSessionEdit(item: item)
        _edit = State(initialValue: edit)
        _picked = State(initialValue: edit.mainLeg?.id)
    }

    /// Exercises to do, whatever the session is filed under: a mobility session has some too.
    private var isLift: Bool { edit.draft.exercises.contains(where: \.isNamed) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                head.padding(.top, SharpitSpacing.sm)
                SteelSides {
                    SteelCardGroup(title: String(localized: "La séance")) {
                        SteelPlannedFigures(edit: edit, usualDay: usualDay, lengths: lengths)
                        if isLift { exercises } else { steps }
                        reason
                    }
                } trailing: {
                    ready
                    muscles
                    if let last {
                        SteelCardGroup(title: String(localized: "Pour te situer")) {
                            Button { open(.activity(last.id)) } label: { SteelLastTime(item: last, recordings: desk.recordings) }
                                .buttonStyle(.sharpitPressable)
                                .accessibilityHint("Ouvre cette séance")
                        }
                    }
                    if let goal {
                        SteelCardGroup(title: SteelDoneGroup.goal.title(of: edit.sport)) {
                            Button { open(.goal(goal.id)) } label: { SteelGoalCard(title: goal.title, goal: goal) }.buttonStyle(.sharpitPressable)
                        }
                    }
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
        .steelBar(isUnder ? edit.name : "", choices: menu, openCoach: discuss)
        .steelBarPopover(isPresented: asks(.dayFromBar), width: 340) { SteelDayPicker(edit: edit, taken: taken) }
        .safeAreaBar(edge: .bottom, spacing: 0) { bar }
        .steelPage(isOfCards: true)
        .sharpitOnscreenEntity(WidgetSnapshot.link("/plan/session/\(item.id)"))
        .onChange(of: item) { _, fresh in edit.take(fresh) }
        .task(id: item.id) { last = await desk.last(like: edit.name, sport: edit.sport, before: item.date) }
        .task(id: item.goalId) { await desk.readGoal(item.goalId) { goal = $0 } }
        .steelSheet(item: $inner) { inner in page(inner) }
        .steelPush(item: $looked) { exercise in
            SteelExercisePage(name: exercise.name, catalogId: exercise.exerciseCatalogId, next: exercise, tokenProvider: desk.tokenProvider)
        }
        .sheet(isPresented: $isShowingPro) { if let pro { SteelProPage(store: pro) } }
        .alert("Supprimer cette séance ?", isPresented: $isDeleting) {
            Button("Supprimer la séance", role: .destructive) {
                desk.editor.delete(edit.item)
                onChanged(nil)
                close()
            }
            Button("Annuler", role: .cancel) {}
        } message: {
            Text("Elle disparaît de ton plan.")
        }
    }

    // MARK: - Head

    /// Its sign, its sport in its hue, its name, then when it is, which answers to a touch.
    private var head: some View {
        VStack(alignment: .leading, spacing: SharpitSpacing.sm) {
            SteelSportDisc(symbol: edit.sport.symbolName, ink: edit.sport.steelInk)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: SharpitSpacing.xs) {
                    if edit.name != edit.sport.label { SteelSportName(name: edit.sport.label, ink: edit.sport.steelInk) }
                    if edit.item.isKey { CliniqueStatusPill(String(localized: "Séance clé"), status: .good) }
                }
                SteelSentence(edit.name).accessibilityAddTraits(.isHeader)
            }
            Button { asking = .day } label: { GlassLabel(text: when, size: 16, opensMenu: true) }.buttonStyle(.plain)
                .steelPopover(isPresented: asks(.day), width: 340) { SteelDayPicker(edit: edit, taken: taken) }
                .accessibilityHint("Changer de jour ou d’heure")
        }
    }

    private func asks(_ question: Question) -> Binding<Bool> { Binding(get: { asking == question }, set: { asking = $0 ? question : nil }) }

    @ViewBuilder
    private var line: some View {
        if edit.shape != nil {
            let span = max(edit.legs.reduce(0) { $0 + $1.width }, SteelLegReading.legs(of: edit.item).reduce(0) { $0 + $1.width })
            GeometryReader { proxy in
                SteelEffortLine(legs: edit.legs, picked: picked, span: span, height: nil, isolation: 1)
                    .contentShape(.rect)
                    .simultaneousGesture(DragGesture(minimumDistance: 0).onChanged { touch in
                        guard let leg = SteelEffortLine.leg(at: touch.location.x / proxy.size.width, in: edit.legs, span: span), leg.id != picked else { return }
                        SharpitHaptics.play(.notch(major: false))
                        withAnimation(.snappy(duration: 0.28)) { picked = leg.id }
                    })
            }
            .frame(height: 96)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { lineWidth = $0 }
            .accessibilityElement()
            .accessibilityLabel("La séance en une ligne")
            .accessibilityValue(edit.legs.first { $0.id == picked }.map { [$0.name, $0.dose, $0.aim].compactMap(\.self).joined(separator: ", ") } ?? "")
            .accessibilityAdjustableAction { direction in
                let at = edit.legs.firstIndex { $0.id == picked } ?? 0
                picked = edit.legs[min(edit.legs.count - 1, max(0, at + (direction == .increment ? 1 : -1)))].id
            }
            if let hour = edit.hour, let minutes = edit.minutes {
                // The end stands where the line ends.
                HStack {
                    Text(SteelWords.clock(hour))
                    Spacer()
                    Text(SteelWords.clock(hour + Double(minutes) / 60))
                }
                .font(SteelType.caption)
                .contentTransition(.numericText())
                .foregroundStyle(SharpitColor.slate)
                .frame(width: max(140, lineWidth * min(1, edit.legs.reduce(0) { $0 + $1.width } / max(1, span))))
                .padding(.top, SharpitSpacing.xs)
            }
        }
    }

    // MARK: - Steps

    @ViewBuilder
    private var steps: some View {
        if !edit.legs.isEmpty {
            SteelDoneCard(title: String(localized: "Le déroulé")) {
                VStack(alignment: .leading, spacing: 0) { line }
                VStack(alignment: .leading, spacing: 0) { ForEach(edit.legs) { leg in row(leg) } }
            }
        } else if let words = edit.item.description ?? edit.item.notes, !words.isEmpty {
            SteelDoneCard(title: String(localized: "Le déroulé")) { Text(words).font(SteelType.label).lineSpacing(2).fixedSize(horizontal: false, vertical: true) }
        }
    }

    private var exercises: some View {
        SteelDoneCard(title: String(localized: "Exercices")) { SteelLiftPlan(exercises: edit.draft.exercises.filter(\.isNamed)) { looked = $0 } }
    }

    private func row(_ leg: SteelLeg) -> some View {
        let isPicked = picked == leg.id
        return VStack(alignment: .leading, spacing: 0) {
            Button { withAnimation(.snappy(duration: 0.32)) { picked = isPicked ? nil : leg.id } } label: { SteelStepRow(leg: leg) }
            .buttonStyle(.plain)
            .accessibilityValue([leg.dose, leg.aim].compactMap(\.self).joined(separator: ", "))
            if isPicked, leg.tip != nil || leg.block != nil {
                HStack(spacing: 14) {
                    Text(leg.tip ?? "").font(SteelType.note).foregroundStyle(SharpitColor.slate).lineSpacing(1.5).fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    if leg.block != nil {
                        SteelStepper(name: leg.name, value: leg.count.map { String(localized: "\($0) fois") } ?? leg.dose) { direction in
                            withAnimation(.smooth(duration: 0.35)) { edit.nudge(leg, by: direction) }
                        }
                    }
                }
                .padding(.leading, 28)
                .padding(.bottom, 14)
                .transition(.opacity.combined(with: .scale(scale: 0.96, anchor: .top)))
            }
        }
        .overlay(alignment: .top) { CliniqueDivider() }
    }

    /// Why the coach wrote it, and what the morning changed in it.
    @ViewBuilder
    private var reason: some View {
        let change = edit.isChanged ? nil : item.change.map { String(localized: "Changée par ton coach le \($0.at.formatted(.dateTime.day().month(.wide).locale(AppLanguage.locale))).") }
        let why = edit.told.rationale.flatMap { $0.isEmpty ? nil : $0 }
        if why != nil || change != nil { SteelWhyCard(why: why, change: change, discuss: discuss) }
    }

    // MARK: - Getting ready

    /// Where and under what sky, what goes around the session, and the watch.
    @ViewBuilder
    private var ready: some View {
        let conditions = PlannedSessionPreview.isAhead(edit.item) ? edit.item.conditions.flatMap { SteelGroundCard(sport: edit.sport, conditions: $0, hour: edit.hour) } : nil
        let routines = edit.told.breakdown?.routines.flatMap { SessionRoutinesReadout.hasMoves($0) ? $0 : nil }
        let state = edit.isChanged ? nil : desk.watchState(of: edit.item)
        if conditions != nil || routines != nil || state != nil {
            SteelCardGroup(title: String(localized: "Te préparer")) {
                conditions
                if routines != nil || state != nil {
                    SteelDoneCard {
                        VStack(alignment: .leading, spacing: 0) {
                            if let routines {
                                Button { inner = .routines } label: {
                                    SteelItem(name: String(localized: "Avant et après"), note: Self.spoken(routines), mark: SteelEngraving(mark: .symbol("figure.cooldown"))) { SteelPoint() }
                                }
                                .buttonStyle(.plain)
                                .environment(\.steelIsLastRow, state == nil)
                            }
                            if let state { watch(state).environment(\.steelIsLastRow, true) }
                        }
                        .padding(.vertical, -SharpitSpacing.xs)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func watch(_ state: WatchPushState) -> some View {
        let mark = SteelEngraving(mark: .symbol("applewatch")), name = String(localized: "Sur ta montre")
        Group {
            if state == .sent {
                SteelMenu(choices: [
                    SteelChoice(title: String(localized: "Renvoyer sur ma montre"), effect: String(localized: "La version déjà sur ta montre est remplacée."), symbol: "arrow.clockwise", action: sendToWatch),
                ]) {
                    SteelItem(name: name, note: watchNotice ?? String(localized: "Envoyée, à jour"), mark: mark) {
                        Image(systemName: "checkmark").font(.system(size: 14, weight: .semibold)).accessibilityHidden(true)
                    }
                }
            } else {
                SteelItem(name: name, note: watchNotice ?? (state == .moved ? String(localized: "Séance changée depuis l’envoi") : String(localized: "Pas encore envoyée")), mark: mark) {
                    GlassWord(state == .moved ? String(localized: "Mettre à jour") : String(localized: "Envoyer"), size: 16, action: sendToWatch)
                }
            }
        }
        .disabled(desk.sending != nil)
        .opacity(desk.sending == nil ? 1 : 0.5)
    }

    @ViewBuilder
    private var muscles: some View {
        let shares = SteelMuscleLoad.portions(of: isLift ? SteelMuscleLoad.of(edit.draft.exercises.filter(\.isNamed)) : SteelMuscleLoad.of(edit.sport))
        if !shares.isEmpty {
            SteelCardGroup(title: SteelDoneGroup.muscles.title(of: edit.sport)) { SteelMusclesCard(title: String(localized: "Ce qu’elle va demander"), shares: shares) }
        }
    }

    private static func spoken(_ routines: V1SessionRoutines) -> String {
        [
            routines.warmup.moves.isEmpty ? nil : String(localized: "\(routines.warmup.minutes) min pour t’échauffer"),
            routines.cooldown.moves.isEmpty ? nil : String(localized: "\(routines.cooldown.minutes) min pour t’étirer"),
        ].compactMap(\.self).joined(separator: ", ")
    }

    // MARK: - Bar

    /// What would commit the plan, once something changed; else what starts the session on the iPhone.
    @ViewBuilder
    private var bar: some View {
        // One piece of glass: what starts the session parts in two once something has changed.
        GlassEffectContainer(spacing: 14) {
            if edit.isChanged {
                SteelKeepBar(cancel: { withAnimation(.smooth(duration: 0.45)) { edit.undo() } }, keep: keep, glass: glass)
            } else if let start {
                Button("Commencer", action: start).buttonStyle(.steelTempered).glassEffectID("main", in: glass).steelColumn()
            }
        }
        .padding(.vertical, 8)
        .animation(SharpitMotion.gated(.spring(duration: 0.42, bounce: 0.2)), value: edit.isChanged)
    }

    private func discuss() {
        var context = CoachDiscuss.describe(.plannedSession(sessionId: item.id), name: edit.name)
        context.symbol = edit.sport.steelSymbol
        open(.discuss(context))
    }

    /// Follows the session on the iPhone; nil when it has nothing to follow, is already done, or while one runs in the tabs' bar.
    private var start: (() -> Void)? {
        guard isLift, item.completed != true, let workout, workout.active == nil, let finish = finish() else { return nil }
        return {
            guard let session = GuidedStrengthSession.make(
                title: edit.name, plannedSessionId: item.id, prescription: StrengthExerciseDraft.prescription(edit.draft.exercises)
            ) else { return }
            workout.start(session, finish: finish)
        }
    }

    // MARK: - Asking

    private func answered(_ change: () -> Void) { withAnimation(.smooth(duration: 0.4), change) }

    private var lengths: [SteelChoice] {
        var choices: [SteelChoice] = []
        if let was = edit.original.durationMin {
            choices.append(SteelChoice(title: SteelWords.longDuration(was), effect: String(localized: "Comme prévu"), isChosen: edit.draft.durationMin == was) {
                answered { edit.draft = edit.original }
            })
        }
        if isLift {
            // Only a strength session's exercises can be written back.
            for version in edit.sport == .strength ? SteelLiftReading.shorter(edit.original) : [] {
                choices.append(SteelChoice(title: SteelWords.longDuration(version.minutes), effect: version.effect, isChosen: edit.draft.durationMin == version.minutes) {
                    answered { edit.draft = version.draft }
                })
            }
        } else if let short = edit.shorter() {
            choices.append(SteelChoice(title: SteelWords.longDuration(short.minutes), effect: short.effect, isChosen: edit.draft.durationMin == short.minutes) {
                answered { edit.draft = short.draft }
            })
        }
        if !isLift {
            choices.append(SteelChoice(title: String(localized: "Renfo à la place"), effect: String(localized: "Le coach te propose la suite"), symbol: "dumbbell") {
                let day = edit.item.date.formatted(.dateTime.weekday(.wide).day().month(.wide).locale(AppLanguage.locale))
                open(.adapter(String(localized: "Je préfère faire du renfo à la place de « \(edit.name) », \(day).")))
            })
        }
        return choices
    }

    private var menu: [SteelChoice] {
        var choices = [SteelChoice(title: String(localized: "Changer de jour ou d’heure"), symbol: "calendar") { asking = .dayFromBar }]
        if edit.sport == .strength {
            choices.append(SteelChoice(title: String(localized: "Changer les exercices"), symbol: "dumbbell") { inner = .exercises })
        } else if edit.draft.steps != nil {
            choices.append(SteelChoice(title: String(localized: "Changer les étapes"), symbol: "list.bullet") { inner = .steps })
        }
        choices.append(SteelChoice(title: String(localized: "Tout modifier"), symbol: "pencil") { inner = .whole })
        choices.append(SteelChoice(title: String(localized: "Déjà faite"), symbol: "checkmark.circle") { inner = .link })
        choices.append(SteelChoice(title: String(localized: "Supprimer"), isDestructive: true) { isDeleting = true })
        return choices
    }

    @ViewBuilder
    private func page(_ inner: Inner) -> some View {
        switch inner {
        case .whole:
            SteelWholeSessionPage(item: edit.item, original: edit.original, shown: edit.draft, tokenProvider: desk.tokenProvider) { draft in
                edit.draft = draft
                keep()
            }
        case .steps: SteelStepsPage(edit: edit, small: [edit.name, SteelWords.inline(when)].joined(separator: ", ")) { steps in
            edit.change(steps)
            keep()
        }
        case .exercises:
            SteelLiftEditPage(
                exercises: edit.draft.exercises, small: [edit.name, SteelWords.inline(when)].joined(separator: ", "), tokenProvider: desk.tokenProvider
            ) { exercises in
                edit.draft.exercises = exercises
                keep()
            }
        case .link:
            SteelLinkPage(item: edit.item, desk: desk) {
                self.inner = nil
                open(.sessionDone)
                close()
            }
        case .routines:
            if let routines = edit.told.breakdown?.routines {
                SteelRoutinePage(routines: routines, small: [edit.name, SteelWords.inline(when)].joined(separator: ", "), sport: edit.sport, record: recordRoutine)
            }
        }
    }

    /// Said from the session's day on: a warm-up is not done the day before.
    private var recordRoutine: ((V1RoutinePart, V1RoutineStatus?) -> Void)? {
        guard Calendar.current.startOfDay(for: edit.item.date) <= Calendar.current.startOfDay(for: .now) else { return nil }
        return { part, status in desk.editor.markRoutine(part, of: item, as: status) }
    }

    private func keep() {
        let edited = desk.editor.save(edit.draft, from: edit.original, of: edit.item)
        withAnimation(.smooth(duration: 0.4)) {
            edit.keep(edited)
        }
        onChanged(edited)
    }

    private func sendToWatch() {
        if let pro, !pro.isPro { return isShowingPro = true }
        let isAgain = desk.watchState(of: edit.item) == .sent
        Task {
            let (message, needsPro) = await desk.send(edit.item)
            // Sent again, the page would otherwise not change at all.
            withAnimation(.smooth) { watchNotice = message ?? (isAgain && !needsPro ? String(localized: "Séance envoyée sur ta montre") : nil) }
            isShowingPro = needsPro
        }
    }

    private var when: String { SteelWords.moment(edit.draft.day, hour: edit.hour) }
}

/// A step of the session: how hard by its colour, as on the blocks above, what to hold, how long.
struct SteelStepRow: View {
    let leg: SteelLeg
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2)) : AnyLayout(HStackLayout(spacing: 10))
        HStack(spacing: 14) {
            Circle().fill(SteelColor.line(leg.stretches.map(\.effort).max() ?? 0.34, isDark: colorScheme == .dark)).frame(width: 14, height: 14)
            layout {
                VStack(alignment: .leading, spacing: 2) {
                    Text(leg.name).font(SteelType.font(16, weight: .semibold))
                    if let aim = leg.target ?? leg.aim { Text(aim).font(SteelType.font(16, relativeTo: .subheadline)).foregroundStyle(SharpitColor.slate).monospacedDigit() }
                }
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                Text(leg.dose).font(SteelType.font(16, weight: .semibold)).monospacedDigit().contentTransition(.numericText()).layoutPriority(1)
            }
        }
        .padding(.vertical, 12)
        .frame(minHeight: 60)
        .contentShape(.rect)
    }
}

/// « Annuler » and the one tempered button of the page.
struct SteelKeepBar: View {
    var name = String(localized: "Garder")
    let cancel: () -> Void
    let keep: () -> Void
    let glass: Namespace.ID

    var body: some View {
        HStack(spacing: 10) {
            Button("Annuler", action: cancel).buttonStyle(.steelCold).glassEffectID("cancel", in: glass).frame(width: 128)
            Button(name, action: keep).buttonStyle(.steelTempered).glassEffectID("main", in: glass)
        }
        .steelColumn()
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
    }
}

/// Seven days ahead, those already taken carrying a dot, or the whole month; under them, the hour.
private struct SteelDayPicker: View {
    let edit: SteelSessionEdit
    let taken: Set<Date>
    @State private var showsMonth: Bool

    init(edit: SteelSessionEdit, taken: Set<Date>) {
        self.edit = edit
        self.taken = taken
        let week = Calendar.current.date(byAdding: .day, value: 7, to: Calendar.current.startOfDay(for: .now)) ?? .now
        _showsMonth = State(initialValue: edit.draft.day >= week)
    }

    var body: some View {
        let today = Calendar.current.startOfDay(for: .now)
        VStack(spacing: 0) {
            if showsMonth {
                DatePicker("Le jour", selection: Binding(get: { edit.draft.day }, set: { edit.move(to: $0) }), in: today..., displayedComponents: .date)
                    .datePickerStyle(.graphical).labelsHidden().environment(\.locale, AppLanguage.locale).padding(.horizontal, 12)
            } else {
                week(from: today)
            }
            HStack {
                Text("À quelle heure").font(SteelType.label)
                Spacer(minLength: 8)
                SteelStepper(name: String(localized: "l’heure"), value: edit.hour.map(SteelWords.clock) ?? "—") { quarters in
                    withAnimation(.snappy) { edit.shift(by: quarters) }
                }
            }
            .padding(.horizontal, 20)
            .frame(minHeight: 62)
            HStack {
                if !showsMonth { other(String(localized: "Un autre jour")) { showsMonth = true } }
                Spacer(minLength: 8)
                if edit.hour != nil { other(String(localized: "Sans heure")) { edit.draft.startTime = nil } }
            }
            .padding(.horizontal, 20)
        }
        .padding(.vertical, 12)
    }

    private func other(_ title: String, _ act: @escaping () -> Void) -> some View {
        Button { withAnimation(.snappy, act) } label: { Text(title).font(SteelType.label).underline().frame(minHeight: 44).contentShape(.rect) }.buttonStyle(.plain)
    }

    private func week(from today: Date) -> some View {
        let days = (0..<7).compactMap { Calendar.current.date(byAdding: .day, value: $0, to: today) }
        return HStack(spacing: 0) {
            ForEach(days, id: \.self) { day in
                let isChosen = Calendar.current.isDate(day, inSameDayAs: edit.draft.day)
                Button { withAnimation(.snappy) { edit.move(to: day) } } label: {
                    VStack(spacing: 1) {
                        Text(day.formatted(.dateTime.weekday(.abbreviated).locale(AppLanguage.locale)).replacingOccurrences(of: ".", with: ""))
                            .font(SteelType.font(12, relativeTo: .caption)).foregroundStyle(SharpitColor.slate)
                        Text(day.formatted(.dateTime.day())).font(SteelType.font(16, weight: .medium))
                        Circle().frame(width: 5, height: 5).opacity(taken.contains(day) ? 0.7 : 0)
                    }
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .frame(maxWidth: .infinity, minHeight: 62)
                    .background { if isChosen { RoundedRectangle(cornerRadius: SharpitRadius.inset, style: .continuous).fill(SharpitColor.foreground.opacity(0.12)) } }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(day.formatted(.dateTime.weekday(.wide).day().locale(AppLanguage.locale)))
                .accessibilityValue(taken.contains(day) ? String(localized: "déjà une séance") : "")
                .accessibilityAddTraits(isChosen ? .isSelected : [])
            }
        }
        .padding(.horizontal, 12)
    }
}

nonisolated extension StrengthExerciseDraft: Hashable {
    func hash(into hasher: inout Hasher) { hasher.combine(id) }
}
