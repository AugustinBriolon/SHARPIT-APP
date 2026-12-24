import SwiftUI

struct SteelDayPage: View {
    let store: SteelDayStore
    let plan: PlanStore
    let recordings: SteelRecordings
    let open: SteelOpener

    /// Where the finger holds the day; nil follows the clock.
    @State private var heldHour: Double?
    @State private var isAnswering = false
    @Environment(\.features) private var features
    @State private var isPickingDay = false

    var body: some View {
        TimelineView(.everyMinute) { timeline in
            page(now: timeline.date)
        }
    }

    private func page(now: Date) -> some View {
        let facts = store.facts(sessions: sessions)
        let clock = Self.hour(of: now)
        let hour = Binding(
            get: { min(facts.hours.upperBound, max(facts.hours.lowerBound, heldHour ?? (store.today.isToday ? clock : 24))) },
            set: { heldHour = $0 }
        )
        return ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                SteelDayRing(facts: facts, hour: hour, open: { open(.session($0.id)) }) {
                    heart(facts: facts, hour: hour.wrappedValue)
                }
                .padding(.horizontal, -24)
                // Folds away under the bar as the day is read.
                .visualEffect { ring, proxy in
                    // Only once its words are leaving: on a short day the page rests half-way, still to be read.
                    let gone = min(1, max(0, (-proxy.frame(in: .scrollView).minY - 150) / 180))
                    return ring.scaleEffect(1 - 0.25 * gone, anchor: .bottom).opacity(1 - gone)
                }
                SteelGaugeRow(gauges: store.gauges.followed(features)) { open(.gauge($0)) }.padding(.top, 6)
                below(facts: facts, hour: hour.wrappedValue).padding(.top, 34)
            }
            .steelColumn()
            .padding(.top, 2)
            .padding(.bottom, 32)
        }
        .steelScroll()
        .refreshable { await store.load(force: true) }
        // The hour held under the finger is a look ahead: coming back to the app is now again.
        .onDisappear { heldHour = nil }
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) { date }
            ToolbarItem(placement: .topBarTrailing) { Button("Toi et les réglages", systemImage: "person") { open(.settings(nil)) } }
        }
        .steelPage()
        .sheet(isPresented: $isPickingDay) { calendar }
        .steelSheet(isPresented: $isAnswering) {
            if let proposal = store.fold?.morningProposal {
                SteelProposalPage(proposal: proposal, name: proposedName(proposal), answer: answer)
            }
        }
    }

    // MARK: - Pieces

    private var date: some View {
        Button { isPickingDay = true } label: {
            HStack(spacing: 5) {
                Text(TrainingDayId.displayName(store.today.dayId)).font(SteelType.font(15, weight: .semibold))
                Image(systemName: "chevron.down").font(.system(size: 11, weight: .semibold)).foregroundStyle(SharpitColor.slate)
            }
            .frame(minHeight: 44).contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(.isHeader)
        .accessibilityHint("Choisir un autre jour")
    }

    @ViewBuilder
    private func heart(facts: SteelDayFacts, hour: Double) -> some View {
        switch store.today.phase {
        case .loading where !store.today.showsWholeDay:
            heartText(.init(small: "", lead: String(localized: "Je lis"), word: String(localized: "ta nuit"), why: nil, action: .openSleep), isLive: false)
        case .failed(let message):
            VStack(spacing: 6) {
                SteelSentence(String(localized: "Je n’y arrive pas,"), size: 26)
                GlassWord(String(localized: "réessayer ?")) { Task { await store.load(force: true) } }
                Text(message).font(SteelType.note).foregroundStyle(SharpitColor.slate).multilineTextAlignment(.center)
            }
        case .unauthorized:
            heartText(.init(small: "", lead: String(localized: "Ta session"), word: String(localized: "a expiré."), why: nil, action: .openSources), isLive: false)
        default:
            let sentence = SteelDayReading.sentence(for: facts, at: hour)
            heartText(sentence, isLive: true)
                .id("\(sentence.lead)\(sentence.word)")
                .transition(.blurReplace)
                .animation(SharpitMotion.gated(.smooth(duration: 0.28)), value: "\(sentence.lead)\(sentence.word)")
        }
    }

    private func heartText(_ sentence: SteelDaySentence, isLive: Bool) -> some View {
        VStack(spacing: 0) {
            Text(sentence.small).font(SteelType.font(13, relativeTo: .subheadline)).foregroundStyle(SharpitColor.slate).contentTransition(.numericText())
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
    private func below(facts: SteelDayFacts, hour: Double) -> some View {
        VStack(alignment: .leading, spacing: 34) {
            if store.today.isToday, store.hasFeeling == false, !facts.isWaitingForData { feeling }
            if facts.status != .active {
                Text("Tes séances attendent. Tu reprends en changeant ton état.").font(SteelType.label).foregroundStyle(SharpitColor.slate)
            } else {
                ForEach(facts.sessions.filter { $0.state != .ahead || $0.hour == nil }) { session in
                    done(session).steelRises()
                }
                if let next = nextSession {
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
            GlassMenu(String(localized: "comment ?"), choices: SessionFeeling.allCases.reversed().map { feeling in
                SteelChoice(title: feeling.storedValue) { store.answer(feeling) { open(.feelingSaved) } }
            } + [SteelChoice(title: String(localized: "Tout dire"), symbol: "text.bubble") { open(.morning) }])
        }
    }

    private var calendar: some View {
        let weeks = SharpitWeeks(offsets: SharpitWeeks.history)
        func pick(_ day: Date) {
            isPickingDay = false
            heldHour = nil
            Task { await store.select(day: day) }
        }
        return SharpitCalendarSheet(
            title: String(localized: "Jour"), initial: TrainingDayId.date(store.today.dayId) ?? .now, weeks: weeks,
            range: weeks.selectableDates.lowerBound...Date.now, onPick: pick, onToday: { pick(.now) }
        )
    }

    // MARK: - Reading

    private var day: Date { TrainingDayId.date(store.today.dayId) ?? .now }

    private func sessions(on day: Date) -> [SteelSession] {
        guard case .loaded(let entries) = plan.phase(forOffset: plan.offset(forWeekContaining: day)) else { return [] }
        return SteelSessionReading.sessions(from: plan.entries(on: day, from: entries))
    }

    private var sessions: [SteelSession] { sessions(on: day) }

    /// The first session of the days after this one, two weeks ahead at most.
    private var nextSession: (session: SteelSession, when: String)? {
        for step in 1...13 {
            guard let date = Calendar.current.date(byAdding: .day, value: step, to: day) else { continue }
            guard let session = sessions(on: date).first(where: { $0.state == .ahead }) else { continue }
            let name = step == 1 && store.today.isToday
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
        case .openWeek: open(.week)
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
