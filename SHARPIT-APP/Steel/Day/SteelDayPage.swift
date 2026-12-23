import SwiftUI

struct SteelDayPage: View {
    let store: SteelDayStore
    let plan: PlanStore
    let fold: SteelFold
    let recordings: SteelRecordings
    let open: SteelOpener

    /// Where the finger holds the day; nil follows the clock.
    @State private var heldHour: Double?
    @State private var isAnswering = false
    @Namespace private var doors
    @State private var isFeelingOpen = false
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
                date
                SteelDayRing(facts: facts, hour: hour, fold: fold, open: { open(.session($0.id)) }) {
                    heart(facts: facts, hour: hour.wrappedValue)
                }
                .padding(.horizontal, -24)
                SteelGaugeRow(gauges: store.gauges) { open(.gauge($0)) }.padding(.top, 6)
                below(facts: facts, hour: hour.wrappedValue).padding(.top, 34)
            }
            .steelColumn()
            .padding(.top, 10)
            .padding(.bottom, 110)
        }
        .steelScroll()
        .refreshable { await store.load(force: true) }
        // The hour held under the finger is a look ahead: coming back to the app is now again.
        .onChange(of: fold.side) { heldHour = nil }
        .sheet(isPresented: $isPickingDay) { calendar }
        .fullScreenCover(isPresented: $isAnswering) {
            if let proposal = store.fold?.morningProposal {
                SteelProposalPage(proposal: proposal, name: proposedName(proposal), answer: answer).navigationTransition(.zoom(sourceID: "proposal", in: doors))
            }
        }
    }

    // MARK: - Pieces

    private var date: some View {
        Button { isPickingDay = true } label: {
            Text(TrainingDayId.displayName(store.today.dayId)).font(SteelType.note).opacity(0.76).frame(minHeight: 28).contentShape(.rect)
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
                Text(message).font(SteelType.note).opacity(0.8).multilineTextAlignment(.center)
            }
        case .unauthorized:
            heartText(.init(small: "", lead: String(localized: "Ta session"), word: String(localized: "a expiré."), why: nil, action: .openSources), isLive: false)
        default:
            let sentence = SteelDayReading.sentence(for: facts, at: hour)
            heartText(sentence, isLive: true)
                .matchedTransitionSource(id: "proposal", in: doors)
                .animation(.easeOut(duration: 0.2), value: "\(sentence.lead)\(sentence.word)")
        }
    }

    private func heartText(_ sentence: SteelDaySentence, isLive: Bool) -> some View {
        VStack(spacing: 0) {
            Text(sentence.small).font(SteelType.font(14, relativeTo: .subheadline)).opacity(0.76).contentTransition(.numericText())
            SteelSentence(sentence.lead, size: 30).lineLimit(2).minimumScaleFactor(0.6)
                .steelHome(.name, of: sentence.sessionId, in: .day, size: 30).padding(.top, 5)
            if isLive {
                GlassWord(sentence.word, size: 30) { act(on: sentence.action) }
                    .steelHome(.length, of: sentence.sessionId, in: .day, size: 30).padding(.top, 1)
            } else {
                SteelSentence(sentence.word, size: 30)
            }
            if let why = sentence.why {
                Text(why).font(SteelType.note).opacity(0.8).lineLimit(2).minimumScaleFactor(0.85).padding(.top, 9)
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
                Text("Tes séances attendent. Tu reprends en changeant ton état.").font(SteelType.label).opacity(0.82)
            } else {
                ForEach(facts.sessions.filter { $0.state != .ahead || $0.hour == nil }) { session in
                    done(session)
                }
                if let next = nextSession {
                    SteelSessionLine(session: next.session, when: next.when) { open(.session(next.session.id)) }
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
                        .steelHome(.map, of: session.id, in: .day)
                        SteelTrace(morph: SteelMorph(from: nil, to: shown), grown: 0, blend: 1, share: 1, presence: 0)
                            .steelHome(.line, of: session.id, in: .day)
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
            GlassWord(String(localized: "comment ?")) { withAnimation(.snappy) { isFeelingOpen.toggle() } }
        }
        .steelChoices(
            SessionFeeling.allCases.reversed().map { feeling in
                SteelChoice(title: feeling.storedValue) {
                    withAnimation(.snappy) { isFeelingOpen = false }
                    store.answer(feeling) { open(.feelingSaved) }
                }
            },
            isOpen: $isFeelingOpen, width: 230, from: 0.6, opensUp: true
        )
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

    /// Today's own balls stand on the ring: they leave from there.
    private var isInRing: Bool { when == nil && session.hour != nil }

    var body: some View {
        Button(action: open) {
            VStack(alignment: .leading, spacing: 1) {
                if let when { Text(when).font(SteelType.note).opacity(0.76).steelHome(.when, of: session.id, in: .day, size: 15) }
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    SteelEngraving(mark: .symbol(session.sport.steelSymbol), ink: session.sport.steelInk, isLit: session.state != .missed, size: 24)
                        .steelHome(.ball, of: isInRing ? "" : session.id, in: .day, size: 24)
                        .alignmentGuide(.firstTextBaseline) { $0[.bottom] - 5 }
                    Text(session.name).font(SteelType.font(24, relativeTo: .title3)).tracking(-0.9)
                        .steelHome(.name, of: session.id, in: .day, size: 24)
                    Spacer(minLength: 8)
                    if let minutes = session.minutes {
                        Text(SteelWords.duration(minutes)).font(SteelType.font(24, relativeTo: .title3)).tracking(-0.9).layoutPriority(1)
                            .steelHome(.length, of: session.id, in: .day, size: 24)
                    }
                }
                if let detail = session.detail { Text(detail).font(SteelType.note).opacity(0.76) }
                if let shape = session.shape { SteelLine(shape: shape).steelHome(.line, of: session.id, in: .day).padding(.top, 8) }
            }
            .multilineTextAlignment(.leading)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
    }
}

extension View {
    /// A page scrolls under the bar and fades out before it.
    func steelScroll() -> some View {
        scrollIndicators(.hidden)
            .scrollClipDisabled()
            .mask {
                VStack(spacing: 0) {
                    Color.black
                    LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom).frame(height: 40)
                    Color.clear.frame(height: 66)
                }
                .ignoresSafeArea(edges: .top)
            }
    }

    /// One column at the design's own width, centred on an iPad.
    func steelColumn() -> some View {
        frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 24)
            .frame(maxWidth: 440)
            .frame(maxWidth: .infinity)
    }
}
