import StoreKit
import SwiftUI

/// The third time: the season running down the page, what was done above today and what comes under it,
/// then what was kept of the plan and the races behind. Everything opens from the word that names it.
struct SteelSeasonPage: View {
    @Bindable var store: SteelSeasonStore
    let me: SteelMeStore
    let usualDay: Double?
    let open: SteelOpener

    @State private var done: SteelDoneOpening?
    @State private var showsAllBehind = false
    @State private var deleting: V1Goal?
    @Environment(\.requestReview) private var requestReview

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                sentence
                forecast
                asks
                if let year = store.year {
                    SteelYearLine(year: year) { stop in
                        if case .goal = stop.kind { store.goals.goal(id: stop.id).map(actions) ?? [] } else { [] }
                    } open: { stop in
                        if let leaf = stop.leaf { store.leaf = leaf }
                    }
                    .padding(.top, 10)
                    key.padding(.top, 6)
                    kept(year.season).padding(.top, 30)
                }
                if store.hasReadPlan, store.plan == nil { plan }
                undated
                figures.padding(.top, 34)
                behind
            }
            .steelColumn()
            .padding(.top, 2)
            .padding(.bottom, 32)
        }
        .steelScroll()
        .refreshable { await store.load() }
        .steelBar(title)
        .steelPage()
        .steelPush(item: $store.leaf.only { $0 != .newGoal }) { page($0) }
        .steelSheet(item: $store.leaf.only { $0 == .newGoal }) { page($0) }
        .steelDone($done, desk: store.desk, usualDay: usualDay, open: open)
        .steelGoalDeletion(isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } })) {
            if let goal = deleting { Task { await store.delete(goal: goal.id) } }
        }
        // A goal reached, from a row here or from its page pushed over this one.
        .onChange(of: store.goals.lastReachedAt) { _, reached in
            if reached != nil { ReviewPrompt.askAfterWin(requestReview) }
        }
    }

    @ViewBuilder
    private func page(_ leaf: SteelSeasonLeaf) -> some View {
        switch leaf {
        case .phase(let phase): SteelPhasePage(store: store, phase: phase, open: open)
        case .goal(let id): SteelGoalPage(store: store, id: id, usualDay: usualDay, open: open)
        case .newGoal: SteelGoalFormPage(store: store, goal: nil)
        case .all: SteelAllPage(store: store, usualDay: usualDay, open: open)
        case .records: SteelRecordsPage(store: store, usualDay: usualDay, open: open)
        // The week changed there is what the line on this page is read from.
        case .availability: SteelFreePage(store: me).onDisappear { Task { await store.load() } }
        }
    }

    // MARK: - Head

    /// The nearest race: the year already shows the one everything leads to.
    private var next: V1Goal? { store.ahead.first { $0.kind == .race } ?? store.ahead.first }

    private var title: String {
        let year = Calendar.current.component(.year, from: next?.targetDate ?? .now)
        return String(localized: "Saison \(String(year))")
    }

    @ViewBuilder
    private var sentence: some View {
        if let next {
            SteelWordFlow {
                SteelSentence(next.targetDate == nil ? next.title : next.title + ",")
                if let days = next.daysRemaining { GlassMenu(SteelSeasonWords.countdown(days) + ".", size: 30, choices: choices) } else {
                    SteelMore(choices: choices)
                }
            }
        } else if store.goals.hasAnswer {
            SteelWordFlow {
                SteelSentence(String(localized: "Aucune course devant toi,"))
                GlassWord(String(localized: "vises-en une."), size: 30) { store.leaf = .newGoal }
            }
        } else if store.goals.errorMessage != nil {
            SteelWordFlow {
                SteelSentence(String(localized: "Je n’arrive pas à lire ta saison,"))
                GlassWord(String(localized: "réessayer ?"), size: 30) { Task { await store.load() } }
            }
        } else {
            SteelSentence(String(localized: "Je lis ta saison"))
        }
    }

    /// Where the next race stands today against its target.
    @ViewBuilder
    private var forecast: some View {
        if let next, let words = SteelSeasonWords.forecast(next) {
            SteelWordFlow {
                SteelSentence(words.lead, size: 22)
                GlassWord(words.word, size: 22) { store.leaf = .goal(next.id) }
            }
            .padding(.top, 10)
        }
    }

    private var choices: [SteelChoice] {
        store.ahead.map { goal in
            SteelChoice(title: goal.title, effect: goal.targetDate.map { SteelSeasonWords.day($0) }) { store.leaf = .goal(goal.id) }
        } + [SteelChoice(title: String(localized: "Ajouter un objectif"), symbol: "plus") { store.leaf = .newGoal }]
    }

    /// What the season waits for: a race run with no session yet, two races fighting for one taper.
    @ViewBuilder
    private var asks: some View {
        ForEach(store.goals.racesAwaitingResult) { race in
            SteelWordFlow {
                SteelSentence(String(localized: "\(race.title) est passée,"), size: 22)
                GlassWord(String(localized: "ton résultat ?"), size: 22) { store.leaf = .goal(race.id) }
            }
            .padding(.top, 14)
        }
        if let gap = store.gap {
            SteelWordFlow {
                SteelSentence(gap.lead, size: 22)
                GlassWord(gap.word, size: 22) { store.leaf = .availability }
            }
            .padding(.top, 14)
        }
        ForEach(store.goals.seasonConflicts) { conflict in
            SteelAsk(lead: String(localized: "Deux grands objectifs trop proches,"), word: String(localized: "lequel compte ?"), choices: [conflict.kept, conflict.demoted].map { goal in
                let other = goal.id == conflict.kept.id ? conflict.demoted : conflict.kept
                return SteelChoice(title: goal.title, effect: String(localized: "\(other.title) devient une course étape")) {
                    withAnimation(.smooth) { store.goals.setPriority(.b, of: other) }
                }
            }, size: 22)
            .padding(.top, 14)
        }
    }

    // MARK: - Below the line

    /// What the plan has already held, from its first week to now.
    @ViewBuilder
    private func kept(_ weeks: SteelSeasonWeeks) -> some View {
        let kept = weeks.kept
        if store.plan != nil, kept.sessions > 0 {
            VStack(alignment: .leading, spacing: 10) {
                SteelHead(title: String(localized: "Depuis le début du plan"))
                HStack(alignment: .top, spacing: 12) {
                    SteelFact(value: "\(kept.sessions)", name: String(localized: "séances"))
                    SteelFact(value: String(localized: "\(Int((kept.seconds / 3_600).rounded())) h"), name: String(localized: "d’entraînement"))
                    if let share = kept.share { SteelFact(value: "\(Int((share * 100).rounded())) %", name: String(localized: "de la charge prévue")) }
                }
            }
        }
    }

    /// What the line is made of.
    private var key: some View {
        HStack(spacing: 16) {
            HStack(spacing: 6) {
                RoundedRectangle(cornerRadius: 3).fill(SteelColor.fill.opacity(0.72)).frame(width: 14, height: 10)
                Text("fait")
            }
            HStack(spacing: 6) {
                Path { $0.move(to: CGPoint(x: 0, y: 5)); $0.addLine(to: CGPoint(x: 16, y: 5)) }.stroke(SharpitColor.foreground.opacity(0.5), style: StrokeStyle(lineWidth: 1.6, lineCap: .round, dash: [2, 4])).frame(width: 16, height: 10)
                Text("prévu")
            }
            HStack(spacing: 6) {
                RoundedRectangle(cornerRadius: 3).fill(SteelColor.fill.opacity(0.24)).frame(width: 14, height: 10)
                Text("à venir")
            }
        }
        .font(SteelType.caption).foregroundStyle(SharpitColor.slate)
        .accessibilityHidden(true)
    }

    /// A race ahead and no plan toward it: the year has a date and no line.
    @ViewBuilder
    private var plan: some View {
        if let race = store.goals.nextRace, store.goals.hasAnswer {
            VStack(alignment: .leading, spacing: 10) {
                SteelSoftButton(store.isPlanning ? String(localized: "Je dessine tes semaines") : String(localized: "Faire le plan jusqu’à \(race.title)")) {
                    Task { await store.draw(for: race.id) }
                }
                .disabled(store.isPlanning)
                .opacity(store.isPlanning ? 0.6 : 1)
                if let notice = store.notice { Text(notice).font(SteelType.note).foregroundStyle(SharpitColor.slate) }
            }
            .padding(.top, 14)
        }
    }

    /// Goals without a day have no place on the line.
    @ViewBuilder
    private var undated: some View {
        let goals = store.ahead.filter { $0.targetDate == nil && $0.id != next?.id }
        if !goals.isEmpty {
            VStack(spacing: 0) { ForEach(goals) { row($0, value: $0.progressFraction.map { "\(Int(($0 * 100).rounded())) %" } ?? "") } }.padding(.top, 20)
        }
    }

    private var figures: some View {
        let year = store.thisYear
        let record = SteelLastRecord(store.records.records)
        return ViewThatFits(in: .horizontal) {
            HStack(alignment: .top, spacing: 22) { sums(year, record) }
            VStack(alignment: .leading, spacing: 22) { sums(year, record) }
        }
    }

    @ViewBuilder
    private func sums(_ year: (sessions: Int, seconds: Double), _ record: SteelLastRecord?) -> some View {
        Button { store.leaf = .all } label: {
            SteelSum(name: String(localized: "Cette année"), value: String(localized: "\(Int((year.seconds / 3_600).rounded())) h"), note: String(localized: "\(year.sessions) séances"))
        }
        .buttonStyle(.plain)
        Button { store.leaf = .records } label: {
            SteelSum(name: String(localized: "Dernier record"), value: record?.text ?? "—", note: record.map { SteelSeasonWords.day($0.date) } ?? String(localized: "Tes records"))
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private var behind: some View {
        let goals = store.behind
        if !goals.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                SteelHead(title: String(localized: "Derrière toi")).padding(.bottom, 4)
                ForEach(showsAllBehind ? goals : Array(goals.prefix(3))) { goal in
                    row(goal, value: goal.result?.durationSec.map(SteelSeasonWords.time) ?? "", note: Self.after(goal))
                }
                if goals.count > 3, !showsAllBehind {
                    GlassWord(String(localized: "Les \(goals.count - 3) autres"), size: 17) { withAnimation(.smooth) { showsAllBehind = true } }.padding(.top, 8)
                }
            }
            .padding(.top, 34)
        }
    }

    private func row(_ goal: V1Goal, value: String, note: String? = nil) -> some View {
        Button {
            // A race run is first its recording; its goal opens under a held finger.
            if let result = goal.result { done = SteelDoneOpening(id: result.activityId) } else { store.leaf = .goal(goal.id) }
        } label: {
            SteelItem(goal.title, value, note: note, mark: SteelEngraving(mark: .symbol(goal.kind == .race ? "flag.checkered" : "scope"), ink: .indigo, isLit: goal.isReached))
        }
        .buttonStyle(.plain)
        .steelHold(actions(goal))
    }

    private func actions(_ goal: V1Goal) -> [SteelChoice] {
        [
            SteelChoice(title: String(localized: "Ton objectif en détail"), symbol: "flag.checkered") { store.leaf = .goal(goal.id) },
            store.reaching(goal),
            SteelChoice(title: String(localized: "Supprimer"), isDestructive: true) { deleting = goal },
        ]
    }

    /// « 11 octobre, 20 min d’avance ».
    private static func after(_ goal: V1Goal) -> String? {
        let gap = goal.result?.durationSec.flatMap { time in RaceTime.targetSeconds(from: goal.targetPerformance).map { time - $0 } }
        return [goal.targetDate.map { SteelSeasonWords.day($0) }, gap.map(SteelRace.against)].compactMap(\.self).joined(separator: ", ")
    }
}

/// A sum under its name, that opens what it adds up.
struct SteelSum: View {
    let name: String
    let value: String
    let note: String

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(name).font(SteelType.caption).foregroundStyle(SharpitColor.slate)
            Text(value).font(SteelType.font(26, weight: .medium, relativeTo: .title2)).tracking(-0.4).lineLimit(1).minimumScaleFactor(0.7)
            Text(note).font(SteelType.caption).foregroundStyle(SharpitColor.slate)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}
