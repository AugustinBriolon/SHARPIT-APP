import SwiftUI

/// The past conversations, found by their name, and what is left of the day's questions.
struct SteelTalksPage: View {
    let store: SteelCoachStore
    @State private var query = ""
    @State private var leaving: CoachConversationSummary?
    @State private var isAskingPro = false
    @Environment(ProStore.self) private var pro: ProStore?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        SteelLeaf(small: String(localized: "Tes conversations")) {
            switch store.history.phase {
            case .loading: SteelSentence(String(localized: "Je les retrouve"), size: 26).padding(.top, SharpitSpacing.md)
            case .failed(let message):
                SteelWordFlow {
                    SteelSentence(String(localized: "Je n’arrive pas à les lire,"), size: 26)
                    GlassWord(String(localized: "réessayer ?")) { Task { await store.history.load() } }
                }
                .padding(.top, SharpitSpacing.md)
                Text(message).font(SteelType.note).foregroundStyle(SharpitColor.slate).padding(.top, SharpitSpacing.xs)
            case .loaded(let talks): list(talks)
            }
            if let failure = store.history.deletionFailure { Text(failure).font(SteelType.label).foregroundStyle(SharpitColor.slate).padding(.top, SharpitSpacing.md) }
            left.padding(.top, SharpitSpacing.xl)
        }
        .confirmationDialog("Supprimer cette conversation ?", isPresented: Binding(get: { leaving != nil }, set: { if !$0 { leaving = nil } }), titleVisibility: .visible, presenting: leaving) { talk in
            Button("Supprimer", role: .destructive) { Task { await store.history.delete(talk) } }
            Button("Annuler", role: .cancel) {}
        } message: { Text($0.title) }
        .sheet(isPresented: $isAskingPro) { if let pro { SteelProPage(store: pro) } }
        .task { await store.history.load() }
        .task { await store.talk.refreshQuota(force: true) }
    }

    @ViewBuilder
    private func list(_ talks: [CoachConversationSummary]) -> some View {
        if talks.isEmpty {
            SteelSentence(String(localized: "On n’a pas encore parlé."), size: 26).padding(.top, SharpitSpacing.md)
        } else {
            HStack(spacing: 12) {
                Image(systemName: "magnifyingglass").font(.system(size: 17, weight: .medium)).accessibilityHidden(true)
                TextField("Cherche une conversation", text: $query, prompt: Text("Cherche une conversation").foregroundStyle(SteelColor.prompt)).font(SteelType.label).submitLabel(.search)
            }
            .padding(.horizontal, 20).frame(minHeight: 54)
            .steelTile()
            .padding(.top, SharpitSpacing.md)
            let groups = SteelCoachReading.groups(talks, matching: query)
            if groups.isEmpty { Text("Aucune conversation à ce nom.").font(SteelType.label).foregroundStyle(SharpitColor.slate).padding(.top, SharpitSpacing.lg) }
            ForEach(groups, id: \.name) { group in
                SteelHead(title: group.name).padding(.top, SharpitSpacing.lg)
                ForEach(group.talks) { row($0) }
            }
        }
    }

    private func row(_ talk: CoachConversationSummary) -> some View {
        let isOpen = talk.id == store.talk.conversationId
        return Button {
            Task {
                // An answer being written keeps its own conversation: the page says so by staying.
                if isOpen { dismiss() } else if await store.talk.open(conversationId: talk.id) { dismiss() }
            }
        } label: {
            SteelItem(talk.title.isEmpty ? String(localized: "Sans titre") : talk.title, isStrong: isOpen)
        }
        .buttonStyle(.plain)
        .disabled(store.talk.isReplying && !isOpen)
        .contextMenu { SharpitDeleteMenuButton { leaving = talk } }
        .accessibilityAction(named: "Supprimer") { leaving = talk }
        .accessibilityAddTraits(isOpen ? .isSelected : [])
    }

    // MARK: - What is left

    @ViewBuilder
    private var left: some View {
        if let quota = store.talk.quota {
            if quota.dailyQuestions == 0 {
                SteelWordFlow {
                    SteelSentence(String(localized: "Me parler, c’est avec"), size: 22)
                    GlassWord("SharpIt Pro.", size: 22) { isAskingPro = true }
                }
            } else {
                let count = max(0, quota.remainingQuestions)
                SteelWhy(
                    lead: String(localized: "Il te reste"), word: count == 1 ? String(localized: "1 question.") : String(localized: "\(count) questions."),
                    reasons: [
                        (String(localized: "\(quota.dailyQuestions) questions par jour"), String(localized: "Chacune revient 24 heures après avoir été posée.")),
                        quota.retryAfterSeconds.map { (String(localized: "Prochaine question"), CoachQuotaReadout.eta($0)) },
                    ].compactMap(\.self), size: 22
                )
            }
        }
    }
}
