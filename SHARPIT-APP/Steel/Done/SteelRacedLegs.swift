import SwiftUI

/// What a race adds to a session done: its time against its aim, and its legs.
nonisolated enum SteelRace {
    /// « 40 min », or « 5 h 40, 20 min d’avance » for a session run toward an aim.
    static func length(of detail: V1ActivityDetail) -> String? {
        guard let seconds = detail.raceAnalysis?.total.seconds ?? detail.duration else { return nil }
        guard let delta = detail.raceAnalysis?.total.deltaSec else { return SteelWords.duration(Int((seconds / 60).rounded())) }
        return "\(SteelSeasonWords.time(seconds)), \(against(delta))"
    }

    /// How a race went against its aim.
    static func against(_ delta: Double) -> String {
        abs(delta) < 1 ? String(localized: "pile à l’heure")
            : delta < 0 ? String(localized: "\(SteelSeasonWords.gap(delta)) d’avance") : String(localized: "\(SteelSeasonWords.gap(delta)) de retard")
    }

    static func legs(of detail: V1ActivityDetail) -> [V1MultisportLeg] {
        (detail.raceAnalysis?.legs.map(\.multisportLeg) ?? detail.multisportLegs).filter { $0.durationSec > 0 }
    }

    /// « 90 km, 28,3 km/h, 142 battements ».
    static func note(on leg: V1MultisportLeg, sport: V1ActivityType?) -> String? {
        let metres = leg.distanceM ?? 0
        let pace: String? = switch sport {
        case _ where metres <= 0: nil
        case .swim: String(localized: "\(SteelMeasureWords.clock(leg.durationSec / metres * 100)) aux 100 m")
        case .bike: "\(SteelMeasureWords.decimal(metres / leg.durationSec * 3.6)) km/h"
        case .run: String(localized: "\(SteelMeasureWords.clock(leg.durationSec / metres * 1_000)) au kilomètre")
        default: nil
        }
        let parts = [metres > 0 ? SteelMeasureWords.kilometres(metres) : nil, pace, leg.avgHr.map { String(localized: "\(Int($0.rounded())) battements") }].compactMap(\.self)
        return parts.isEmpty ? nil : parts.joined(separator: ", ")
    }
}

struct SteelRacedLegs: View {
    let detail: V1ActivityDetail
    let doors: Namespace.ID
    let open: (String) -> Void

    var body: some View {
        let legs = SteelRace.legs(of: detail)
        VStack(alignment: .leading, spacing: 8) {
            SteelLegsTrack(legs: zip(legs, RaceLegsTimeline.segments(legs)).map { leg, segment in
                .init(
                    id: segment.id, sport: segment.sport, name: segment.isTransition ? String(localized: "Transition") : segment.label,
                    seconds: segment.durationSec, note: SteelRace.note(on: leg, sport: segment.sport), activityId: leg.sourceActivityId
                )
            }, doors: doors, open: open)
            if let analysis = detail.raceAnalysis {
                let halves = RaceAnalysisReadout.effortRows(analysis)
                if !halves.isEmpty {
                    SteelFoldedItem(name: String(localized: "Première et deuxième moitié")) {
                        VStack(alignment: .leading, spacing: 10) {
                            ForEach(halves, id: \.label) { row in
                                VStack(alignment: .leading, spacing: 0) {
                                    HStack { Text(row.label); Spacer(minLength: 8); Text(row.value).monospacedDigit() }
                                    if let note = row.note { Text(note.replacingOccurrences(of: " · ", with: ", ")).font(SteelType.caption) }
                                }
                                .accessibilityElement(children: .combine)
                            }
                        }
                    }
                }
            }
        }
    }
}
