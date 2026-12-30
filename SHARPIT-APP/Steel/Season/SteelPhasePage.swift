import SwiftUI

/// One stretch of the plan: its weeks as bars, the one touched said in full.
struct SteelPhasePage: View {
    let store: SteelSeasonStore
    let open: SteelOpener

    /// Which phase of the plan, by its place in it.
    @State private var shown: Int
    @State private var week: Int
    @State private var isStopping = false
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme

    init(store: SteelSeasonStore, phase: V1PlanPhase, open: @escaping SteelOpener) {
        self.store = store
        self.open = open
        let phases = store.phases
        // The one under way first: a phase can come back later in the season.
        let index = phases.firstIndex { $0.phase == phase && ($0.current != nil || $0.end > .now) } ?? 0
        _shown = State(initialValue: index)
        _week = State(initialValue: phases.indices.contains(index) ? phases[index].current ?? 0 : 0)
    }

    private var phases: [SteelPhase] { store.phases }

    var body: some View {
        if phases.indices.contains(shown) {
            let phase = phases[shown]
            SteelLeaf(small: String(localized: "Jusqu’au \(SteelSeasonWords.day(phase.end))"), openCoach: discuss) {
                SteelAsk(lead: phase.phase.label + ",", word: place(of: phase), choices: choices, size: 30).padding(.top, SharpitSpacing.xs)
                Text(MacroPlanReadout.purpose(phase.phase).capitalizedFirst).font(SteelType.label).foregroundStyle(SharpitColor.slate).padding(.top, SharpitSpacing.xs)
                bars(phase).padding(.top, SharpitSpacing.lg)
                said(phase).padding(.top, SharpitSpacing.lg)
                next.padding(.top, SharpitSpacing.lg)
                if let summary = store.plan?.summary, !summary.isEmpty { SteelFoldedItem(name: String(localized: "Le mot du coach")) { Text(summary) } }
                HStack(spacing: 10) {
                    SteelSoftButton(store.isPlanning ? String(localized: "Je redessine") : String(localized: "Refaire le plan")) {
                        if let goal = store.plan?.goalId { Task { await store.draw(for: goal) } }
                    }
                    SteelSoftButton(String(localized: "Arrêter")) { isStopping = true }
                }
                .disabled(store.isPlanning)
                .opacity(store.isPlanning ? 0.6 : 1)
                .padding(.top, SharpitSpacing.lg)
                if let notice = store.notice { Text(notice).font(SteelType.note).foregroundStyle(SharpitColor.slate).padding(.top, SharpitSpacing.sm) }
            }
            .onChange(of: store.plan) { settle() }
            .alert("Arrêter le plan ?", isPresented: $isStopping) {
                Button("Arrêter", role: .destructive) { Task { if await store.stop() { dismiss() } } }
                Button("Annuler", role: .cancel) {}
            } message: {
                Text("Les phases et charges cibles disparaissent. Les séances déjà posées au calendrier restent.")
            }
        } else {
            SteelLeaf(small: String(localized: "Saison")) {
                SteelSentence(String(localized: "Aucun plan en cours.")).padding(.top, SharpitSpacing.xs)
            }
        }
    }

    /// A plan drawn again may count other weeks.
    private func settle() {
        guard let current = phases.firstIndex(where: { $0.current != nil }) else { return shown = 0 }
        shown = current
        week = phases[current].current ?? 0
    }

    private func place(of phase: SteelPhase) -> String {
        if let current = phase.current { return String(localized: "semaine \(current + 1) sur \(phase.weeks.count).") }
        let start = phase.weeks.first.map { SteelSeasonWords.day($0.weekStart) } ?? ""
        return phase.end < .now ? String(localized: "terminée.") : String(localized: "dès le \(start).")
    }

    private var choices: [SteelChoice] {
        phases.enumerated().map { index, phase in
            let start = phase.weeks.first.map { SteelSeasonWords.day($0.weekStart) } ?? ""
            let effect = phase.current != nil ? String(localized: "En cours") : phase.end < .now ? String(localized: "Terminée") : String(localized: "Dès le \(start)")
            return SteelChoice(title: phase.phase.label, effect: effect, isChosen: index == shown) {
                withAnimation(.smooth) {
                    shown = index
                    week = phase.current ?? 0
                }
            }
        }
    }

    // MARK: - Weeks

    /// The weeks behind took their heat, the one shown is dark, those ahead are still bare.
    private func bars(_ phase: SteelPhase) -> some View {
        let top = phase.weeks.map(\.targetLoad).max() ?? 1
        return VStack(spacing: 6) {
            GeometryReader { proxy in
                let step = proxy.size.width / CGFloat(phase.weeks.count)
                HStack(alignment: .bottom, spacing: 0) {
                    ForEach(Array(phase.weeks.enumerated()), id: \.element.id) { index, item in
                        let share = top > 0 ? item.targetLoad / top : 0
                        let isBehind = index < (phase.current ?? (phase.end < .now ? phase.weeks.count : 0))
                        RoundedRectangle(cornerRadius: min(6, step / 3), style: .continuous)
                            .fill(index == week ? AnyShapeStyle(SharpitColor.foreground.opacity(0.85))
                                : isBehind ? AnyShapeStyle(SteelColor.line(0.42 + share * 0.3, isDark: colorScheme == .dark)) : AnyShapeStyle(SharpitColor.divider))
                            .frame(width: min(44, step * 0.76), height: max(6, 150 * share))
                            .frame(width: step)
                    }
                }
                .frame(height: 150, alignment: .bottom)
                .contentShape(.rect)
                .gesture(DragGesture(minimumDistance: 0).onChanged { touch in
                    let next = min(phase.weeks.count - 1, max(0, Int(touch.location.x / step)))
                    guard next != week else { return }
                    SharpitHaptics.play(.notch(major: false))
                    withAnimation(.snappy(duration: 0.2)) { week = next }
                })
            }
            .frame(height: 150)
            HStack {
                Text(phase.weeks.first.map { SteelSeasonWords.day($0.weekStart) } ?? "")
                Spacer()
                Text(SteelSeasonWords.day(phase.end))
            }
            .font(SteelType.caption).foregroundStyle(SharpitColor.slate)
        }
        .accessibilityElement()
        .accessibilityLabel("Tes semaines")
        .accessibilityValue(phase.weeks.indices.contains(week) ? SteelSeasonWords.day(phase.weeks[week].weekStart) : "")
        .accessibilityAdjustableAction { week = min(phase.weeks.count - 1, max(0, week + ($0 == .increment ? 1 : -1))) }
    }

    @ViewBuilder
    private func said(_ phase: SteelPhase) -> some View {
        if phase.weeks.indices.contains(week) {
            let item = phase.weeks[week]
            let done = store.done(in: item)
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .firstTextBaseline) {
                    Text("Semaine du \(SteelSeasonWords.day(item.weekStart))").contentTransition(.numericText())
                    Spacer(minLength: 8)
                    if let hours = item.targetHours { Text(SteelWords.duration(Int((hours * 12).rounded()) * 5)).contentTransition(.numericText()) }
                }
                .font(SteelType.font(22, weight: .medium, relativeTo: .title3)).tracking(-0.4)
                if item.isDeload { SteelItem(String(localized: "Semaine légère"), String(localized: "pour assimiler")) }
                if let focus = item.focus, !focus.isEmpty { SteelItem(String(localized: "Le travail"), note: focus.capitalizedFirst) }
                if item.weekStart <= .now, done > 0 { SteelItem(String(localized: "Déjà fait"), SteelWords.duration(Int((done / 60).rounded()))) }
                SteelItem(String(localized: "Charge visée"), "\(Int(item.targetLoad.rounded()))")
            }
            .animation(.snappy, value: week)
        }
    }

    @ViewBuilder
    private var next: some View {
        let race = store.plan.flatMap { store.goals.goal(id: $0.goalId) }
        VStack(alignment: .leading, spacing: 0) {
            SteelHead(title: String(localized: "Ensuite")).padding(.bottom, 4)
            if phases.indices.contains(shown + 1), phases[shown + 1].phase != .race {
                let following = phases[shown + 1]
                Button {
                    withAnimation(.smooth) {
                        shown += 1
                        week = following.current ?? 0
                    }
                } label: {
                    SteelItem(
                        following.phase.label, following.weeks.first.map { SteelSeasonWords.day($0.weekStart) } ?? "",
                        note: MacroPlanReadout.purpose(following.phase).capitalizedFirst
                    )
                }
                .buttonStyle(.plain)
            }
            if let race { SteelItem(race.title, race.targetDate.map { SteelSeasonWords.day($0) } ?? "", mark: SteelEngraving(mark: .symbol("flag.checkered"), ink: .indigo, isLit: true)) }
        }
    }

    private func discuss() { open(.discuss(CoachDiscussContext(target: .planning(horizonDays: 14), label: String(localized: "Ta saison")))) }
}
