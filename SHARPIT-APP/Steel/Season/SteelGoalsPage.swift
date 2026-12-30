import SwiftUI

/// The goals alone, without the season's line: the races by what they are to the plan, dragged from one
/// level to another, then the figures, then what is reached (`docs/adr/0107`).
struct SteelGoalsPage: View {
    let store: SteelSeasonStore
    let me: SteelMeStore
    let usualDay: Double?
    let open: SteelOpener

    private struct Opened: Hashable { let id: String }

    @State private var opened: Opened?
    @State private var isAdding = false
    @State private var deleting: V1Goal?

    private var races: [V1Goal] { store.ahead.filter { $0.kind == .race } }

    var body: some View {
        let others = store.ahead.filter { $0.kind != .race }
        SteelLeaf(small: String(localized: "Tes objectifs")) {
            sentence.padding(.top, SharpitSpacing.xs)
            SteelSeasonAsk(goals: store.goals, asksConflictFirst: true, openGoal: show)
            if !races.isEmpty {
                SteelGoalLevels(races: races, open: show, actions: actions) { race, role in store.goals.setPriority(role.priority, of: race) }.padding(.top, SharpitSpacing.xs)
            }
            if !others.isEmpty {
                SteelHead(title: String(localized: "Sans course")).padding(.top, SharpitSpacing.xl).padding(.bottom, 2)
                ForEach(others) { goal in row(goal, value: goal.progressFraction.map { "\(Int(($0 * 100).rounded())) %" } ?? "", note: SteelGoalWords.ahead(goal)) }
            }
            if !store.behind.isEmpty {
                SteelHead(title: String(localized: "Atteints")).padding(.top, SharpitSpacing.xl).padding(.bottom, 2)
                ForEach(store.behind) { goal in row(goal, value: goal.result?.durationSec.map(SteelSeasonWords.time) ?? "", note: SteelGoalWords.after(goal)) }
            }
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) { Button("Ajouter un objectif", systemImage: "plus") { isAdding = true } }
        }
        .steelPush(item: $opened) { SteelGoalPage(store: store, id: $0.id, usualDay: usualDay, me: me, open: open) }
        .steelSheet(isPresented: $isAdding) { SteelGoalFormPage(store: store, goal: nil) }
        .steelGoalDeletion(isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } })) {
            if let goal = deleting { Task { await store.delete(goal: goal.id) } }
        }
        .task { await store.load() }
    }

    @ViewBuilder
    private var sentence: some View {
        if !races.isEmpty {
            SteelSentence(races.count == 1 ? String(localized: "Une course devant toi.") : String(localized: "\(races.count) courses devant toi."), size: 26)
        } else if store.goals.hasAnswer {
            SteelWordFlow {
                SteelSentence(String(localized: "Aucune course devant toi,"), size: 26)
                GlassWord(String(localized: "vises-en une.")) { isAdding = true }
            }
        } else if store.goals.errorMessage != nil {
            SteelWordFlow {
                SteelSentence(String(localized: "Je n’arrive pas à les lire,"), size: 26)
                GlassWord(String(localized: "réessayer ?")) { Task { await store.load() } }
            }
        }
    }

    private func show(_ id: String) { opened = Opened(id: id) }

    private func row(_ goal: V1Goal, value: String, note: String?) -> some View {
        Button { show(goal.id) } label: { SteelItem(goal.title, value, note: note.flatMap { $0.isEmpty ? nil : $0 }, opens: true) }
            .buttonStyle(.plain)
            .steelHold(actions(goal))
    }

    private func actions(_ goal: V1Goal) -> [SteelChoice] {
        [store.reaching(goal), SteelChoice(title: String(localized: "Supprimer"), isDestructive: true) { deleting = goal }]
    }
}

private struct SteelGoalLevels: View {
    let races: [V1Goal]
    let open: (String) -> Void
    let actions: (V1Goal) -> [SteelChoice]
    let settle: (V1Goal, GoalRole) -> Void

    private struct Line: Identifiable { let id: String }

    @State private var rows: [String]
    @State private var held: String?
    @Environment(\.dynamicTypeSize) private var typeSize

    init(races: [V1Goal], open: @escaping (String) -> Void, actions: @escaping (V1Goal) -> [SteelChoice], settle: @escaping (V1Goal, GoalRole) -> Void) {
        (self.races, self.open, self.actions, self.settle) = (races, open, actions, settle)
        _rows = State(initialValue: SteelGoalBoard.rows(races))
    }

    private var rowHeight: CGFloat { typeSize.isAccessibilitySize ? 132 : 64 }

    var body: some View {
        SteelDragColumn(
            items: rows.map(Line.init), rowHeight: rowHeight, name: { race($0.id)?.title },
            move: { from, to in
                held = rows[from]
                rows.insert(rows.remove(at: from), at: to)
            },
            dropped: drop
        ) { line in
            if let race = race(line.id) { row(race) } else if let role = SteelGoalBoard.role(ofHeader: line.id) { head(role) }
        } below: { _ in EmptyView() }
        // The server's word, a race added or gone; never under the finger.
        .onChange(of: races) { _, races in if held == nil { withAnimation(.smooth) { rows = SteelGoalBoard.rows(races) } } }
    }

    /// The race takes the level it stands under, then its place there by its day.
    private func drop() {
        defer { held = nil }
        guard let held, let race = race(held) else { return }
        let role = SteelGoalBoard.role(of: held, in: rows)
        if role == (race.role ?? .primary) { rows = SteelGoalBoard.rows(races) } else {
            rows = SteelGoalBoard.rows(races.map { other in
                guard other.id == held else { return other }
                var moved = other
                (moved.priority, moved.priorityRole) = (role.priority, role)
                return moved
            })
            settle(race, role)
        }
    }

    private func race(_ id: String) -> V1Goal? { races.first { $0.id == id } }

    private func head(_ role: GoalRole) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            SteelHead(title: role.level.name)
            Text(role.level.effect).font(SteelType.font(14, relativeTo: .subheadline)).foregroundStyle(SharpitColor.slate)
        }
        .minimumScaleFactor(0.7)
        .padding(.bottom, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(height: rowHeight, alignment: .bottom)
        .accessibilityElement(children: .combine)
    }

    private func row(_ race: V1Goal) -> some View {
        Button { open(race.id) } label: {
            VStack(alignment: .leading, spacing: 1) {
                Text(race.title).font(SteelType.row).tracking(-0.4).lineLimit(1)
                if let day = SteelGoalWords.ahead(race) { Text(day).font(SteelType.font(14, relativeTo: .subheadline)).foregroundStyle(SharpitColor.slate).lineLimit(1) }
            }
            .minimumScaleFactor(0.8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .frame(height: rowHeight)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .steelHold(actions(race))
        // On to the edge, under the handle.
        .overlay(alignment: .bottom) { CliniqueDivider().padding(.trailing, -42) }
    }
}
