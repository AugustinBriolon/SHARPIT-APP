import SwiftUI

struct SteelWeekPage: View {
    let plan: PlanStore
    let weeks: SteelWeeksStore
    let editor: PlanEditor
    let offer: SteelWeekOffer
    let trips: [CoachMemoryEntry]
    /// Today as the server last read it, for what it says of the plan.
    var news: TodayFold?
    let tests: ThresholdTestStore
    let open: SteelOpener

    @State private var isPicking = false
    @State private var isAskingPro = false
    @Environment(ProStore.self) private var pro: ProStore?
    /// What was said yes to, kept so that the week does not ask twice.
    @AppStorage("sharpit.week.agreed") private var agreedSessions = ""
    /// Bumped by a yes: the week's sessions answer it.
    @State private var cheer = 0
    /// The last move, said once and undone from here.
    @State private var moved: Move?

    private struct Move: Equatable {
        var line: String
        /// The session where it now stands, and the day it came from.
        var session: V1PlannedSessionItem
        var from: Date
    }

    var body: some View {
        ScrollView { column(plan.selectedOffset) }
        .scrollsToTop(whenChanged: plan.selectedOffset)
        .steelScroll()
        .refreshable {
            open(.planChanged)
            open(.pulled)
        }
        .steelTurns(plan.weekStart, step: turn, select: { show(plan.offset(forWeekContaining: $0)) }) { start in
            column(plan.offset(forWeekContaining: start))
        }
        .safeAreaBar(edge: .bottom, spacing: 0) { if offer.isWaiting { answer } }
        .animation(.smooth(duration: 0.35), value: offer.isWaiting)
        .animation(SharpitMotion.gated(.smooth(duration: 0.35)), value: offer.isStuck)
        .steelBar(SteelWeekReading.title(from: plan.weekStart))
        .toolbar {
            ToolbarItem(placement: .principal) {
                Button { isPicking = true } label: { SteelTitleLabel(SteelWeekReading.title(from: plan.weekStart)) }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityHint("Choisir une autre semaine, ou glisser pour la précédente")
                    .steelPopover(isPresented: $isPicking, width: 340) { SteelWeekMonth(plan: plan) { isPicking = false } }
            }
            // On its own side: beside the other button it pushed the week's name out of the middle.
            ToolbarItem(placement: .topBarLeading) { SteelMore(choices: ways) }
            ToolbarItem(placement: .topBarTrailing) {
                SteelMenu(choices: additions) { Image(systemName: "plus").font(.system(size: 17, weight: .medium)).frame(width: 36, height: 36).contentShape(.circle) }
                    .accessibilityLabel("Ajouter une séance")
            }
        }
        .onChange(of: plan.selectedOffset) { _, _ in
            moved = nil
            offer.cancel()
        }
        .sheet(isPresented: $isAskingPro, onDismiss: { if pro?.pro?.isPro == true { offer.askAgain() } }) { if let pro { SteelProPage(store: pro) } }
        .task { await tests.load() }
        .task(id: plan.selectedOffset) { await weeks.show(plan.selectedOffset, weekStart: plan.weekStart(forOffset:)) }
        .steelPage()
    }

    /// The week shown, or one beside it while a finger turns the page.
    private func column(_ offset: Int) -> some View {
        let isShown = offset == plan.selectedOffset, sessions = sessions(offset), today = today(offset), trips = trips(offset)
        return VStack(alignment: .leading, spacing: 0) {
            sentence(offset).padding(.top, SharpitSpacing.xs)
            if isShown, let moved { undoLine(moved) }
            if isShown, offer.isStuck {
                GlassWord(String(localized: "Annuler"), size: 17) { withAnimation(.smooth) { offer.cancel() } }.padding(.top, 7).transition(.opacity)
            }
            if isShown, plan.isCurrentWeek {
                if SteelPlanNews.isEmpty(news) { SteelTestOffer(tests: tests, open: open).padding(.top, SharpitSpacing.md) } else { SteelPlanNews(fold: news, open: open).padding(.top, SharpitSpacing.md) }
            }
            SteelWeekRail(
                sessions: sessions, days: plan.weekDays(forOffset: offset), today: today, cheer: cheer, open: { open(.session($0.id)) }, move: move
            )
            .padding(.top, SharpitSpacing.lg)
            if !trips.isEmpty { SteelTripLine(journeys: SteelJourney.gathered(trips), today: today) { open(.trips) } }
            SteelSides(lift: 8) {
                rows(offset).padding(.top, trips.isEmpty ? 28 : 16)
            } trailing: {
                SteelWeekColumns(totals: weeks.totals, shown: offset, weekStart: plan.weekStart(forOffset:), choose: show)
                    .padding(.top, SharpitSpacing.xl)
            }
        }
        .steelColumn(.wide)
        .padding(.top, 2)
        .padding(.bottom, 32)
    }

    private func turn(_ step: DaySwipe.Step, from start: Date) -> Date? {
        let next = plan.offset(forWeekContaining: start) + (step == .next ? 1 : -1)
        return PlanStore.offsets.contains(next) ? plan.weekStart(forOffset: next) : nil
    }

    /// What can be done with the plan, whatever the week says.
    private var ways: [SteelChoice] {
        (plan.isCurrentWeek ? [] : [SteelChoice(title: String(localized: "Revenir à cette semaine"), symbol: "arrow.uturn.backward") { show(0) }]) + [
            SteelChoice(title: String(localized: "Ajuster ma semaine"), symbol: "slider.horizontal.3") { open(.adapter("")) },
            SteelChoice(title: String(localized: "Remplir ma semaine"), symbol: "wand.and.sparkles") { open(.generator) },
            SteelChoice(title: String(localized: "Mon bilan"), symbol: "chart.bar") { open(.review) },
            SteelChoice(title: String(localized: "Mes déplacements"), symbol: "airplane") { open(.trips) },
        ]
    }

    /// Something to come, or strength at once.
    private var additions: [SteelChoice] {
        [
            SteelChoice(title: String(localized: "Planifier une séance"), symbol: "calendar.badge.plus") { open(.newSession) },
            SteelChoice(title: String(localized: "Commencer une muscu"), symbol: "dumbbell") {
                open(.workout(.logging(title: V1ActivityType.strength.label, exercises: [])))
            },
        ]
    }

    // MARK: - Pieces

    /// What the coach would change waits for a yes.
    private var answer: some View {
        HStack(spacing: 10) {
            Button("Annuler") { withAnimation(.smooth) { offer.cancel() } }.buttonStyle(.steelCold).frame(width: 128)
            Button(offer.keptCount == 0 ? "Ne rien changer" : "Appliquer") { Task { await offer.apply() } }
                .buttonStyle(.steelTempered)
                .disabled(offer.isApplying)
        }
        .steelColumn()
        .padding(.vertical, 8)
        .transition(.opacity)
    }

    private func sentence(_ offset: Int) -> some View {
        let reading = shownSentence(offset)
        return SteelWordFlow {
            SteelSentence(reading.lead, size: 26)
            if let word = reading.word {
                if reading.ask == .isItRight { GlassMenu(word, choices: choices(offset)) } else { GlassWord(word) { press(reading.ask) } }
            }
            if offset == plan.selectedOffset, offer.isReading { SteelKnot(size: 34) }
        }
    }

    private func shownSentence(_ offset: Int) -> SteelWeekSentence {
        if offset == plan.selectedOffset, let lead = offer.lead { return .init(lead: lead, word: offer.word, ask: offer.ask) }
        switch plan.phase(forOffset: offset) {
        case .loading: return .init(lead: String(localized: "Je lis ta semaine"))
        case .error: return .init(lead: String(localized: "Je n’y arrive pas,"), word: String(localized: "réessayer ?"), ask: nil)
        case .unauthorized: return .init(lead: String(localized: "Ta session a expiré."))
        case .loaded: return SteelWeekReading.sentence(for: sessions(offset), offset: offset, agreed: agreed)
        }
    }

    private func undoLine(_ move: Move) -> some View {
        HStack(spacing: 6) {
            Text(move.line).font(SteelType.label).foregroundStyle(SharpitColor.slate)
            GlassWord(String(localized: "Annuler"), size: 17) {
                withAnimation(.spring(duration: 0.45, bounce: 0.2)) {
                    editor.move(move.session, to: move.from)
                    moved = nil
                }
            }
        }
        .padding(.top, 7)
        .transition(.opacity)
    }

    private func rows(_ offset: Int) -> some View {
        let sessions = sessions(offset), isShown = offset == plan.selectedOffset
        return VStack(alignment: .leading, spacing: 14) {
            ForEach(sessions.sorted { ($0.day, $0.hour ?? 24) < ($1.day, $1.hour ?? 24) }) { session in
                SteelWeekRow(
                    session: session, when: when(session, offset),
                    change: session.plannedId.flatMap(offer.change(for:)),
                    open: { open(.session(session.id)) },
                    act: { act(on: session) }
                )
                .steelRises()
            }
            ForEach(isShown ? offer.others(than: Set(sessions.compactMap(\.plannedId))) : [], id: \.index) { other in
                VStack(alignment: .leading, spacing: 2) {
                    Text([other.change.action.label, day(of: other.change)].compactMap(\.self).joined(separator: ", ")).font(SteelType.note).foregroundStyle(SharpitColor.slate)
                    HStack(alignment: .firstTextBaseline) {
                        Text(other.change.title ?? other.change.type?.label ?? String(localized: "Séance")).font(SteelType.font(21, weight: .medium)).tracking(-0.4)
                        Spacer(minLength: 8)
                        if let minutes = other.change.durationMin { Text(SteelWords.duration(Int(minutes))).font(SteelType.font(16)) }
                    }
                    Text(other.change.reason).font(SteelType.note).foregroundStyle(SharpitColor.slate)
                    GlassWord(other.isKept ? String(localized: "Refuser") : String(localized: "Accepter"), size: 17) {
                        withAnimation(.smooth(duration: 0.4)) { offer.toggle(at: other.index) }
                    }
                    .padding(.top, SharpitSpacing.xs)
                }
            }
        }
        .onChange(of: sessions, initial: true) { _, sessions in if isShown { offer.know(sessions) } }
    }

    private func day(of change: V1AdaptChange) -> String? {
        change.date.flatMap(TrainingDayId.date).map { $0.formatted(.dateTime.weekday(.wide).day().locale(AppLanguage.locale)) }
    }

    // MARK: - Reading

    private func entries(_ offset: Int) -> [PlanEntry] {
        if case .loaded(let entries) = plan.phase(forOffset: offset) { return entries }
        return []
    }

    private func sessions(_ offset: Int) -> [SteelSession] { SteelSessionReading.sessions(from: entries(offset)) }
    private var sessions: [SteelSession] { sessions(plan.selectedOffset) }

    private var today: Int { today(plan.selectedOffset) }

    private func today(_ offset: Int) -> Int {
        switch offset {
        case ..<0: 9
        case 0: SteelSessionReading.weekday(.now, .current)
        default: -1
        }
    }

    private func when(_ session: SteelSession, _ offset: Int) -> String {
        let today = today(offset), days = plan.weekDays(forOffset: offset)
        let day: String = if session.day == today {
            String(localized: "Aujourd’hui")
        } else if session.day == today + 1, today >= 0 {
            String(localized: "Demain")
        } else if days.indices.contains(session.day) {
            days[session.day].formatted(.dateTime.weekday(.wide).day().locale(AppLanguage.locale)).capitalizedFirst
        } else { "" }
        return [day, session.state == .missed ? nil : session.hour.map(SteelWords.clock)].compactMap(\.self).joined(separator: ", ")
    }

    private func trips(_ offset: Int) -> [SteelTrip] { SteelTrip.week(of: trips, from: plan.weekStart(forOffset: offset)) }

    // MARK: - Acting

    private func show(_ offset: Int) {
        plan.selectedOffset = offset
    }

    private func press(_ ask: SteelWeekSentence.Ask?) {
        switch ask {
        case .isItRight: break
        case .review: open(.review)
        case .fill: open(.generator)
        case .again: offer.askAgain()
        case .pro: isAskingPro = true
        case nil:
            if case .error = plan.phase { Task { await plan.reload() } }
        }
    }

    private var agreed: Set<String> { Set(agreedSessions.split(separator: "\n").map(String.init)) }

    private func agree() {
        withAnimation(.smooth(duration: 0.4)) {
            agreedSessions = SteelWeekReading.ahead(sessions).union(agreed.count > 60 ? [] : agreed).sorted().joined(separator: "\n")
        }
        Task {
            // Once the menu has gone: under it, the answer was missed.
            try? await Task.sleep(for: .milliseconds(420))
            cheer += 1
        }
    }

    private func choices(_ offset: Int) -> [SteelChoice] {
        func choice(_ title: String, _ symbol: String, _ action: @escaping () -> Void) -> SteelChoice {
            SteelChoice(title: title, symbol: symbol, action: action)
        }
        let isAgreed = SteelWeekReading.ahead(sessions(offset)).isSubset(of: agreed)
        return (isAgreed ? [] : [choice(String(localized: "Oui, ça me va"), "checkmark", agree)]) + [
            choice(String(localized: "Je suis fatigué"), "moon.zzz") { offer.ask(.tired) },
            choice(String(localized: "Je manque de temps"), "stopwatch") { offer.ask(.short) },
            choice(String(localized: "J’ai mal quelque part"), "bandage") { open(.adapter(String(localized: "J'ai mal quelque part : "))) },
            choice(String(localized: "Je pars quelques jours"), "airplane") { open(.trips) },
            choice(String(localized: "Ajouter une séance"), "plus") { open(.newSession) },
            choice(String(localized: "Autre chose"), "ellipsis.bubble") { open(.adapter("")) },
        ]
    }

    /// The glass word at the end of a row.
    private func act(on session: SteelSession) {
        if let id = session.plannedId, offer.change(for: id) != nil {
            withAnimation(.smooth(duration: 0.4)) { offer.toggle(id) }
        } else if session.state == .missed {
            catchUp(session)
        }
    }

    /// The next free day of this week, wherever the session was missed; none left, the coach reworks the week.
    private func catchUp(_ session: SteelSession) {
        // A brick moves whole, which only the coach does.
        guard session.canMove, let day = SteelWeekReading.freeDay(for: sessions(0), today: today(0)) else {
            return open(.adapter(String(localized: "J’ai manqué \(session.name), comment la rattraper ?")))
        }
        move(session, to: plan.weekDays(forOffset: 0)[day])
    }

    private func move(_ session: SteelSession, to day: Int) {
        guard plan.weekDays.indices.contains(day) else { return }
        move(session, to: plan.weekDays[day])
    }

    private func move(_ session: SteelSession, to date: Date) {
        guard let item = item(session.plannedId) else { return }
        withAnimation(.spring(duration: 0.45, bounce: 0.2)) {
            let shown = editor.move(item, to: date)
            let name = date.formatted(.dateTime.weekday(.wide).locale(AppLanguage.locale))
            moved = Move(line: String(localized: "\(session.name) passe à \(name)."), session: shown, from: item.date)
        }
    }

    private func item(_ id: String?) -> V1PlannedSessionItem? {
        entries(plan.selectedOffset).lazy.compactMap { entry -> V1PlannedSessionItem? in
            switch entry {
            case .planned(let item), .missed(let item): item.id == id ? item : nil
            default: nil
            }
        }.first
    }
}

/// The month a week is chosen in, each day saying what it holds.
private struct SteelWeekMonth: View {
    let plan: PlanStore
    let close: () -> Void
    @State private var marks: [Date: SharpitCalendarMark] = [:]

    var body: some View {
        SteelMonth(
            initial: plan.weekStart, weeks: plan.weekCalendar, marks: marks,
            legend: [(.filled, String(localized: "Activité")), (.ring, String(localized: "Prévue")), (.muted, String(localized: "Manquée"))],
            pick: { day in
                close()
                plan.showWeek(containing: day)
            },
            goToToday: {
                close()
                plan.goToToday()
            }
        )
        .task {
            marks = await SharpitLastAnswer.recalled { await plan.calendarMarks() } ?? [:]
            marks = await SharpitLastAnswer.keeping { await plan.calendarMarks() }
        }
    }
}

/// One session of the week, every one the same size: a title that grew broke its line. What the coach would change stands beside what it was.
private struct SteelWeekRow: View {
    let session: SteelSession
    let when: String
    let change: SteelWeekOffer.Change?
    let open: () -> Void
    let act: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                Button(action: open) { content }.buttonStyle(.sharpitPressable).accessibilityElement(children: .combine)
                // A missed session has no length to show: what catches it up stands there.
                if isMissed, change == nil, let word { GlassWord(word, size: 15, action: act).fixedSize() }
            }
            if change != nil, let word { GlassWord(word, size: 15, action: act).padding(.leading, 56).padding(.top, SharpitSpacing.xs) }
        }
        .padding(.bottom, 14)
        .overlay(alignment: .bottom) { CliniqueDivider().padding(.leading, 56) }
    }

    private var isMissed: Bool { session.state == .missed }

    private var word: String? {
        if let change { return change.isKept ? String(localized: "Refuser") : String(localized: "Accepter") }
        return isMissed ? String(localized: "Rattraper") : nil
    }

    private var content: some View {
        HStack(alignment: .top, spacing: 12) {
            SteelSessionTile(session: session)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(when).font(SteelType.note).foregroundStyle(SharpitColor.slate)
                    if session.isKey, !isMissed {
                        Image(systemName: "key.fill").font(.system(size: 10, weight: .semibold)).rotationEffect(.degrees(-45)).foregroundStyle(SharpitColor.slate)
                            .accessibilityLabel("séance clé")
                    }
                }
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text(shownName).font(SteelType.font(17, weight: .semibold)).lineLimit(2).fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 8)
                    figures.layoutPriority(1)
                }
                if let line { Text(line).font(SteelType.note).foregroundStyle(SharpitColor.slate) }
                if session.state == .ahead, let shape = session.shape, change?.isKept != true {
                    SteelLine(shape: shape, height: 26).frame(maxWidth: lineWidth, alignment: .leading).padding(.top, SharpitSpacing.xs)
                }
            }
        }
        .multilineTextAlignment(.leading)
        .contentShape(.rect)
    }

    private var shownName: String { change.flatMap { $0.isKept ? $0.name : nil } ?? session.name }

    private var line: String? {
        if let change { return change.reason }
        return session.detail
    }

    @ViewBuilder
    private var figures: some View {
        let was = session.minutes.map(SteelWords.duration)
        if let change, change.isKept {
            if let was { Text(was).font(SteelType.note).strikethrough().opacity(0.66) }
            Text(change.minutes.map(SteelWords.duration) ?? String(localized: "repos")).font(SteelType.font(17, weight: .semibold)).tracking(-0.4)
        } else if let was, !isMissed {
            Text(was).font(SteelType.font(17, weight: .semibold)).tracking(-0.4)
        }
    }

    /// The longer the session, the longer its line.
    private var lineWidth: CGFloat { 298 * min(1, 0.32 + Double(session.minutes ?? 45) / 105 * 0.68) }
}

/// Words that flow over as many lines as the text size asks.
struct SteelWordFlow: Layout {
    var gap: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache _: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        let rows = arrange(subviews, width: width)
        return CGSize(width: proposal.width ?? rows.width, height: rows.height)
    }

    func placeSubviews(in bounds: CGRect, proposal _: ProposedViewSize, subviews: Subviews, cache _: inout ()) {
        for (view, frame) in zip(subviews, arrange(subviews, width: bounds.width).frames) {
            view.place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY), proposal: ProposedViewSize(frame.size))
        }
    }

    private func arrange(_ subviews: Subviews, width: CGFloat) -> (frames: [CGRect], width: CGFloat, height: CGFloat) {
        var rows: [[CGRect]] = [[]]
        var (x, y, rowHeight, widest) = (CGFloat.zero, CGFloat.zero, CGFloat.zero, CGFloat.zero)
        for view in subviews {
            let ideal = view.sizeThatFits(.unspecified)
            let size = ideal.width > width ? view.sizeThatFits(ProposedViewSize(width: width, height: nil)) : ideal
            if x > 0, x + size.width > width {
                (x, y, rowHeight) = (0, y + rowHeight + gap, 0)
                rows.append([])
            }
            rows[rows.count - 1].append(CGRect(origin: CGPoint(x: x, y: y), size: size))
            x += size.width + gap
            rowHeight = max(rowHeight, size.height)
            widest = max(widest, x - gap)
        }
        // Each word stands on the middle of its own line.
        let frames = rows.flatMap { row -> [CGRect] in
            let tallest = row.map(\.height).max() ?? 0
            return row.map { $0.offsetBy(dx: 0, dy: (tallest - $0.height) / 2) }
        }
        return (frames, widest, y + rowHeight)
    }
}
