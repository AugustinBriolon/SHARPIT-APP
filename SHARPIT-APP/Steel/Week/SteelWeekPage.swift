import SwiftUI

struct SteelWeekPage: View {
    let plan: PlanStore
    let weeks: SteelWeeksStore
    let editor: PlanEditor
    let offer: SteelWeekOffer
    let trips: [CoachMemoryEntry]
    let open: SteelOpener

    @State private var chosenDay: Int?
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
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                sentence.padding(.top, 8)
                if let moved { undoLine(moved) }
                SteelWeekRail(
                    sessions: sessions, days: plan.weekDays, today: today, cheer: cheer, chosenDay: $chosenDay, move: move
                )
                .padding(.top, 20)
                if let trip { SteelTripLine(days: trip.days, today: today, label: trip.label) { open(.trips) } }
                rows.padding(.top, trip == nil ? 28 : 16)
                SteelWeekColumns(totals: weeks.totals, shown: plan.selectedOffset, weekStart: plan.weekStart(forOffset:), choose: show)
                    .padding(.top, 36)
            }
            .steelColumn()
            .padding(.top, 2)
            .padding(.bottom, 32)
        }
        .steelScroll()
        .refreshable { open(.planChanged) }
        .safeAreaBar(edge: .bottom, spacing: 0) { if offer.isWaiting { answer } }
        .animation(.smooth(duration: 0.35), value: offer.isWaiting)
        .steelBar(SteelWeekReading.title(from: plan.weekStart))
        .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Ajouter une séance", systemImage: "plus") { open(.newSession) } } }
        .steelPage()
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

    private var sentence: some View {
        let reading = shownSentence
        return SteelWordFlow {
            SteelSentence(reading.lead, size: 26)
            if let word = reading.word {
                if reading.ask == .isItRight { GlassMenu(word, choices: choices) } else { GlassWord(word) { press(reading.ask) } }
            }
        }
    }

    private var shownSentence: SteelWeekSentence {
        if let lead = offer.lead { return .init(lead: lead, word: offer.word, ask: nil) }
        switch plan.phase {
        case .loading: return .init(lead: String(localized: "Je lis ta semaine"))
        case .error: return .init(lead: String(localized: "Je n’y arrive pas,"), word: String(localized: "réessayer ?"), ask: nil)
        case .unauthorized: return .init(lead: String(localized: "Ta session a expiré."))
        case .loaded: return SteelWeekReading.sentence(for: sessions, offset: plan.selectedOffset, agreed: agreed)
        }
    }

    private func undoLine(_ move: Move) -> some View {
        HStack(spacing: 6) {
            Text(move.line).font(SteelType.label).foregroundStyle(SharpitColor.slate)
            GlassWord(String(localized: "Annuler"), size: 17) {
                withAnimation(.spring(duration: 0.45, bounce: 0.2)) {
                    editor.move(move.session, to: move.from)
                    chosenDay = nil
                    moved = nil
                }
            }
        }
        .padding(.top, 7)
        .transition(.opacity)
    }

    private var rows: some View {
        VStack(alignment: .leading, spacing: 14) {
            ForEach(sessions.sorted { ($0.day, $0.hour ?? 24) < ($1.day, $1.hour ?? 24) }) { session in
                SteelWeekRow(
                    session: session, when: when(session), isLarge: session.day == (chosenDay ?? today),
                    change: session.plannedId.flatMap(offer.change(for:)),
                    open: { open(.session(session.id)) },
                    act: { act(on: session) }
                )
                .steelRises()
            }
            ForEach(offer.others(than: Set(sessions.compactMap(\.plannedId))), id: \.index) { other in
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
                    .padding(.top, 6)
                }
            }
        }
        .onChange(of: sessions, initial: true) { _, sessions in offer.know(sessions) }
    }

    private func day(of change: V1AdaptChange) -> String? {
        change.date.flatMap(TrainingDayId.date).map { $0.formatted(.dateTime.weekday(.wide).day().locale(AppLanguage.locale)) }
    }

    // MARK: - Reading

    private var entries: [PlanEntry] {
        if case .loaded(let entries) = plan.phase { return entries }
        return []
    }

    private var sessions: [SteelSession] { SteelSessionReading.sessions(from: entries) }

    private var today: Int {
        switch plan.selectedOffset {
        case ..<0: 9
        case 0: SteelSessionReading.weekday(.now, .current)
        default: -1
        }
    }

    private func when(_ session: SteelSession) -> String {
        let day: String = if session.day == today {
            String(localized: "Aujourd’hui")
        } else if session.day == today + 1, today >= 0 {
            String(localized: "Demain")
        } else if plan.weekDays.indices.contains(session.day) {
            plan.weekDays[session.day].formatted(.dateTime.weekday(.wide).day().locale(AppLanguage.locale)).capitalizedFirst
        } else { "" }
        return [day, session.state == .missed ? nil : session.hour.map(SteelWords.clock)].compactMap(\.self).joined(separator: ", ")
    }

    private var trip: (days: ClosedRange<Int>, label: String)? {
        let calendar = Calendar.current
        let start = plan.weekStart
        for entry in trips {
            guard let from = calendar.dateComponents([.day], from: start, to: calendar.startOfDay(for: entry.startDate)).day,
                  let to = calendar.dateComponents([.day], from: start, to: calendar.startOfDay(for: entry.endDate)).day,
                  to >= 0, from <= 6, from <= to
            else { continue }
            let place = entry.locationLabel ?? entry.label ?? String(localized: "En déplacement")
            return (max(0, from)...min(6, to), "\(place), \(SteelWeekReading.span(entry.startDate, entry.endDate))")
        }
        return nil
    }

    // MARK: - Acting

    private func show(_ offset: Int) {
        moved = nil
        chosenDay = nil
        offer.cancel()
        withAnimation(.smooth(duration: 0.45)) { plan.selectedOffset = offset }
    }

    private func press(_ ask: SteelWeekSentence.Ask?) {
        switch ask {
        case .isItRight: break
        case .review: open(.review)
        case .fill: open(.generator)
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

    private var choices: [SteelChoice] {
        func choice(_ title: String, _ symbol: String, _ action: @escaping () -> Void) -> SteelChoice {
            SteelChoice(title: title, symbol: symbol, action: action)
        }
        let isAgreed = SteelWeekReading.ahead(sessions).isSubset(of: agreed)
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
        } else if session.state == .missed, let day = SteelWeekReading.freeDay(for: sessions, today: today) {
            move(session, to: day)
        }
    }

    private func move(_ session: SteelSession, to day: Int) {
        guard let item = item(session.plannedId), plan.weekDays.indices.contains(day) else { return }
        withAnimation(.spring(duration: 0.45, bounce: 0.2)) {
            let shown = editor.move(item, to: plan.weekDays[day])
            let name = plan.weekDays[day].formatted(.dateTime.weekday(.wide).locale(AppLanguage.locale))
            moved = Move(line: String(localized: "\(session.name) passe à \(name)."), session: shown, from: item.date)
            chosenDay = day
        }
    }

    private func item(_ id: String?) -> V1PlannedSessionItem? {
        entries.lazy.compactMap { entry -> V1PlannedSessionItem? in
            switch entry {
            case .planned(let item), .missed(let item): item.id == id ? item : nil
            default: nil
            }
        }.first
    }
}

/// One session of the week. Today's is large; what the coach would change stands beside what it was.
private struct SteelWeekRow: View {
    let session: SteelSession
    let when: String
    let isLarge: Bool
    let change: SteelWeekOffer.Change?
    let open: () -> Void
    let act: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button(action: open) { content }.buttonStyle(.sharpitPressable).accessibilityElement(children: .combine)
            if let word { GlassWord(word, size: 15, action: act).padding(.leading, 56).padding(.top, 6) }
        }
        .padding(.bottom, 14)
        .overlay(alignment: .bottom) { CliniqueDivider().padding(.leading, 56) }
    }

    private var isMissed: Bool { session.state == .missed }

    private var word: String? {
        if let change { return change.isKept ? String(localized: "Refuser") : String(localized: "Accepter") }
        return isMissed && session.canMove ? String(localized: "Rattraper") : nil
    }

    private var content: some View {
        HStack(alignment: .top, spacing: 12) {
            CliniqueSportTile(symbol: session.sport.symbolName, isDimmed: isMissed, sport: session.sport)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(when).font(SteelType.note).foregroundStyle(SharpitColor.slate)
                    if session.isKey, !isMissed {
                        Image(systemName: "key.fill").font(.system(size: 10, weight: .semibold)).rotationEffect(.degrees(-45)).foregroundStyle(SharpitColor.slate)
                            .accessibilityLabel("séance clé")
                    }
                }
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text(shownName).font(SteelType.font(isLarge ? 20 : 16, weight: .semibold)).fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 8)
                    figures.layoutPriority(1)
                }
                if let line { Text(line).font(SteelType.note).foregroundStyle(SharpitColor.slate) }
                if !isMissed, let shape = session.shape, change?.isKept != true {
                    SteelLine(shape: shape, height: isLarge ? 42 : 24).frame(maxWidth: lineWidth, alignment: .leading).padding(.top, 8)
                }
            }
        }
        .multilineTextAlignment(.leading)
        .contentShape(.rect)
    }

    private var shownName: String { change.flatMap { $0.isKept ? $0.name : nil } ?? session.name }

    private var line: String? {
        if let change { return change.reason }
        return isLarge || session.state == .done ? session.detail : nil
    }

    @ViewBuilder
    private var figures: some View {
        let was = session.minutes.map(SteelWords.duration)
        if let change, change.isKept {
            if let was { Text(was).font(SteelType.note).strikethrough().opacity(0.66) }
            Text(change.minutes.map(SteelWords.duration) ?? String(localized: "repos")).font(SteelType.font(isLarge ? 20 : 16, weight: .semibold)).tracking(-0.4)
        } else if let was, !isMissed {
            Text(was).font(SteelType.font(isLarge ? 20 : 16, weight: .semibold)).tracking(-0.4)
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
