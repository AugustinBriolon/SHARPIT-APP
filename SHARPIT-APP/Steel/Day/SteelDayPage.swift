import SwiftUI

struct SteelDayPage: View {
    let store: SteelDayStore
    let plan: PlanStore
    let recordings: SteelRecordings
    /// The athlete's own highest heart rate, once given.
    var topHeart: Double?
    let open: SteelOpener

    /// Where the finger holds the day; nil follows the clock.
    @State private var heldHour: Double?
    @State private var isAnswering = false
    @Environment(\.features) private var features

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
            .onDisappear { heldHour = nil }
            .task(id: shown) { await readWeeks() }
            .navigationTitle("Jour")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) { SteelDayTitle(day: shown, marker: store.marker(.effort), select: turn) }
                ToolbarItem(placement: .topBarLeading) { SteelMore(choices: ways) }
                ToolbarItem(placement: .topBarTrailing) { AccountAvatarButton(size: 38) { open(.settings(nil)) } }
                    .sharedBackgroundVisibility(.hidden)
            }
            .steelPage()
            .steelSheet(isPresented: $isAnswering) {
                if let proposal = store.fold?.morningProposal {
                    SteelProposalPage(proposal: proposal, name: proposedName(proposal), answer: answer)
                }
            }
    }

    private var shown: String { store.today.dayId }

    /// What can be said of the day, whatever its sentence asks.
    private var ways: [SteelChoice] {
        let state = store.status.status(on: store.today.isToday ? nil : shown) ?? .active
        return (store.today.isToday ? [] : [SteelChoice(title: String(localized: "Revenir à aujourd’hui"), symbol: "arrow.uturn.forward") { turn(to: TrainingDayId.today()) }])
            + (features.isOn(.journal) ? [SteelChoice(title: String(localized: "Mon journal"), symbol: "book.closed") { open(.journal) }] : [])
            + (store.today.isToday ? [SteelChoice(title: String(localized: "Comment je me sens"), symbol: "face.smiling") { open(.morning) }] : [])
            + [SteelChoice(title: String(localized: "Mon état"), effect: state.label, symbol: state.symbolName) { open(.status) }]
    }

    private func turn(to day: String) {
        guard let date = TrainingDayId.date(day) else { return }
        heldHour = nil
        Task { await store.select(day: date) }
    }

    /// The weeks that hold the day, the ones beside it and what comes next.
    private func readWeeks() async {
        for step in [0, -1, 1, 7] {
            guard let date = Calendar.current.date(byAdding: .day, value: step, to: date(of: shown)) else { continue }
            await plan.load(offset: plan.offset(forWeekContaining: date))
        }
    }

    private func date(of day: String) -> Date { TrainingDayId.date(day) ?? .now }

    /// The page of a day: the one shown, or one beside it while a finger turns it.
    private func column(_ day: String, now: Date) -> some View {
        let sessions = sessions(on: date(of: day)), facts = store.facts(sessions: sessions, on: day)
        let clock: Double? = day == TrainingDayId.today() ? Self.hour(of: now) : nil
        let held = day == shown ? heldHour : nil
        let home = min(facts.hours.upperBound, max(facts.hours.lowerBound, clock ?? facts.hours.upperBound))
        let hour = Binding(
            get: { held.map { min(facts.hours.upperBound, max(facts.hours.lowerBound, $0)) } ?? home },
            // Close to where it left from, the grip falls back into place.
            set: { heldHour = abs($0 - home) < 0.2 ? nil : $0 }
        )
        let heat = heat(of: sessions, on: day, hours: facts.hours)
        return
            VStack(alignment: .leading, spacing: 0) {
                SteelDayRing(
                    facts: facts, hour: hour, heat: heat,
                    home: held == nil ? nil : clock == nil ? (home, String(localized: "Fin de journée"), "moon.stars") : (home, String(localized: "Maintenant"), "arrow.counterclockwise"),
                    open: { open(.session($0.id)) }, comeBack: { withAnimation(SharpitMotion.gated(.smooth(duration: 0.6))) { heldHour = nil } }
                ) {
                    heart(facts: facts, hour: hour.wrappedValue, now: clock, bpm: held.flatMap(heat.bpm(at:)), isShown: day == shown)
                }
                .padding(.horizontal, -24)
                // Folds away under the bar as the day is read.
                .visualEffect { ring, proxy in
                    // Only once its words are leaving: on a short day the page rests half-way, still to be read.
                    let gone = min(1, max(0, (-proxy.frame(in: .scrollView).minY - 150) / 180))
                    return ring.scaleEffect(1 - 0.25 * gone, anchor: .bottom).opacity(1 - gone)
                }
                SteelGaugeRow(gauges: store.gauges(on: day).followed(features)) { open(.gauge($0)) }.padding(.top, 6)
                below(facts: facts, day: day).padding(.top, 34)
            }
            .steelColumn()
            .padding(.top, 2)
            .padding(.bottom, 32)
    }

    /// The day's heart, each session done laid over it with its own recording.
    private func heat(of sessions: [SteelSession], on day: String, hours: ClosedRange<Double>) -> SteelDayHeat {
        let read = store.reads[day]
        return SteelDayHeat(
            beats: read?.beats ?? [],
            bouts: sessions.filter { $0.state == .done }.compactMap { session in
                guard let start = session.hour, let minutes = session.minutes else { return nil }
                let beats = session.activityId.flatMap { recordings.known[$0]?.measures.first { $0.kind == .heart }?.values } ?? []
                return .init(start: start, hours: Double(minutes) / 60, beats: beats, effort: session.effort)
            },
            hours: hours, rest: read?.recovery?.today.restingHr ?? 55, top: topHeart ?? 188
        )
    }

    // MARK: - Pieces

    @ViewBuilder
    private func heart(facts: SteelDayFacts, hour: Double, now: Double?, bpm: Int?, isShown: Bool) -> some View {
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
            heartText(sentence, bpm: sentence.symbol == nil ? bpm : nil, isLive: true)
                .id("\(sentence.lead)\(sentence.word)")
                .transition(.blurReplace)
                .animation(SharpitMotion.gated(.smooth(duration: 0.28)), value: "\(sentence.lead)\(sentence.word)")
        }
    }

    private func heartText(_ sentence: SteelDaySentence, bpm: Int? = nil, isLive: Bool) -> some View {
        VStack(spacing: 0) {
            if let symbol = sentence.symbol {
                Image(systemName: symbol).font(.system(size: 22, weight: .medium)).foregroundStyle(SteelInk.sky.color).padding(.bottom, 6).accessibilityHidden(true)
            }
            Text(bpm.map { String(localized: "\(sentence.small), \($0) battements") } ?? sentence.small).font(SteelType.font(13, relativeTo: .subheadline)).foregroundStyle(SharpitColor.slate).contentTransition(.numericText())
            SteelSentence(sentence.lead, size: 30).lineLimit(2).minimumScaleFactor(0.6).padding(.top, 5)
            if isLive {
                GlassWord(sentence.word, size: 30) { act(on: sentence.action) }.padding(.top, 1)
            } else {
                SteelSentence(sentence.word, size: 30)
            }
            if let why = sentence.why {
                Text(why).font(SteelType.note).foregroundStyle(SharpitColor.slate).lineLimit(2).minimumScaleFactor(0.85).padding(.top, 9)
            }
        }
        .multilineTextAlignment(.center)
        .dynamicTypeSize(...DynamicTypeSize.xxLarge) // the ring's heart is a fixed 252 pt
    }

    @ViewBuilder
    private func below(facts: SteelDayFacts, day: String) -> some View {
        VStack(alignment: .leading, spacing: 34) {
            if day == TrainingDayId.today(), store.hasFeeling == false, !facts.isWaitingForData { feeling }
            if facts.status != .active {
                Text("Tes séances attendent. Tu reprends en changeant ton état.").font(SteelType.label).foregroundStyle(SharpitColor.slate)
            } else {
                ForEach(facts.sessions.filter { $0.state != .ahead || $0.hour == nil }) { session in
                    done(session).steelRises()
                }
                if day == TrainingDayId.today(), let next = nextSession(after: day) {
                    SteelSessionLine(session: next.session, when: next.when) { open(.session(next.session.id)) }.steelRises()
                }
            }
        }
    }

    /// Once it is done, its engraved map and its line; without a recording, its two lines alone.
    @ViewBuilder
    private func done(_ session: SteelSession) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            SteelSessionLine(session: session, when: nil) { open(.session(session.id)) }
            if session.state == .done, let activity = session.activityId, let recording = recordings.known[activity], recording.hasRoute {
                let shown = recording.measures.first { $0.kind == recording.opening }
                Button { open(.session(session.id)) } label: {
                    VStack(spacing: 0) {
                        SteelRoutePlate(
                            ground: SteelGrounds.shared.ground(of: activity, for: .plate), morph: SteelMorph(from: nil, to: shown), grown: 0, blend: 1,
                            label: String(localized: "Ton parcours, \(recording.detail.distanceM.map(SteelMeasureWords.kilometres) ?? "")")
                        )
                        SteelTrace(morph: SteelMorph(from: nil, to: shown), grown: 0, blend: 1, share: 1, presence: 0)
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .task { await SteelGrounds.shared.cut(activity, route: recording.route, for: .plate) }
            }
        }
        .task { if session.state == .done, let id = session.activityId { await recordings.read(id) } }
    }

    private var feeling: some View {
        SteelWordFlow {
            SteelSentence(String(localized: "Tu te sens"), size: 26)
            GlassFaces(name: String(localized: "Ton ressenti"), text: String(localized: "comment ?"), faces: .feelings, chosen: nil) { place in
                store.answer(SessionFeeling.allCases[place]) { open(.feelingSaved) }
            }
            GlassWord(String(localized: "Tout dire"), size: 17) { open(.morning) }
        }
    }

    // MARK: - Reading

    private func sessions(on day: Date) -> [SteelSession] {
        guard case .loaded(let entries) = plan.phase(forOffset: plan.offset(forWeekContaining: day)) else { return [] }
        return SteelSessionReading.sessions(from: plan.entries(on: day, from: entries))
    }

    private var sessions: [SteelSession] { sessions(on: date(of: shown)) }

    /// The first session of the days after this one, two weeks ahead at most.
    private func nextSession(after day: String) -> (session: SteelSession, when: String)? {
        for step in 1...13 {
            guard let date = Calendar.current.date(byAdding: .day, value: step, to: self.date(of: day)) else { continue }
            guard let session = sessions(on: date).first(where: { $0.state == .ahead }) else { continue }
            let name = step == 1 && day == TrainingDayId.today()
                ? String(localized: "Demain")
                : date.formatted(.dateTime.weekday(.wide).day().locale(AppLanguage.locale)).capitalizedFirst
            return (session, [name, session.hour.map(SteelWords.clock)].compactMap(\.self).joined(separator: ", "))
        }
        return nil
    }

    private func proposedName(_ proposal: V1TodayMorningProposal) -> String {
        sessions.first { $0.plannedId == proposal.sessionId }.map { [$0.name, $0.hour.map(SteelWords.clock)].compactMap(\.self).joined(separator: ", ") }
            ?? String(localized: "Aujourd’hui")
    }

    private func answer(_ accept: Bool) {
        Task { if await store.today.respondToMorningProposal(accept: accept) { open(.planChanged) } }
    }

    private func act(on action: SteelDaySentence.Action) {
        switch action {
        case .answerProposal: isAnswering = true
        case .openSession(let id): open(.session(id))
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
    let open: () -> Void

    var body: some View {
        Button(action: open) {
            HStack(alignment: .top, spacing: 12) {
                CliniqueSportTile(symbol: session.sport.symbolName, isDimmed: session.state == .missed, sport: session.sport)
                VStack(alignment: .leading, spacing: 2) {
                    if let when { Text(when).font(SteelType.note).foregroundStyle(SharpitColor.slate) }
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Text(session.name).font(SteelType.font(18, weight: .semibold))
                        Spacer(minLength: 8)
                        if let minutes = session.minutes { Text(SteelWords.duration(minutes)).font(SteelType.font(18, weight: .semibold)).layoutPriority(1) }
                    }
                    if let detail = session.detail { Text(detail).font(SteelType.note).foregroundStyle(SharpitColor.slate) }
                    if let shape = session.shape { SteelLine(shape: shape).padding(.top, 8) }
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

    /// One column at the design's own width, centred on an iPad.
    func steelColumn() -> some View {
        frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 24)
            .frame(maxWidth: 440)
            .frame(maxWidth: .infinity)
    }
}
