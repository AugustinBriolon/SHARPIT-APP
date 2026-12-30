import SwiftUI

/// A week asked of the coach: the request in one sentence, the week as it is written, then the sessions kept.
/// The generation is the shell's (`PlanGenerationStore`): closed and opened again, the page is where it was.
struct SteelFillPage: View {
    @Bindable var store: PlanGenerationStore
    let onChanged: () -> Void
    @State private var opened: V1GeneratedSession?
    @Environment(\.dismiss) private var dismiss
    @Environment(SharpitToastCenter.self) private var toasts: SharpitToastCenter?
    @Environment(ProStore.self) private var pro: ProStore?

    var body: some View {
        SteelLeaf(small: String(localized: "Remplir ma semaine")) {
            VStack(alignment: .leading, spacing: 0) {
                if store.needsPro {
                    SteelProAsk(lead: String(localized: "Le coach écrit ta semaine avec"), note: PlanGeneratorReadout.proMessage(freeWeekNextAt: pro?.pro?.freeWeekNextAt))
                        // Refused for a spent free week: when the next one opens.
                        .task { await pro?.load() }
                } else {
                    VStack(alignment: .leading, spacing: 0) { said }.id(step).transition(.steelTurn)
                }
            }
            .padding(.top, SharpitSpacing.xs)
        } action: {
            if !store.needsPro { Group { actions }.id(step).transition(.steelTurn) }
        }
        .steelPush(item: $opened) { SteelWrittenPage(session: $0) }
        // A week finished while the app was closed is picked up here, whatever opened the page.
        .task { await store.resume() }
        .task { await store.loadGoals() }
    }

    /// What the page is at: a failure stays on the request, adding stays on the offer.
    private enum Step { case request, writing, offer }

    private var step: Step {
        switch store.phase {
        case .idle, .failed: .request
        case .generating: .writing
        case .ready, .inserting: .offer
        }
    }

    @ViewBuilder
    private var said: some View {
        switch store.phase {
        case .idle: ask(failure: nil)
        case .failed(let message): ask(failure: message)
        case .generating(let drafts): writing(drafts)
        case .ready(let week, let kept), .inserting(let week, let kept): offer(week, kept: kept)
        }
    }

    // MARK: - The request

    private func ask(failure: String?) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            SteelWordFlow {
                SteelSentence(String(localized: "Écris-moi"), size: 26)
                GlassMenu(PlanGeneratorReadout.span(store.days) + (store.goals.isEmpty ? "." : ""), choices: [3, 7, 14].map { days in
                    SteelChoice(title: PlanGeneratorReadout.span(days), isChosen: days == store.days) { withAnimation(.snappy) { store.days = days } }
                })
                if !store.goals.isEmpty {
                    SteelSentence(String(localized: "pour"), size: 26)
                    GlassMenu(goal + ".", choices: [SteelChoice(title: String(localized: "Forme générale"), isChosen: store.goalId == nil) { pick(nil) }] + store.goals.map { goal in
                        SteelChoice(title: goal.title, isChosen: goal.id == store.goalId) { pick(goal.id) }
                    })
                }
            }
            SteelPart(title: String(localized: "Une envie ?")) {
                SteelTellField(prompt: String(localized: "Deux sorties vélo, repos vendredi…"), wishes: PlanGeneratorReadout.asks, text: $store.focus).padding(.top, SharpitSpacing.md)
            }
            if let failure { Text(failure).font(SteelType.label).padding(.top, SharpitSpacing.lg) }
        }
    }

    private var goal: String { store.goals.first { $0.id == store.goalId }?.title ?? String(localized: "ma forme") }

    private func pick(_ goal: String?) { withAnimation(.snappy) { store.goalId = goal } }

    // MARK: - Being written

    private func writing(_ drafts: [V1GeneratedSession]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            SteelSentence(GeneratedWeekReadout.stageTitle(store.stage, written: drafts.count), size: 26).contentTransition(.numericText())
            Text(store.isCutOff
                ? "Tu es hors ligne. Ta semaine continue de s'écrire, tu la retrouveras ici."
                : "Moins d'une minute. Tu peux fermer : une notification te dira quand c'est prêt.").steelProse().padding(.top, SharpitSpacing.xs)
            days(drafts, kept: nil).padding(.top, SharpitSpacing.md)
            if !store.facts.isEmpty {
                SteelPart(title: String(localized: "Ce que le coach a lu")) {
                    ForEach(store.facts.prefix(5), id: \.self) { fact in
                        SteelItem(GeneratedWeekReadout.fact(fact), mark: .init(mark: .symbol(fact.symbol), size: 24))
                    }
                }
            }
        }
        .animation(SharpitMotion.gated(.smooth), value: drafts.count)
    }

    /// A line a session, and a quiet one for a day without any.
    private func days(_ sessions: [V1GeneratedSession], kept: Set<Int>?, week: V1GeneratedPlan? = nil) -> some View {
        let rows = GeneratedWeekReadout.rows(days: store.dayIds(sessions), sessions: sessions, isWriting: kept == nil)
        return VStack(spacing: 0) {
            ForEach(rows) { row in
                if let index = row.sessionIndex {
                    let session = sessions[index], verdict = week?.verdict(at: index), isOut = verdict?.isRejected == true
                    SteelPickRow(
                        sport: session.type, name: SteelSessionReading.titled(session.title, sport: session.type).name, when: when(session),
                        detail: isOut ? verdict?.reason ?? String(localized: "Écartée par le contrôle de sécurité.") : verdict?.reason,
                        isKept: isOut ? nil : kept?.contains(index), isGone: isOut, isKey: session.isKey, open: kept == nil ? nil : { opened = session }
                    ) { withAnimation(.snappy) { store.toggle(index) } }
                    .transition(.opacity)
                } else {
                    HStack(spacing: 14) {
                        if row.isNext { ProgressView().frame(width: 38) } else { Image(systemName: row.isAwaited ? "circle.dotted" : "moon.zzz").font(.system(size: 15, weight: .medium)).frame(width: 38) }
                        Text(row.isAwaited ? Self.day(row.day) : String(localized: "\(Self.day(row.day)), repos")).font(SteelType.font(16, relativeTo: .subheadline))
                        Spacer(minLength: 0)
                    }
                    .foregroundStyle(SharpitColor.slate)
                    .frame(minHeight: 48)
                    .overlay(alignment: .bottom) { CliniqueDivider() }
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }

    private static func day(_ id: String) -> String {
        TrainingDayId.date(id).map { $0.formatted(.dateTime.weekday(.wide).day().locale(AppLanguage.locale)).capitalizedStart } ?? id
    }

    private func when(_ session: V1GeneratedSession) -> String {
        [
            Self.day(session.date), SteelSessionReading.clock(session.startTime).map(SteelWords.clock),
            session.durationMin > 0 ? SteelWords.duration(Int(session.durationMin.rounded())) : nil,
        ].compactMap(\.self).joined(separator: ", ")
    }

    // MARK: - Written

    private func offer(_ week: V1GeneratedPlan, kept: Set<Int>) -> some View {
        let sessions = week.sessions, chosen = sessions.indices.filter(kept.contains).map { sessions[$0] }
        let days = store.dayIds(sessions)
        func loads(_ sessions: [V1GeneratedSession]) -> [Double] { days.map { day in sessions.filter { $0.date == day }.reduce(0) { $0 + Self.weight($1) } } }
        return VStack(alignment: .leading, spacing: 0) {
            SteelSentence(chosen.isEmpty ? String(localized: "Aucune séance gardée.") : String(SteelFirstWords.week(chosen).dropLast()) + ".", size: 26).contentTransition(.numericText())
            if !week.summary.isEmpty { Text(week.summary).steelProse().padding(.top, SharpitSpacing.xs) }
            SteelBars(values: loads(chosen), asked: loads(sessions), names: days.map(GeneratedWeekReadout.initial), ink: .copper, height: 76).padding(.top, SharpitSpacing.lg)
                .animation(SharpitMotion.gated(.snappy), value: kept)
            Text(load(chosen)).font(SteelType.note).foregroundStyle(SharpitColor.slate).contentTransition(.numericText()).padding(.top, SharpitSpacing.sm)
            self.days(sessions, kept: kept, week: week).padding(.top, SharpitSpacing.md)
            if let failure = store.insertError { Text(failure).font(SteelType.label).padding(.top, SharpitSpacing.md) }
            SteelSoftButton(String(localized: "Refaire"), symbol: "arrow.counterclockwise") { withAnimation(.smooth) { store.reset() } }
                .disabled(isAdding).padding(.top, SharpitSpacing.lg)
        }
    }

    /// A session without a load (strength) still weighs its time, at an easy hour's rate.
    private static func weight(_ session: V1GeneratedSession) -> Double { session.load > 0 ? session.load : session.durationMin * 0.6 }

    private func load(_ sessions: [V1GeneratedSession]) -> String {
        let load = Int(sessions.reduce(0) { $0 + $1.load }.rounded())
        return store.targetLoad.map { String(localized: "Charge \(load), visée \(Int($0.rounded()))") } ?? String(localized: "Charge \(load)")
    }

    private var isAdding: Bool { if case .inserting = store.phase { true } else { false } }

    @ViewBuilder
    private var actions: some View {
        switch store.phase {
        case .idle, .failed: Button("Écrire ma semaine") { store.start() }.buttonStyle(.steelTempered)
        case .generating: EmptyView()
        case .ready(_, let kept), .inserting(_, let kept):
            Button { Task { await add() } } label: {
                if isAdding { ProgressView().tint(SharpitColor.primaryForeground) } else { Text(GeneratedWeekReadout.add(kept.count)) }
            }
            .buttonStyle(.steelTempered).disabled(kept.isEmpty || isAdding)
        }
    }

    private func add() async {
        guard let count = await store.insert() else { return }
        toasts?.show(
            count == 1 ? String(localized: "Une séance ajoutée au plan") : String(localized: "\(count) séances ajoutées au plan"),
            symbol: "calendar.badge.plus", tone: .success, autoDismissAfter: 3
        )
        onChanged()
        dismiss()
    }
}
