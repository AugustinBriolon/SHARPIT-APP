import SwiftUI

struct SteelDayPage: View {
    let store: SteelDayStore
    let plan: PlanStore
    let recordings: SteelRecordings
    /// The athlete's own highest heart rate, once given.
    var topHeart: Double?
    let open: SteelOpener

    /// Where the finger holds the day; nil follows the clock.
    @State private var held = SteelHeld<Double>()
    @Environment(\.features) private var features
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(ProStore.self) private var pro: ProStore?

    var body: some View {
        TimelineView(.everyMinute) { timeline in
            page(now: timeline.date)
        }
    }

    private func page(now: Date) -> some View {
        ScrollView { column(shown, now: now) }
            .scrollsToTop(whenChanged: shown)
            .steelScroll()
            .refreshable {
                await store.load(force: true)
                // The watch can take a minute: the gesture ends on what the server has, and the page follows.
                open(.pulled)
            }
            .steelDays(shown, select: turn) { day in column(day, now: now) }
            // The hour held under the finger is a look ahead: coming back to the app is now again.
            .onDisappear {
                held.value = nil
                store.hasJustDecided = false
            }
            .task(id: shown) {
                // Unread, a day spent sick was said active.
                if !store.today.isToday { await store.status.loadDay(shown) }
                await readWeeks()
            }
            .navigationTitle("Jour")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) { SteelDayTitle(day: shown, marker: store.marker(.effort), select: turn) }
                ToolbarItemGroup(placement: .topBarLeading) {
                    if features.isOn(.journal) { Button("Mon journal", systemImage: "book.closed") { open(.journal) } }
                    Button("Mon état", systemImage: state.symbolName) { open(.status) }.accessibilityValue(state.label)
                }
                ToolbarItem(placement: .topBarTrailing) { AccountAvatarButton(size: 38) { open(.settings(nil)) } }
                    .sharedBackgroundVisibility(.hidden)
            }
            .steelPage()
    }

    private var shown: String { store.today.dayId }

    private var state: ActivityStatusId { store.status.status(on: store.today.isToday ? nil : shown) ?? .active }

    private func turn(to day: String) {
        guard let date = TrainingDayId.date(day) else { return }
        held.value = nil
        Task { await store.select(day: date) }
    }

    /// The weeks that hold the day and the ones beside it.
    private func readWeeks() async {
        for step in [0, -1, 1] {
            guard let date = Calendar.current.date(byAdding: .day, value: step, to: date(of: shown)) else { continue }
            await plan.load(offset: plan.offset(forWeekContaining: date))
        }
    }

    private func date(of day: String) -> Date { TrainingDayId.date(day) ?? .now }

    /// The page of a day: the one shown, or one beside it while a finger turns it.
    private func column(_ day: String, now: Date) -> some View {
        let sessions = sessions(on: date(of: day)), facts = store.facts(sessions: sessions, on: day)
        let clock: Double? = day == TrainingDayId.today() ? Self.hour(of: now) : nil
        let heat = heat(of: sessions, on: day, hours: facts.hours)
        return
            VStack(alignment: .leading, spacing: 0) {
            SteelSides(lift: 2) {
                // Redrawn alone under the finger.
                SteelDeferred {
                    let held = day == shown ? self.held.value : nil
                    let home = min(facts.hours.upperBound, max(facts.hours.lowerBound, clock ?? facts.hours.upperBound))
                    let hour = Binding(
                        get: { held.map { min(facts.hours.upperBound, max(facts.hours.lowerBound, $0)) } ?? home },
                        // Close to where it left from, the grip falls back into place.
                        set: { self.held.value = abs($0 - home) < 0.2 ? nil : $0 }
                    )
                    SteelDayRing(
                        facts: facts, hour: hour, heat: heat,
                        home: held == nil ? nil : clock == nil ? (home, String(localized: "Fin de journée"), "moon.stars") : (home, String(localized: "Maintenant"), "arrow.counterclockwise"),
                        isOver: clock.map { $0 >= facts.hours.upperBound } ?? facts.isPast, open: { open(.session($0.id)) }, comeBack: { withAnimation(SharpitMotion.gated(.smooth(duration: 0.6))) { self.held.value = nil } }
                    ) {
                        heart(facts: facts, hour: hour.wrappedValue, now: clock, done: held.flatMap { Self.done(heat, at: $0) }, isShown: day == shown)
                    }
                }
                .padding(.horizontal, -24)
                // Folds away under the bar as the day is read.
                .visualEffect { ring, proxy in
                    // Only once its words are leaving: on a short day the page rests half-way, still to be read.
                    let gone = min(1, max(0, (-proxy.frame(in: .scrollView).minY - 150) / 180))
                    return ring.scaleEffect(1 - 0.25 * gone, anchor: .bottom).opacity(1 - gone)
                }
                SteelGaugeRow(gauges: store.gauges(on: day).followed(features)) { kind in
                    open(.gauge(kind))
                }
                // In the corner the ring leaves empty: on a line of its own it pushed the session away.
                .overlay(alignment: .topTrailing) { SteelCredit(saysSource: true).dynamicTypeSize(...DynamicTypeSize.large).alignmentGuide(.top) { $0[.bottom] + SharpitSpacing.xs } }
                .padding(.top, SharpitSpacing.xs)
            } trailing: {
                below(facts: facts, day: day).padding(.top, SharpitSpacing.lg)
            }
                if sizeClass == .regular { week(around: date(of: day)).padding(.top, 44) }
            }
            .steelColumn(.wide)
            .padding(.top, 2)
            .padding(.bottom, 32)
    }

    /// Where the day stands in its week, on a screen with room for both; it is changed on Semaine.
    @ViewBuilder
    private func week(around date: Date) -> some View {
        let offset = plan.offset(forWeekContaining: date), days = plan.weekDays(forOffset: offset)
        if case .loaded(let entries) = plan.phase(forOffset: offset), case let sessions = SteelSessionReading.sessions(from: entries), !sessions.isEmpty {
            VStack(alignment: .leading, spacing: 18) {
                SteelHead(title: SteelWeekReading.title(from: plan.weekStart(forOffset: offset)))
                SteelWeekRail(sessions: sessions, days: days, today: offset < 0 ? 9 : offset > 0 ? -1 : SteelSessionReading.weekday(.now, .current), open: { open(.session($0.id)) })
            }
        }
    }

    /// The day's heart, each session done laid over it with its own recording.
    private func heat(of sessions: [SteelSession], on day: String, hours: ClosedRange<Double>) -> SteelDayHeat {
        let read = store.reads[day]
        return SteelDayHeat(
            beats: read?.beats ?? [], moves: read?.moves ?? [],
            bouts: sessions.filter { $0.state == .done }.compactMap { session in
                guard let start = session.hour, let minutes = session.minutes else { return nil }
                let beats = session.activityId.flatMap { recordings[$0]?.measures.first { $0.kind == .heart }?.values } ?? []
                return .init(start: start, hours: Double(minutes) / 60, beats: beats, effort: session.effort)
            },
            hours: hours, rest: read?.recovery?.today.restingHr ?? 55, top: topHeart ?? 188
        )
    }

    // MARK: - Pieces

    @ViewBuilder
    private func heart(facts: SteelDayFacts, hour: Double, now: Double?, done: String?, isShown: Bool) -> some View {
        switch store.today.phase {
        case .loading where isShown && !store.today.showsWholeDay:
            heartText(.init(small: "", lead: String(localized: "Je lis"), word: String(localized: "ta nuit"), why: nil, action: .openSleep), isLive: false)
        case .failed(let message) where isShown:
            VStack(spacing: 6) {
                SteelSentence(String(localized: "Je n’y arrive pas,"), size: 26)
                GlassWord(String(localized: "réessayer ?")) { Task { await store.load(force: true) } }
                Text(message).font(SteelType.note).foregroundStyle(SharpitColor.slate).multilineTextAlignment(.center)
            }
        case .unauthorized where isShown:
            heartText(.init(small: "", lead: String(localized: "Ta session"), word: String(localized: "a expiré."), why: nil, action: .openSources), isLive: false)
        default:
            let sentence = SteelDayReading.sentence(for: facts, at: hour, now: now)
            heartText(sentence, done: sentence.symbol == nil ? done : nil, isLive: true)
                .id("\(sentence.lead)\(sentence.word)")
                .transition(.blurReplace)
                .animation(SharpitMotion.gated(.smooth(duration: 0.28)), value: "\(sentence.lead)\(sentence.word)")
        }
    }

    private func heartText(_ sentence: SteelDaySentence, done: String? = nil, isLive: Bool) -> some View {
        VStack(spacing: 0) {
            if let symbol = sentence.symbol {
                Image(systemName: symbol).font(.system(size: 22, weight: .medium)).foregroundStyle((sentence.canUndo ? SteelInk.moss : .sky).color).padding(.bottom, 6).accessibilityHidden(true)
            }
            if sentence.isAsked { SteelKnot(size: 30, isStill: true).padding(.bottom, 2) }
            Text([sentence.small.isEmpty ? nil : sentence.small, done].compactMap(\.self).joined(separator: ", ")).font(SteelType.font(14, relativeTo: .subheadline)).foregroundStyle(SharpitColor.slate).contentTransition(.numericText())
            SteelSentence(sentence.lead, size: 26).lineLimit(2).minimumScaleFactor(0.6).padding(.top, 5)
            if isLive {
                GlassWord(sentence.word, size: 26) { act(on: sentence.action) }.padding(.top, 1)
            } else {
                SteelSentence(sentence.word, size: 26)
            }
            if let why = sentence.why {
                Text(why).font(SteelType.label).foregroundStyle(SharpitColor.foreground).lineLimit(2).minimumScaleFactor(0.85).frame(maxWidth: 212).padding(.top, 9) // clear of the hours at this height
            }
            if sentence.canUndo {
                GlassWord(String(localized: "Annuler"), size: 14) { Task { if await store.settle(.undo) { open(.planChanged) } } }.padding(.top, SharpitSpacing.xxs)
            }
        }
        .multilineTextAlignment(.center)
        .dynamicTypeSize(...DynamicTypeSize.xxLarge) // the ring's heart is a fixed 252 pt
    }

    @ViewBuilder
    private func below(facts: SteelDayFacts, day: String) -> some View {
        VStack(alignment: .leading, spacing: 34) {
            // One question at a time: how the morning is, then what the plan asks.
            if day == TrainingDayId.today(), !facts.isWaitingForData {
                if store.hasFeeling == false { feeling } else if !SteelPlanNews.isEmpty(store.fold) { SteelPlanNews(fold: store.fold, open: open) }
            }
            if facts.status != .active {
                Text("Tes séances attendent. Tu reprends en changeant ton état.").font(SteelType.label).foregroundStyle(SharpitColor.slate)
            } else {
                // This day's own, and no other: what comes tomorrow is on Semaine.
                ForEach(facts.sessions) { session in done(session, decided: facts.decided.flatMap { $0.sessionId == session.plannedId && $0.isAccepted == true ? $0 : nil }).steelRises() }
            }
            if let read = store.reads[day] {
                let signals = read.effort?.composition.signals
                SteelBatteryPart(battery: read.battery, figures: .day(steps: signals?.steps, stress: signals?.stress))
                    .steelRises()
            }
        }
    }

    /// Once it is done, its map; without a recording, its two lines alone.
    @ViewBuilder
    private func done(_ session: SteelSession, decided: V1TodayMorningProposal?) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            SteelSessionLine(session: session, when: session.state == .ahead ? session.hour.map(SteelWords.clock) : nil, decided: session.state == .ahead ? decided : nil) { open(.session(session.id)) }
            if session.state == .done, let activity = session.activityId, let recording = recordings[activity], recording.hasRoute {
                let shown = recording.measures.first { $0.kind == recording.opening }
                Button { open(.session(session.id)) } label: {
                    SteelRoutePlate(
                        ground: SteelGrounds.shared.ground(of: activity, for: .plate), morph: SteelMorph(from: nil, to: shown), grown: 0, blend: 1,
                        label: String(localized: "Ton parcours, \(recording.detail.distanceM.map(SteelMeasureWords.kilometres) ?? "")")
                    )
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .task { await SteelGrounds.shared.cut(activity, route: recording.route, for: .plate) }
            }
        }
        .task { if session.state == .done, let id = session.activityId { await recordings.read(id) } }
    }

    /// What gave the hour under the finger its colour: « 84 battements », else « 1 240 pas ». The pulse first:
    /// the iPhone only counts the steps it was carried for.
    private static func done(_ heat: SteelDayHeat, at hour: Double) -> String? {
        if let bpm = heat.bpm(at: hour) { return String(localized: "\(bpm) battements") }
        return heat.steps(around: hour).map { String(localized: "\($0.formatted(.number.locale(AppLanguage.locale))) pas") }
    }

    private var feeling: some View {
        SteelWordFlow {
            SteelSentence(String(localized: "Tu te sens"), size: 26)
            GlassWord(SteelWords.feeling) { open(.morning(nil)) }
        }
    }

    // MARK: - Reading

    private func sessions(on day: Date) -> [SteelSession] {
        guard case .loaded(let entries) = plan.phase(forOffset: plan.offset(forWeekContaining: day)) else { return [] }
        return SteelSessionReading.sessions(from: plan.entries(on: day, from: entries))
    }

    private var sessions: [SteelSession] { sessions(on: date(of: shown)) }

    private func act(on action: SteelDaySentence.Action) {
        switch action {
        case .answerProposal: open(.decision)
        case .openSession(let id): open(.session(id))
        // The coach rewrites the days ahead with Pro; else the session itself, changed by hand.
        case .ease(let id): open(pro?.isPro == true ? .adapter(String(localized: "Je suis fatigué")) : .session(id))
        case .openWeek: open(store.today.isToday ? .week : .plan(date(of: shown)))
        case .openSleep: open(.gauge(.sleep))
        case .openFood: open(.gauge(.fuel))
        case .openSources: open(.sources)
        case .openRace: open(.race)
        case .openStatus: open(.status)
        }
    }

    private static func hour(of date: Date) -> Double {
        let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
        return Double(parts.hour ?? 0) + Double(parts.minute ?? 0) / 60
    }
}

/// A session said in two lines and drawn in one.
struct SteelSessionLine: View {
    let session: SteelSession
    let when: String?
    /// The change of the morning it carries: what it was stays beside what it is.
    var decided: V1TodayMorningProposal?
    let open: () -> Void

    var body: some View {
        Button(action: open) {
            HStack(alignment: .top, spacing: 12) {
                SteelSessionTile(session: session)
                VStack(alignment: .leading, spacing: 2) {
                    if let when { Text(when).font(SteelType.note).foregroundStyle(SharpitColor.slate) }
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Text(session.name).font(SteelType.font(19, weight: .semibold))
                        Spacer(minLength: 8)
                        if let minutes = session.minutes {
                            HStack(alignment: .firstTextBaseline, spacing: 7) {
                                if let was = decided?.from.durationMin, was != minutes { Text("\(was)").strikethrough().font(SteelType.label).foregroundStyle(SharpitColor.slate).accessibilityHidden(true) }
                                Text(SteelWords.duration(minutes)).font(SteelType.font(19, weight: .semibold))
                            }
                            .layoutPriority(1)
                        }
                    }
                    if let line = decided.map({ $0.direction == .down ? String(localized: "Allégée avec ton coach") : String(localized: "Renforcée avec ton coach") }) ?? session.detail { Text(line).font(SteelType.note).foregroundStyle(SharpitColor.slate) }
                    if session.state == .ahead, let shape = session.shape { SteelLine(shape: shape).padding(.top, SharpitSpacing.xs) }
                }
                .frame(minHeight: 44, alignment: .leading)
            }
            .multilineTextAlignment(.leading)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
    }
}

extension View {
    /// A page scrolls under the system's glass, at both ends.
    func steelScroll() -> some View {
        scrollIndicators(.hidden).scrollEdgeEffectStyle(.soft, for: .all)
    }
}
