import SwiftUI

/// A race cut in its legs: the milled track holding each at its true length, then their names and times.
struct SteelLegsTrack: View {
    struct Leg: Identifiable, Equatable {
        var id: Int
        /// Nil for a transition.
        var sport: V1ActivityType?
        var name: String
        var seconds: Double
        var note: String?
        /// Its own recording, that its row opens.
        var activityId: String?
    }

    let legs: [Leg]
    /// The leg the page reads, and those it can.
    var picked: Int?
    var pickable: Set<Int> = []
    var pick: (Int) -> Void = { _ in }
    var open: ((String) -> Void)?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            SteelTrack(parts: legs.map { .init(amount: $0.seconds, color: ($0.sport?.steelInk.color ?? SharpitColor.slate).opacity(picked == nil || picked == $0.id ? 1 : 0.3)) }, height: 34)
            VStack(spacing: 0) { ForEach(legs) { row($0).opacity(picked == nil || pickable.contains($0.id) ? 1 : 0.45) } }
        }
    }

    @ViewBuilder
    private func row(_ leg: Leg) -> some View {
        if pickable.contains(leg.id) {
            Button { pick(leg.id) } label: { item(leg).opacity(picked == nil || picked == leg.id ? 1 : 0.45) }
                .buttonStyle(.plain)
                .accessibilityAddTraits(picked == leg.id ? .isSelected : [])
                .accessibilityHint("Lit toute la page pour ce sport")
        } else if let id = leg.activityId, let open {
            Button { open(id) } label: { item(leg, opens: true) }.buttonStyle(.plain)
        } else {
            item(leg)
        }
    }

    private func item(_ leg: Leg, opens: Bool = false) -> some View {
        SteelItem(leg.name, RaceTime.clock(leg.seconds), note: leg.note, mark: SteelEngraving(
            mark: .symbol(leg.sport?.steelSymbol ?? "arrow.right"), ink: leg.sport?.steelInk ?? .copper, isLit: leg.sport != nil, size: 24
        ), opens: opens)
        .environment(\.steelIsLastRow, leg.id == legs.last?.id)
    }
}
