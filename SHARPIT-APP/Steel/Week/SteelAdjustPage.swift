import SwiftUI

/// What changed for the athlete, then what the coach would change in the next two weeks, each change taken or
/// left. The store is the shell's: closing while the coach reads loses nothing.
struct SteelAdjustPage: View {
    @Bindable var store: PlanAdjustmentStore
    let onChanged: () -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(SharpitToastCenter.self) private var toasts: SharpitToastCenter?

    var body: some View {
        SteelLeaf(small: String(localized: "Ajuster ton plan")) {
            VStack(alignment: .leading, spacing: 0) {
                if store.needsPro {
                    SteelProAsk(lead: String(localized: "Ton plan s’adapte avec"), note: String(localized: "Séance ratée ? Le coach réajuste la suite de ta semaine. Tes séances déjà au plan restent à toi."))
                } else {
                    VStack(alignment: .leading, spacing: 0) { said }.id(step).transition(.steelTurn)
                }
            }
            .padding(.top, SharpitSpacing.xs)
        } action: {
            Group { actions }.id(step).transition(.steelTurn)
        }
    }

    /// What the page is at: a failure stays on the request, applying stays on the offer.
    private enum Step { case request, reading, questions, offer }

    private var step: Step {
        switch store.phase {
        case .idle, .failed: .request
        case .analyzing: .reading
        case .asking: .questions
        case .ready, .applying: .offer
        }
    }

    @ViewBuilder
    private var said: some View {
        switch store.phase {
        case .idle: ask(failure: nil)
        case .failed(let message): ask(failure: message)
        case .analyzing:
            SteelSentence(String(localized: "Je relis tes séances"), size: 26)
            SteelReading(since: nil, lines: Self.reading, pace: 3).padding(.top, SharpitSpacing.md)
        case .asking(let result):
            if !result.summary.isEmpty { Text(result.summary).steelProse().padding(.bottom, 18) }
            SteelAdjustQuestions(items: result.questions ?? []) { picked in Task { await store.answer(picked) } }
            SteelSoftButton(String(localized: "Passer")) { Task { await store.skipQuestions() } }.padding(.top, SharpitSpacing.lg)
        case .ready(let result, let kept), .applying(let result, let kept): offer(result, kept: kept)
        }
    }

    private static let reading: [SteelReading.Line] = [
        ("figure.run", .copper, String(localized: "Lecture de tes séances récentes")), ("calendar", .indigo, String(localized: "Comparaison prévu et réalisé")),
        ("bolt.fill", .moss, String(localized: "Lecture de ta forme")), ("bandage.fill", .rose, String(localized: "Prise en compte des blessures")),
        ("slider.horizontal.3", .azure, String(localized: "Choix des ajustements")),
    ]

    private func ask(failure: String?) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            SteelSentence(String(localized: "Qu’est-ce qui a changé ?"), size: 26)
            SteelTellField(
                prompt: String(localized: "Raconte-moi"),
                wishes: [String(localized: "Je suis fatigué"), String(localized: "Je manque de temps"), String(localized: "J’ai mal quelque part"), String(localized: "J’ai raté une séance")],
                text: $store.focus
            )
            .padding(.top, SharpitSpacing.md)
            Text("Je te propose des changements, tu gardes ceux que tu veux.")
                .font(SteelType.note).foregroundStyle(SharpitColor.slate).padding(.top, SharpitSpacing.md)
            if let failure { Text(failure).font(SteelType.label).padding(.top, SharpitSpacing.md) }
        }
    }

    // MARK: - What it offers

    private func offer(_ result: V1AdaptPlanResult, kept: Set<Int>) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            SteelSentence(result.changes.isEmpty ? String(localized: "Rien à changer.") : kept.isEmpty ? String(localized: "Rien ne change.") : PlanAdjustWords.count(kept.count), size: 26)
                .contentTransition(.numericText())
            Text(result.summary.isEmpty ? String(localized: "Tes séances prévues tiennent compte de ce que tu as fait.") : result.summary).steelProse().padding(.top, SharpitSpacing.xs)
            VStack(spacing: 0) {
                ForEach(Array(result.changes.enumerated()), id: \.offset) { index, change in
                    SteelPickRow(
                        sport: change.type ?? .other, name: change.title ?? change.type?.label ?? String(localized: "Séance prévue"), when: PlanAdjustWords.when(change),
                        detail: change.reason, isKept: kept.contains(index), isGone: change.action == .remove
                    ) { withAnimation(.snappy) { store.toggle(index) } }
                }
            }
            .padding(.top, SharpitSpacing.md)
            if let failure = store.applyError { Text(failure).font(SteelType.label).padding(.top, SharpitSpacing.md) }
            if !result.changes.isEmpty {
                SteelSoftButton(String(localized: "Recommencer"), symbol: "arrow.counterclockwise") { withAnimation(.smooth) { store.reset() } }
                    .disabled(isApplying).padding(.top, SharpitSpacing.lg)
            }
        }
    }

    private var isApplying: Bool { if case .applying = store.phase { true } else { false } }

    @ViewBuilder
    private var actions: some View {
        switch store.phase {
        case .idle where !store.needsPro, .failed:
            Button("Voir ce que tu proposes") { Task { await store.start() } }.buttonStyle(.steelTempered)
        case .ready(let result, let kept), .applying(let result, let kept):
            if result.changes.isEmpty {
                Button("Terminé") {
                    store.reset()
                    dismiss()
                }
                .buttonStyle(.steelTempered)
            } else {
                Button { Task { await apply() } } label: {
                    if isApplying { ProgressView().tint(SharpitColor.primaryForeground) } else { Text(PlanAdapterReadout.apply(kept.count)) }
                }
                .buttonStyle(.steelTempered).disabled(kept.isEmpty || isApplying)
            }
        default: EmptyView()
        }
    }

    private func apply() async {
        guard let count = await store.apply() else { return }
        toasts?.show(
            count == 1 ? String(localized: "Une modification appliquée au plan") : String(localized: "\(count) modifications appliquées au plan"),
            symbol: "slider.horizontal.3", tone: .success, autoDismissAfter: 3
        )
        onChanged()
        dismiss()
    }
}

enum PlanAdjustWords {
    static func count(_ count: Int) -> String {
        count == 1 ? String(localized: "Je change une séance.") : String(localized: "Je change \(count) séances.")
    }

    /// « Raccourcie » is not said: the server only names what becomes of the session.
    static func when(_ change: V1AdaptChange) -> String {
        let verb = switch change.action {
        case .add: String(localized: "Ajoutée")
        case .modify: String(localized: "Modifiée")
        case .remove: String(localized: "Supprimée")
        }
        let day = change.date.flatMap(TrainingDayId.date)?.formatted(.dateTime.weekday(.wide).day().month(.wide).locale(AppLanguage.locale))
        let minutes = change.action == .remove ? nil : change.durationMin.flatMap { $0 > 0 ? SteelWords.duration(Int($0.rounded())) : nil }
        return [verb, day, minutes].compactMap(\.self).joined(separator: ", ")
    }
}

/// The coach's questions, answered in a touch each; the last answer asks it again.
private struct SteelAdjustQuestions: View {
    let items: [CoachQuestions.Item]
    let answer: ([Int: String]) -> Void
    @State private var picked: [Int: String] = [:]

    var body: some View {
        VStack(alignment: .leading, spacing: 28) {
            ForEach(Array(items.enumerated()), id: \.offset) { index, item in
                VStack(alignment: .leading, spacing: 2) {
                    SteelSentence(item.question, size: 19)
                    ForEach(item.choices, id: \.self) { choice in
                        let isChosen = picked[index] == choice
                        Button {
                            withAnimation(.snappy(duration: 0.2)) { picked[index] = choice }
                            if picked.count == items.count { answer(picked) }
                        } label: {
                            SteelItem(choice, mark: SteelEngraving(mark: .symbol(isChosen ? "checkmark.circle.fill" : "circle"), ink: .moss, isLit: isChosen, size: 24), isStrong: isChosen)
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(isChosen ? .isSelected : [])
                    }
                }
            }
        }
    }
}
