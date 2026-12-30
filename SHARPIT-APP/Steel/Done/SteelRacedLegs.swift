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

    /// « 1:40 en mouvement, 2:42 à l’arrêt », for a change between two sports.
    static func pause(_ leg: V1MultisportLeg) -> String? {
        guard let moving = leg.movingDurationSec, moving > 0, moving < leg.durationSec else { return nil }
        return String(localized: "\(SteelMeasureWords.clock(moving)) en mouvement, \(SteelMeasureWords.clock(leg.durationSec - moving)) à l’arrêt")
    }

    static func legs(of detail: V1ActivityDetail) -> [V1MultisportLeg] {
        let recorded = detail.multisportLegs.filter { $0.durationSec > 0 }
        let read = (detail.raceAnalysis?.legs.map(\.multisportLeg) ?? []).filter { $0.durationSec > 0 }
        // The recorded ones say more: the time moving, the climb.
        return recorded.count >= read.count ? recorded : read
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

/// The legs of a race: the one touched is what the whole page then reads.
struct SteelRacedLegs: View {
    let recording: SteelRecording
    @Binding var picked: Int?
    /// A sport the race's own recording does not hold opens its session.
    let open: (String) -> Void

    private var detail: V1ActivityDetail { recording.detail }

    var body: some View {
        let legs = SteelRace.legs(of: detail)
        VStack(alignment: .leading, spacing: 8) {
            SteelLegsTrack(legs: zip(legs, RaceLegsTimeline.segments(legs)).map { leg, segment in
                .init(
                    id: segment.id, sport: segment.sport, name: segment.isTransition ? String(localized: "Transition") : segment.label,
                    seconds: segment.durationSec, note: segment.isTransition ? SteelRace.pause(leg) : SteelRace.note(on: leg, sport: segment.sport), activityId: leg.sourceActivityId
                )
            }, picked: picked, pickable: Set(recording.legs.keys), pick: { id in withAnimation(.smooth) { picked = id == picked ? nil : id } }, open: open)
            if picked != nil { SteelSoftButton(String(localized: "Toute la course"), symbol: "arrow.uturn.backward") { withAnimation(.smooth) { picked = nil } } }
            if picked == nil, let hours = detail.raceAnalysis?.load?.recoveryHours, hours > 0 {
                SteelItem(String(localized: "À récupérer"), String(localized: "environ \(Int(hours.rounded())) h"))
            }
            if picked == nil, let analysis = detail.raceAnalysis {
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
                    .environment(\.steelIsLastRow, true)
                }
            }
        }
    }
}
