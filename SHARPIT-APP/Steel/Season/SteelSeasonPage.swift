import SwiftUI

/// The third time: the year ahead running down the page, what it has already added up to, and the races
/// behind. Everything opens from the word that names it.
struct SteelSeasonPage: View {
    @Bindable var store: SteelSeasonStore
    let usualDay: Double?
    let open: SteelOpener

    @State private var done: SteelDoneOpening?
    @State private var showsAllBehind = false
    @Namespace private var doors

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text(title).font(SteelType.note).opacity(0.78).frame(minHeight: 44)
                sentence
                asks
                if let year = store.year {
                    SteelYearLine(year: year, doors: doors) { stop in if let leaf = stop.leaf { store.leaf = leaf } }.padding(.top, 10)
                }
                if store.plan == nil { plan }
                undated
                figures.padding(.top, 34)
                behind
            }
            .steelColumn()
            .padding(.top, 2)
            .padding(.bottom, 110)
        }
        .steelScroll()
        .refreshable { await store.load() }
        .fullScreenCover(item: $store.leaf) { leaf in
            page(leaf).navigationTransition(.zoom(sourceID: leaf, in: doors))
        }
        .steelDone($done, desk: store.desk, usualDay: usualDay, back: String(localized: "Saison"), doors: doors, open: open)
    }

    @ViewBuilder
    private func page(_ leaf: SteelSeasonLeaf) -> some View {
        switch leaf {
        case .phase(let phase): SteelPhasePage(store: store, phase: phase, open: open)
        case .goal(let id): SteelGoalPage(store: store, id: id, usualDay: usualDay, open: open)
        case .newGoal: SteelGoalFormPage(store: store, goal: nil)
        case .all: SteelAllPage(store: store, usualDay: usualDay, open: open)
        case .records: SteelRecordsPage(store: store, usualDay: usualDay, open: open)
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
            .matchedTransitionSource(id: SteelSeasonLeaf.newGoal, in: doors)
        } else if store.goals.hasAnswer {
            SteelWordFlow {
                SteelSentence(String(localized: "Aucune course devant toi,"))
                GlassWord(String(localized: "vises-en une."), size: 30) { store.leaf = .newGoal }.matchedTransitionSource(id: SteelSeasonLeaf.newGoal, in: doors)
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

    private var choices: [SteelChoice] {
        store.ahead.map { goal in
            SteelChoice(title: goal.title, effect: goal.targetDate.map { SteelSeasonWords.day($0) }) { store.leaf = .goal(goal.id) }
        } + [SteelChoice(title: String(localized: "Ajouter un objectif")) { store.leaf = .newGoal }]
    }

    /// What the season waits for: a race run with no session yet, two races fighting for one taper.
    @ViewBuilder
    private var asks: some View {
        ForEach(store.goals.racesAwaitingResult) { race in
            SteelWordFlow {
                SteelSentence(String(localized: "\(race.title) est passée,"), size: 22)
                GlassWord(String(localized: "ton résultat ?"), size: 22) { store.leaf = .goal(race.id) }.matchedTransitionSource(id: SteelSeasonLeaf.goal(race.id), in: doors)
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

    // MARK: - Below the year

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
                if let notice = store.notice { Text(notice).font(SteelType.note).opacity(0.82) }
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
        .matchedTransitionSource(id: SteelSeasonLeaf.all, in: doors)
        Button { store.leaf = .records } label: {
            SteelSum(name: String(localized: "Dernier record"), value: record?.text ?? "—", note: record.map { SteelSeasonWords.day($0.date) } ?? String(localized: "Tes records"))
        }
        .buttonStyle(.plain)
        .matchedTransitionSource(id: SteelSeasonLeaf.records, in: doors)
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
            // A race run is its recording: the goal's page would only say it again.
            if let result = goal.result { done = SteelDoneOpening(id: result.activityId) } else { store.leaf = .goal(goal.id) }
        } label: {
            SteelItem(goal.title, value, note: note, mark: SteelEngraving(mark: .symbol(goal.kind == .race ? "flag.checkered" : "scope"), ink: .indigo, isLit: goal.isReached))
        }
        .buttonStyle(.plain)
        .modifier(SteelDoor(id: goal.result.map { AnyHashable($0.activityId) } ?? AnyHashable(SteelSeasonLeaf.goal(goal.id)), doors: doors))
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
            Text(name).font(SteelType.caption).opacity(0.78)
            Text(value).font(SteelType.font(26, weight: .medium, relativeTo: .title2)).tracking(-0.9).lineLimit(1).minimumScaleFactor(0.7)
            Text(note).font(SteelType.caption).opacity(0.78)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}

struct SteelDoor: ViewModifier {
    let id: AnyHashable
    let doors: Namespace.ID

    func body(content: Content) -> some View { content.matchedTransitionSource(id: id, in: doors) }
}
