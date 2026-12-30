import SwiftUI

/// A session to come, grown out of its row. Its length, its steps, its day are changed where they are
/// read; nothing leaves before « Garder ».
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
    @Environment(ProStore.self) private var pro: ProStore?
    @Environment(GuidedWorkoutDock.self) private var workout: GuidedWorkoutDock?

    private enum Question { case day }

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
                sentence.padding(.top, SharpitSpacing.sm)
                SteelSides(lift: 10) {
                    if !isLift { line.padding(.top, SharpitSpacing.lg) }
                    if isLift {
                        let exercises = edit.draft.exercises.filter(\.isNamed)
                        SteelWorkedMuscles(loads: SteelMuscleLoad.of(exercises)).padding(.top, SharpitSpacing.lg)
                        SteelHead(title: SteelLiftWords.count(exercises.count)).padding(.top, SharpitSpacing.xl).padding(.bottom, 4)
                        SteelLiftPlan(exercises: exercises) { looked = $0 }
                    } else {
                        steps.padding(.top, SharpitSpacing.lg)
                        let loads = SteelMuscleLoad.of(edit.sport)
                        if !loads.isEmpty { SteelWorkedMuscles(loads: loads).padding(.vertical, 28) }
                    }
                } trailing: {
                    change
                    watch
                    routines
                    reason
                    ground.padding(.top, SharpitSpacing.xl).zIndex(1)
                    figures.padding(.top, SharpitSpacing.xl)
                }
            }
            .steelColumn(.wide)
            .padding(.top, 2)
            .padding(.bottom, 32)
        }
        .steelScroll()
        .steelBar(when, isKey: edit.item.isKey, choices: menu, openCoach: discuss)
        .steelBarPopover(isPresented: Binding(get: { asking == .day }, set: { asking = $0 ? .day : nil }), width: 340) { SteelDayPicker(edit: edit, taken: taken) }
        .safeAreaBar(edge: .bottom, spacing: 0) { bar }
        .steelPage()
        .sharpitOnscreenEntity(WidgetSnapshot.link("/plan/session/\(item.id)"))
        .onChange(of: item) { _, fresh in edit.take(fresh) }
        .task(id: item.id) { last = await desk.last(like: edit.name, sport: edit.sport, before: item.date) }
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

    /// The session's own sign and name, as its row has them; its length answers to a touch.
    private var sentence: some View {
        SteelTitle(sport: edit.sport) {
            SteelSentence(edit.name, size: 26)
            GlassMenu(edit.minutes.map(SteelWords.longDuration) ?? String(localized: "combien ?"), choices: lengths)
        }
    }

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
            .frame(height: 112)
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
                .containerRelativeFrame(.horizontal, alignment: .leading) { width, _ in
                    let line = min(width, 440) - 48
                    return max(140, line * min(1, edit.legs.reduce(0) { $0 + $1.width } / span))
                }
                .padding(.top, SharpitSpacing.xs)
            }
        }
    }

    // MARK: - Steps

    @ViewBuilder
    private var steps: some View {
        if edit.legs.isEmpty {
            if let words = edit.item.description ?? edit.item.notes { Text(words).font(SteelType.label).lineSpacing(2).foregroundStyle(SharpitColor.slate) }
        } else {
            VStack(alignment: .leading, spacing: 0) {
                SteelHead(title: String(localized: "Le déroulé")).padding(.bottom, 4)
                ForEach(edit.legs) { leg in row(leg) }
            }
        }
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
        .overlay(alignment: .bottom) { CliniqueDivider().padding(.leading, 28) }
    }

    /// What the morning changed in it, said once.
    @ViewBuilder
    private var change: some View {
        if let change = item.change, !edit.isChanged {
            Text("Changée par ton coach le \(change.at.formatted(.dateTime.day().month(.wide).locale(AppLanguage.locale))).")
                .font(SteelType.note).foregroundStyle(SharpitColor.slate).padding(.top, SharpitSpacing.sm)
        }
    }

    @ViewBuilder
    private var watch: some View {
        if let state = desk.watchState(of: edit.item), !edit.isChanged {
            Group {
                if state == .sent {
                    SteelMenu(choices: [
                        SteelChoice(title: String(localized: "Renvoyer sur ma montre"), effect: String(localized: "La version déjà sur ta montre est remplacée."), symbol: "arrow.clockwise", action: sendToWatch),
                    ]) {
                        HStack(spacing: 6) {
                            Image(systemName: "applewatch").font(.system(size: 14))
                            Text("Déjà sur ta montre").font(SteelType.note)
                            Image(systemName: "chevron.down").font(.system(size: 11, weight: .semibold)).accessibilityHidden(true)
                        }
                        .foregroundStyle(SharpitColor.slate)
                        .frame(minHeight: 44)
                        .contentShape(.rect)
                    }
                    .disabled(desk.sending != nil)
                    .opacity(desk.sending == nil ? 1 : 0.5)
                } else {
                    SteelSoftButton(
                        state == .moved ? String(localized: "Mettre à jour ta montre") : String(localized: "Envoyer sur ta montre"), symbol: "applewatch", action: sendToWatch
                    )
                    .disabled(desk.sending != nil)
                    .opacity(desk.sending == nil ? 1 : 0.5)
                }
            }
            .padding(.top, SharpitSpacing.md)
            if let watchNotice { Text(watchNotice).font(SteelType.note).foregroundStyle(SharpitColor.slate).padding(.top, SharpitSpacing.xs) }
        }
    }

    @ViewBuilder
    private var routines: some View {
        if let routines = edit.told.breakdown?.routines, SessionRoutinesReadout.hasMoves(routines) {
            Button { inner = .routines } label: {
                SteelItem(name: String(localized: "Avant et après"), note: Self.spoken(routines)) {
                    SteelPoint()
                }
            }
            .buttonStyle(.plain)
            .padding(.top, SharpitSpacing.sm)
        }
    }

    /// Why the coach wrote it, read when asked for.
    @ViewBuilder
    private var reason: some View {
        if let why = edit.told.rationale, !why.isEmpty { SteelFoldedItem(name: String(localized: "Pourquoi cette séance")) { Text(why) } }
    }

    private static func spoken(_ routines: V1SessionRoutines) -> String {
        [
            routines.warmup.moves.isEmpty ? nil : String(localized: "\(routines.warmup.minutes) min pour t’échauffer"),
            routines.cooldown.moves.isEmpty ? nil : String(localized: "\(routines.cooldown.minutes) min pour t’étirer"),
        ].compactMap(\.self).joined(separator: ", ")
    }

    // MARK: - Around

    /// The place is only asked where the answer changes something: a run or a ride may be done inside.
    @ViewBuilder
    private var ground: some View {
        if let conditions = edit.item.conditions, PlannedSessionPreview.isAhead(edit.item) {
            if let weather = conditions.weather, !weather.isEmpty, let place = SteelGroundChoice(sport: edit.sport) {
                SteelGroundQuestion(choice: place, weather: weather, advisories: conditions.advisories, hour: edit.hour)
            } else {
                SteelForecast(weather: conditions.weather, advisories: conditions.advisories)
            }
        }
    }

    private var figures: some View {
        HStack(alignment: .top, spacing: 26) {
            if let load = edit.load {
                if let usualDay, usualDay > 0 {
                    SteelWideRule.load(load, usualDay: usualDay, isEstimate: edit.isChanged)
                } else {
                    SteelFigure(name: String(localized: "Charge"), value: "\(Int(load.rounded()))")
                }
            }
            if let last {
                Button { open(.activity(last.id)) } label: { SteelLastTime(item: last, name: edit.name, recordings: desk.recordings) }
                    .buttonStyle(.plain)
                    .accessibilityHint("Ouvre cette séance")
            } else {
                Color.clear.frame(maxWidth: .infinity, maxHeight: 1)
            }
        }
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
        choices.append(SteelChoice(title: String(localized: "Un autre jour"), symbol: "calendar") { asking = .day })
        return choices
    }

    private var menu: [SteelChoice] {
        var choices = [SteelChoice(title: String(localized: "Changer de jour ou d’heure"), symbol: "calendar") { asking = .day }]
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

/// Where a session is done, when that is worth asking: the answer is kept for the next ones.
struct SteelGroundChoice {
    let sport: V1ActivityType

    init?(sport: V1ActivityType) {
        guard sport == .run || sport == .bike else { return nil }
        self.sport = sport
    }

    var key: String { "sharpit.steel.ground.\(sport.rawValue)" }
    var lead: String { sport == .run ? String(localized: "Tu cours") : String(localized: "Tu roules") }
    var inside: String { sport == .run ? String(localized: "Sur tapis") : String(localized: "Sur home trainer") }
}

private struct SteelGroundQuestion: View {
    let choice: SteelGroundChoice
    let weather: V1SessionWeather
    let advisories: [V1SessionAdvisory]
    let hour: Double?
    @AppStorage private var place: String

    init(choice: SteelGroundChoice, weather: V1SessionWeather, advisories: [V1SessionAdvisory], hour: Double?) {
        self.choice = choice
        self.weather = weather
        self.advisories = advisories
        self.hour = hour
        _place = AppStorage(wrappedValue: "", choice.key)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SteelAsk(lead: choice.lead, word: word, choices: answers)
            if place == "outside" {
                SteelFacts(facts: facts).padding(.top, SharpitSpacing.sm)
                SteelForecast(weather: nil, advisories: advisories).padding(.top, SharpitSpacing.xs)
            } else if place != "inside" {
                SteelForecast(weather: weather, advisories: advisories).padding(.top, SharpitSpacing.xs)
            }
        }
    }

    private var word: String {
        switch place {
        case "outside": String(localized: "dehors.")
        case "inside": choice.inside.lowercasedFirst + "."
        default: String(localized: "où ?")
        }
    }

    private var answers: [SteelChoice] {
        func answer(_ title: String, _ value: String, _ effect: String? = nil) -> SteelChoice {
            SteelChoice(title: title, effect: effect, isChosen: place == value) { withAnimation(.snappy) { place = value } }
        }
        return [answer(String(localized: "Dehors"), "outside", String(localized: "Avec la météo prévue")), answer(choice.inside, "inside")]
    }

    private var facts: [(value: String, name: String)] {
        var facts: [(value: String, name: String)] = []
        if let temperature = SessionWeatherReadout.temperature(weather) {
            facts.append((temperature, hour.map { String(localized: "à \(SteelWords.clock($0))") } ?? String(localized: "température")))
        }
        if let chance = weather.maxPrecipitationProbabilityPct.flatMap({ Int(exactly: $0.rounded()) }) {
            facts.append((chance >= 50 ? String(localized: "pluie") : String(localized: "sec"), String(localized: "pluie \(chance) %")))
        }
        if let wind = weather.maxWindMps, let speed = Int(exactly: (wind * 3.6).rounded()) { facts.append(("\(speed) km/h", String(localized: "vent"))) }
        return facts
    }
}

/// The last session of the same name: what it was run at, and its line.
private struct SteelLastTime: View {
    let item: V1ActivityListItem
    let name: String
    let recordings: SteelRecordings

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("La dernière fois").font(SteelType.caption).foregroundStyle(SharpitColor.slate)
            Text(SteelMeasureWords.pace(of: item)).font(SteelType.font(26, weight: .medium, relativeTo: .title2)).tracking(-0.4).padding(.top, 1)
            Group {
                if let measure = recordings[item.id]?.measures.first(where: { $0.kind == .heart }) { SteelRanLine(measure: measure) } else { Color.clear }
            }
            .frame(height: 22)
            .padding(.top, SharpitSpacing.xxs)
            Text(note).font(SteelType.caption).foregroundStyle(SharpitColor.slate).padding(.top, SharpitSpacing.xs)
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
        .task { await recordings.read(item.id) }
    }

    private var note: String {
        [
            item.date.formatted(.dateTime.day().month(.wide).locale(AppLanguage.locale)),
            item.rpe.map { SteelEffortWord(rpe: $0).name.lowercasedFirst },
        ].compactMap(\.self).joined(separator: ", ")
    }
}

nonisolated extension StrengthExerciseDraft: Hashable {
    func hash(into hasher: inout Hasher) { hasher.combine(id) }
}
