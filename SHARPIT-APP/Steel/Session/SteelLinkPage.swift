import SwiftUI

/// « Laquelle est-ce ? »: the activities a session could have been done as, the likeliest first.
struct SteelLinkPage: View {
    let item: V1PlannedSessionItem
    let onLinked: () -> Void
    @State private var store: SessionLinkStore

    init(item: V1PlannedSessionItem, desk: SteelSessionDesk, onLinked: @escaping () -> Void) {
        self.item = item
        self.onLinked = onLinked
        _store = State(initialValue: SessionLinkStore(
            sessionId: item.id, referenceDate: item.date, activities: desk.activities, linker: desk.sessions, tokenProvider: desk.tokenProvider
        ))
    }

    var body: some View {
        let name = SteelSessionReading.titled(item.title, sport: item.activityType).name
        let found = Self.ranked(store.candidates, like: item)
        SteelLeaf(small: String(localized: "\(name), prévu \(SteelWords.inline(SteelWords.date(item.date)))")) {
            SteelSentence(lead(found), size: 26).padding(.top, SharpitSpacing.xs)
            if case .failed(let reason) = store.phase {
                Text(reason).font(SteelType.label).foregroundStyle(SharpitColor.slate).padding(.top, SharpitSpacing.sm)
                if found.isEmpty {
                    SteelSoftButton(String(localized: "Réessayer")) { Task { await store.load() } }.padding(.top, SharpitSpacing.md)
                }
            }
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(found.enumerated()), id: \.element.id) { index, candidate in
                    Button { link(candidate) } label: { row(candidate, isLikeliest: index == 0 && looksLike(candidate)) }.buttonStyle(.plain)
                }
            }
            .opacity(store.phase == .linking ? 0.5 : 1)
            .allowsHitTesting(store.phase != .linking)
            .padding(.top, SharpitSpacing.sm)
            if let first = found.first, looksLike(first), found.count > 1 {
                Text("La première ressemble le plus à ce qui était prévu.").font(SteelType.label).foregroundStyle(SharpitColor.slate).padding(.top, SharpitSpacing.lg)
            }
        }
        .task { await store.load() }
    }

    private func lead(_ found: [SessionLinkCandidate]) -> String {
        switch store.phase {
        case .loading: String(localized: "Je cherche tes activités")
        case .ready where found.isEmpty: String(localized: "Rien de fait la veille, ce jour-là ni le lendemain.")
        case .failed where found.isEmpty: String(localized: "Je n’y arrive pas.")
        default: String(localized: "Laquelle est-ce ?")
        }
    }

    private func looksLike(_ candidate: SessionLinkCandidate) -> Bool { candidate.sport == item.activityType.label }

    private func row(_ candidate: SessionLinkCandidate, isLikeliest: Bool) -> some View {
        HStack(spacing: 14) {
            SteelEngraving(mark: .symbol(V1ActivityType(sportLabel: candidate.sport).steelSymbol), ink: V1ActivityType(sportLabel: candidate.sport).steelInk, isLit: isLikeliest).frame(width: 44)
            VStack(alignment: .leading, spacing: 1) {
                Text(candidate.title).font(SteelType.font(isLikeliest ? 24 : 19, weight: isLikeliest ? .medium : .regular)).tracking(-0.6)
                Text([candidate.dayLabel, candidate.durationLabel].compactMap(\.self).joined(separator: ", "))
                    .font(SteelType.font(13, relativeTo: .subheadline)).foregroundStyle(SharpitColor.slate)
            }
            Spacer(minLength: 0)
        }
        .multilineTextAlignment(.leading)
        .frame(minHeight: isLikeliest ? 84 : 66)
        .padding(.leading, -5)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }

    private func link(_ candidate: SessionLinkCandidate) {
        Task { if await store.link(candidate) { onLinked() } }
    }

    /// The sport asked for first, each group keeping the closest day first.
    static func ranked(_ candidates: [SessionLinkCandidate], like item: V1PlannedSessionItem) -> [SessionLinkCandidate] {
        let sport = item.activityType.label
        return candidates.filter { $0.sport == sport } + candidates.filter { $0.sport != sport }
    }
}
