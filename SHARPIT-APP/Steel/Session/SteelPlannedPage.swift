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
    let back: String
    let flight: SteelFlight
    let close: () -> Void
    /// How a session followed here is written; nil when nothing can be.
    let finish: () -> GuidedStrengthFinishContext?
    let open: SteelOpener

    @State private var edit: SteelSessionEdit
    @State private var picked: Int?
    /// The exercise shown large, in a strength session.
    @State private var lifted: UUID?
    @State private var looked: StrengthExerciseDraft?
    @State private var asking: Question?
    @State private var inner: Inner?
    @State private var isDeleting = false
    @State private var showsReason = false
    @State private var isShowingPro = false
    @State private var watchNotice: String?
    @State private var last: V1ActivityListItem?
    @Namespace private var doors
    @Environment(ProStore.self) private var pro: ProStore?
    @Environment(GuidedWorkoutDock.self) private var workout: GuidedWorkoutDock?

    private enum Question { case length, menu, day, place }

    enum Inner: String, Identifiable {
        case steps, exercises, link, routines
        var id: String { rawValue }
    }

    init(
        desk: SteelSessionDesk, item: V1PlannedSessionItem, taken: Set<Date>, usualDay: Double?, back: String,
        flight: SteelFlight, close: @escaping () -> Void, finish: @escaping () -> GuidedStrengthFinishContext?, open: @escaping SteelOpener
    ) {
        self.desk = desk
        self.item = item
        self.taken = taken
        self.usualDay = usualDay
        self.back = back
        self.flight = flight
        self.close = close
        self.finish = finish
        self.open = open
        let edit = SteelSessionEdit(item: item)
        _edit = State(initialValue: edit)
        _picked = State(initialValue: edit.mainLeg?.id)
        _lifted = State(initialValue: SteelLiftReading.main(of: edit.draft.exercises))
    }

    /// Exercises to do, whatever the session is filed under: a mobility session has some too.
    private var isLift: Bool { edit.draft.exercises.contains(where: \.isNamed) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                head.zIndex(3)
                sentence.padding(.top, 8).zIndex(2)
                if !isLift { line.padding(.top, 22) }
                VStack(alignment: .leading, spacing: 0) {
                    if isLift {
                        SteelLiftPlan(exercises: edit.draft.exercises.filter(\.isNamed), picked: $lifted, doors: doors) { looked = $0 }
                    } else {
                        steps.padding(.top, 20)
                    }
                    change
                    watch
                    routines
                    reason
                    ground.padding(.top, 34).zIndex(1)
                    figures.padding(.top, 36)
                }
                .opacity(flight.words)
            }
            .steelColumn()
            .padding(.top, 10)
            .padding(.bottom, 110)
        }
        .steelScroll()
        .steelPullsClosed(!edit.isChanged, close: close)
        .overlay(alignment: .bottom) { bar.opacity(flight.words) }
        .onChange(of: item) { _, fresh in edit.take(fresh) }
        .task(id: item.id) { last = await desk.last(like: edit.name, sport: edit.sport, before: item.date) }
        .fullScreenCover(item: $inner) { inner in page(inner).navigationTransition(.zoom(sourceID: inner, in: doors)) }
        .fullScreenCover(item: $looked) { exercise in
            SteelExercisePage(name: exercise.name, catalogId: exercise.exerciseCatalogId, back: edit.name, next: exercise, tokenProvider: desk.tokenProvider)
                .navigationTransition(.zoom(sourceID: exercise.id, in: doors))
        }
        .sheet(isPresented: $isShowingPro) { if let pro { SharpitProPaywallSheet(store: pro) } }
        .alert("Supprimer cette séance ?", isPresented: $isDeleting) {
            Button("Supprimer la séance", role: .destructive) {
                desk.editor.delete(edit.item)
                close()
            }
            Button("Annuler", role: .cancel) {}
        } message: {
            Text("Elle disparaît de ton plan.")
        }
    }

    // MARK: - Head

    private var head: some View {
        HStack(spacing: 8) {
            Text(when).font(SteelType.font(15, weight: .medium, relativeTo: .subheadline)).contentTransition(.numericText())
                .steelLands(.when, size: 15)
            if item.isKey {
                Image(systemName: "key.fill").font(.system(size: 11, weight: .semibold)).rotationEffect(.degrees(-45)).opacity(0.8 * flight.words)
                    .accessibilityLabel("séance clé")
            }
        }
        .frame(maxWidth: .infinity, minHeight: 20, alignment: .leading)
        .padding(.trailing, 60)
        .overlay(alignment: .topTrailing) { ball }
        // In an overlay of its own: a panel sets how high its line stands, and the head must stay on top.
        .overlay(alignment: .top) {
            Color.clear.frame(height: 1)
                .steelPanel(isOpen: isAsking(.day), width: 340, from: 0.9, drop: 78) { SteelDayPicker(edit: edit, taken: taken) }
        }
    }

    /// The steel button is the session itself: what is rare about it lives in there.
    private var ball: some View {
        Button { ask(.menu) } label: {
            SteelKnob(symbol: edit.sport.steelSymbol, diameter: 36).frame(width: 54, height: 54).contentShape(.circle)
        }
        .buttonStyle(.plain)
        .steelLands(.ball, size: 36)
        .accessibilityLabel(edit.name)
        .accessibilityHint("Déplacer, relier ou supprimer cette séance")
        .offset(x: 10, y: -14)
        .overlay(alignment: .topTrailing) {
            Color.clear.frame(width: 286, height: 1)
                .steelChoices(menu, isOpen: isAsking(.menu), width: 286, from: 0.9, drop: 46)
        }
    }

    private var sentence: some View {
        SteelAsk(
            lead: edit.minutes == nil ? edit.name : edit.name + ",", word: edit.minutes.map { SteelWords.longDuration($0) + "." } ?? String(localized: "combien ?"),
            choices: lengths, isOpen: isAsking(.length)
        ) {
            $0.steelLands(.name, size: 26)
        } word: {
            $0.steelLands(.length, size: 26, edge: 1)
        }
    }

    @ViewBuilder
    private var line: some View {
        if edit.shape != nil {
            let span = max(edit.legs.reduce(0) { $0 + $1.width }, SteelLegReading.legs(of: edit.item).reduce(0) { $0 + $1.width })
            GeometryReader { proxy in
                SteelEffortLine(legs: edit.legs, picked: picked, span: span, height: nil, isolation: flight.words)
                    .modifier(SteelGrowth(home: flight.homes[.line]?.frame, full: CGSize(width: proxy.size.width, height: 112), progress: flight.progress))
                    .contentShape(.rect)
                    .simultaneousGesture(DragGesture(minimumDistance: 0).onChanged { touch in
                        guard flight.words > 0.9,
                              let leg = SteelEffortLine.leg(at: touch.location.x / proxy.size.width, in: edit.legs, span: span), leg.id != picked else { return }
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
                .opacity(0.78 * flight.words)
                .containerRelativeFrame(.horizontal, alignment: .leading) { width, _ in
                    let line = min(width, 440) - 48
                    return max(140, line * min(1, edit.legs.reduce(0) { $0 + $1.width } / span))
                }
                .padding(.top, 8)
            }
        }
    }

    // MARK: - Steps

    @ViewBuilder
    private var steps: some View {
        if edit.legs.isEmpty {
            if let words = item.description ?? item.notes { Text(words).font(SteelType.label).lineSpacing(2).opacity(0.82) }
        } else {
            VStack(spacing: 0) { ForEach(edit.legs) { leg in row(leg) } }
        }
    }

    private func row(_ leg: SteelLeg) -> some View {
        let isPicked = picked == leg.id
        return VStack(alignment: .leading, spacing: 0) {
            Button { withAnimation(.snappy(duration: 0.32)) { picked = isPicked ? nil : leg.id } } label: {
                SteelItem(leg.name, isPicked ? leg.aim ?? (leg.block == nil ? leg.dose : "") : leg.dose, isStrong: isPicked)
            }
            .buttonStyle(.plain)
            .accessibilityValue([leg.dose, leg.aim].compactMap(\.self).joined(separator: ", "))
            if isPicked, leg.tip != nil || leg.block != nil {
                HStack(spacing: 14) {
                    Text(leg.tip ?? "").font(SteelType.note).opacity(0.8).lineSpacing(1.5).fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    if leg.block != nil {
                        SteelStepper(name: leg.name, value: leg.count.map { String(localized: "\($0) fois") } ?? leg.dose) { direction in
                            withAnimation(.smooth(duration: 0.35)) { edit.nudge(leg, by: direction) }
                        }
                    }
                }
                .padding(.bottom, 14)
                .transition(.opacity.combined(with: .scale(scale: 0.96, anchor: .top)))
            }
        }
    }

    /// What the morning changed in it, said once.
    @ViewBuilder
    private var change: some View {
        if let change = item.change, !edit.isChanged {
            Text("Changée par ton coach le \(change.at.formatted(.dateTime.day().month(.wide).locale(AppLanguage.locale))).")
                .font(SteelType.note).opacity(0.8).padding(.top, 10)
        }
    }

    @ViewBuilder
    private var watch: some View {
        if let state = desk.watchState(of: edit.item), !edit.isChanged {
            Group {
                if state == .sent {
                    HStack(spacing: 6) {
                        Image(systemName: "applewatch").font(.system(size: 14))
                        Text("Déjà sur ta montre").font(SteelType.note)
                    }
                    .opacity(0.8)
                    .accessibilityElement(children: .combine)
                } else {
                    SteelSoftButton(
                        state == .moved ? String(localized: "Mettre à jour ta montre") : String(localized: "Envoyer sur ta montre"), symbol: "applewatch", action: sendToWatch
                    )
                    .disabled(desk.sending != nil)
                    .opacity(desk.sending == nil ? 1 : 0.5)
                }
            }
            .padding(.top, 14)
            if let watchNotice { Text(watchNotice).font(SteelType.note).opacity(0.8).padding(.top, 8) }
        }
    }

    @ViewBuilder
    private var routines: some View {
        if let routines = edit.told.breakdown?.routines, SessionRoutinesReadout.hasMoves(routines) {
            Button { inner = .routines } label: {
                SteelItem(name: String(localized: "Avant et après"), note: Self.spoken(routines)) {
                    Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).opacity(0.6)
                }
            }
            .buttonStyle(.plain)
            .matchedTransitionSource(id: Inner.routines, in: doors)
            .padding(.top, 10)
        }
    }

    /// Why the coach wrote it, read when asked for.
    @ViewBuilder
    private var reason: some View {
        if let why = edit.told.rationale, !why.isEmpty {
            Button { withAnimation(.snappy(duration: 0.32)) { showsReason.toggle() } } label: {
                SteelItem(name: String(localized: "Pourquoi cette séance")) {
                    Image(systemName: "chevron.down").font(.system(size: 13, weight: .semibold)).opacity(0.6).rotationEffect(.degrees(showsReason ? 180 : 0))
                }
            }
            .buttonStyle(.plain)
            .accessibilityValue(showsReason ? String(localized: "Ouvert") : String(localized: "Fermé"))
            if showsReason {
                Text(why).font(SteelType.label).lineSpacing(2).opacity(0.82).fixedSize(horizontal: false, vertical: true)
                    .transition(.opacity.combined(with: .scale(scale: 0.96, anchor: .top)))
            }
        }
    }

    private static func spoken(_ routines: V1SessionRoutines) -> String {
        [
            routines.warmup.moves.isEmpty ? nil : String(localized: "\(routines.warmup.minutes) min pour t’échauffer"),
            routines.cooldown.moves.isEmpty ? nil : String(localized: "\(routines.cooldown.minutes) min pour t’étirer"),
        ].compactMap(\.self).joined(separator: ", ")
    }

    // MARK: - Around

    /// Only where the answer changes something: the forecast is the place's.
    @ViewBuilder
    private var ground: some View {
        if let weather = edit.item.conditions?.weather, !weather.isEmpty, PlannedSessionPreview.isAhead(edit.item), let place = SteelGroundChoice(sport: edit.sport) {
            SteelGroundQuestion(choice: place, weather: weather, advisories: item.conditions?.advisories ?? [], hour: edit.hour, isOpen: isAsking(.place))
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

    private var bar: some View {
        ZStack {
            Group {
                if let start {
                    SteelLeafBar(back: back, close: close, openCoach: discuss) { Button(workout?.active == nil ? "Commencer" : "Reprendre", action: start).buttonStyle(.steelTempered) }
                } else {
                    SteelLeafBar(back: back, close: close, openCoach: discuss)
                }
            }
            .opacity(edit.isChanged ? 0 : 1)
            .allowsHitTesting(!edit.isChanged)
            .accessibilityHidden(edit.isChanged)
            SteelKeepBar(cancel: { withAnimation(.smooth(duration: 0.45)) { edit.undo(); asking = nil } }, keep: keep)
                .opacity(edit.isChanged ? 1 : 0)
                .allowsHitTesting(edit.isChanged)
                .accessibilityHidden(!edit.isChanged)
        }
        .animation(.smooth(duration: 0.35), value: edit.isChanged)
    }

    private func discuss() { open(.discuss(CoachDiscuss.describe(.plannedSession(sessionId: item.id), name: edit.name))) }

    /// Follows the session on the iPhone; nil when it has nothing to follow, or is already done.
    private var start: (() -> Void)? {
        guard isLift, item.completed != true, let workout, let finish = finish() else { return nil }
        return {
            guard let session = GuidedStrengthSession.make(
                title: edit.name, plannedSessionId: item.id, prescription: StrengthExerciseDraft.prescription(edit.draft.exercises)
            ) else { return }
            workout.start(session, finish: finish)
        }
    }

    // MARK: - Asking

    private func ask(_ question: Question) { withAnimation(.snappy) { asking = asking == question ? nil : question } }

    private func isAsking(_ question: Question) -> Binding<Bool> {
        Binding(get: { asking == question }, set: { isOpen in asking = isOpen ? question : nil })
    }

    private func answered(_ change: () -> Void) {
        withAnimation(.snappy) { asking = nil }
        withAnimation(.smooth(duration: 0.5), change)
    }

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
            choices.append(SteelChoice(title: String(localized: "Renfo à la place"), effect: String(localized: "Le coach te propose la suite")) {
                answered {}
                let day = edit.item.date.formatted(.dateTime.weekday(.wide).day().month(.wide).locale(AppLanguage.locale))
                open(.adapter(String(localized: "Je préfère faire du renfo à la place de « \(edit.name) », \(day).")))
            })
        }
        choices.append(SteelChoice(title: String(localized: "Un autre jour")) { ask(.day) })
        return choices
    }

    private var menu: [SteelChoice] {
        var choices = [SteelChoice(title: String(localized: "Changer de jour ou d’heure")) { ask(.day) }]
        if edit.sport == .strength {
            choices.append(SteelChoice(title: String(localized: "Changer les exercices"), effect: String(localized: "Leur ordre, leurs séries, leurs charges")) {
                answered {}
                inner = .exercises
            })
        } else if edit.draft.steps != nil {
            choices.append(SteelChoice(title: String(localized: "Changer les étapes"), effect: String(localized: "En ajouter, en retirer")) {
                answered {}
                inner = .steps
            })
        }
        choices.append(SteelChoice(title: String(localized: "Déjà faite"), effect: String(localized: "La relier à ton activité")) {
            answered {}
            inner = .link
        })
        choices.append(SteelChoice(title: String(localized: "Supprimer")) {
            answered {}
            isDeleting = true
        })
        return choices
    }

    @ViewBuilder
    private func page(_ inner: Inner) -> some View {
        switch inner {
        case .steps: SteelStepsPage(edit: edit, small: [edit.name, SteelWords.inline(when)].joined(separator: ", ")) { steps in
            edit.change(steps)
            keep()
        }
        case .exercises:
            SteelLiftEditPage(
                exercises: edit.draft.exercises, small: [edit.name, SteelWords.inline(when)].joined(separator: ", "), back: edit.name, tokenProvider: desk.tokenProvider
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
                SteelRoutinePage(routines: routines, small: [edit.name, SteelWords.inline(when)].joined(separator: ", "), back: edit.name, sport: edit.sport, record: recordRoutine)
            }
        }
    }

    /// Said from the session's day on: a warm-up is not done the day before.
    private var recordRoutine: ((V1RoutinePart, V1RoutineStatus?) -> Void)? {
        guard Calendar.current.startOfDay(for: item.date) <= Calendar.current.startOfDay(for: .now) else { return nil }
        return { part, status in desk.editor.markRoutine(part, of: item, as: status) }
    }

    private func keep() {
        let edited = desk.editor.save(edit.draft, from: edit.original, of: edit.item)
        withAnimation(.smooth(duration: 0.4)) {
            asking = nil
            edit.keep(edited)
        }
    }

    private func sendToWatch() {
        if let pro, !pro.isPro { return isShowingPro = true }
        Task {
            let (message, needsPro) = await desk.send(edit.item)
            withAnimation(.smooth) { watchNotice = message }
            isShowingPro = needsPro
        }
    }

    private var when: String { SteelWords.moment(edit.draft.day, hour: edit.hour) }
}

/// « Annuler » and the one tempered button of the page.
struct SteelKeepBar: View {
    var name = String(localized: "Garder")
    let cancel: () -> Void
    let keep: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Button("Annuler", action: cancel).buttonStyle(.steelCold).frame(width: 128)
            Button(name, action: keep).buttonStyle(.steelTempered)
        }
        .frame(maxWidth: 362)
        .padding(.horizontal, 20)
        .padding(.bottom, 4)
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
    }
}

/// Seven days ahead, those already taken carrying a dot; under them, the hour.
private struct SteelDayPicker: View {
    let edit: SteelSessionEdit
    let taken: Set<Date>

    var body: some View {
        let today = Calendar.current.startOfDay(for: .now)
        let days = (0..<7).compactMap { Calendar.current.date(byAdding: .day, value: $0, to: today) }
        SteelPanel {
            HStack(spacing: 0) {
                ForEach(days, id: \.self) { day in
                    let isChosen = Calendar.current.isDate(day, inSameDayAs: edit.draft.day)
                    Button { withAnimation(.snappy) { edit.move(to: day) } } label: {
                        VStack(spacing: 1) {
                            Text(day.formatted(.dateTime.weekday(.abbreviated).locale(AppLanguage.locale)).replacingOccurrences(of: ".", with: ""))
                                .font(SteelType.font(12, relativeTo: .caption)).opacity(0.8)
                            Text(day.formatted(.dateTime.day())).font(SteelType.font(18, weight: .medium))
                            Circle().frame(width: 5, height: 5).opacity(taken.contains(day) ? 0.7 : 0)
                        }
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                        .frame(maxWidth: .infinity, minHeight: 62)
                        .background { if isChosen { RoundedRectangle(cornerRadius: 18, style: .continuous).fill(.primary.opacity(0.12)) } }
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(day.formatted(.dateTime.weekday(.wide).day().locale(AppLanguage.locale)))
                    .accessibilityValue(taken.contains(day) ? String(localized: "déjà une séance") : "")
                    .accessibilityAddTraits(isChosen ? .isSelected : [])
                }
            }
            .padding(.horizontal, 12)
            HStack {
                Text("À quelle heure").font(SteelType.label)
                Spacer(minLength: 8)
                SteelStepper(name: String(localized: "l’heure"), value: edit.hour.map(SteelWords.clock) ?? "—") { quarters in
                    withAnimation(.snappy) { edit.shift(by: quarters) }
                }
            }
            .padding(.horizontal, 20)
            .frame(minHeight: 62)
        }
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
    @Binding var isOpen: Bool
    @AppStorage private var place: String

    init(choice: SteelGroundChoice, weather: V1SessionWeather, advisories: [V1SessionAdvisory], hour: Double?, isOpen: Binding<Bool>) {
        self.choice = choice
        self.weather = weather
        self.advisories = advisories
        self.hour = hour
        _isOpen = isOpen
        _place = AppStorage(wrappedValue: "", choice.key)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SteelAsk(lead: choice.lead, word: word, choices: answers, isOpen: $isOpen, width: 270, opensUp: true)
            if place == "outside" {
                SteelFacts(facts: facts).padding(.top, 12)
                if let first = advisories.first {
                    Text(first.rationale).font(SteelType.note).opacity(0.8).fixedSize(horizontal: false, vertical: true).padding(.top, 12)
                }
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
            SteelChoice(title: title, effect: effect, isChosen: place == value) { withAnimation(.snappy) { place = value; isOpen = false } }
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
            Text("La dernière fois").font(SteelType.caption).opacity(0.78)
            Text(SteelMeasureWords.pace(of: item)).font(SteelType.font(26, weight: .medium, relativeTo: .title2)).tracking(-0.9).padding(.top, 1)
            Group {
                if let measure = recordings.known[item.id]?.measures.first(where: { $0.kind == .heart }) { SteelRanLine(measure: measure) } else { Color.clear }
            }
            .frame(height: 22)
            .padding(.top, 4)
            Text(note).font(SteelType.caption).opacity(0.78).padding(.top, 8)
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
