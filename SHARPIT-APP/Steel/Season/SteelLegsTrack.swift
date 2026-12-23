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
    var doors: Namespace.ID?
    var open: ((String) -> Void)?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            SteelTrack(parts: legs.map { .init(amount: $0.seconds, color: SteelColor.poured($0.sport.map(Self.heat) ?? 0.34)) }, height: 34)
            VStack(spacing: 0) { ForEach(legs) { row($0) } }
        }
    }

    @ViewBuilder
    private func row(_ leg: Leg) -> some View {
        let item = SteelItem(leg.name, RaceTime.clock(leg.seconds), note: leg.note, mark: SteelEngraving(
            mark: .symbol(leg.sport?.steelSymbol ?? "arrow.right"), ink: leg.sport?.steelInk ?? .copper, isLit: leg.sport != nil, size: 24
        ))
        if let id = leg.activityId, let open {
            if let doors {
                Button { open(id) } label: { item }.buttonStyle(.plain).matchedTransitionSource(id: AnyHashable(id), in: doors)
            } else {
                Button { open(id) } label: { item }.buttonStyle(.plain)
            }
        } else {
            item
        }
    }

    /// One tint of the temper a sport, near its own ink.
    private static func heat(_ sport: V1ActivityType) -> Double {
        switch sport {
        case .swim: 1
        case .bike: 0.56
        case .strength: 0.79
        default: 0.7
        }
    }
}
