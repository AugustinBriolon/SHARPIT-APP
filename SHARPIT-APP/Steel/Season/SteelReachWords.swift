import Foundation

/// What the athlete's week cannot hold of the race, and the change that would let it, in two short pieces:
/// the widest gap, then the question that leads to their days. `short` is that gap at its race, on the line.
nonisolated struct SteelReachWords: Equatable {
    let lead: String
    let word: String
    let short: String

    init?(_ reach: V1SeasonReach, race: String) {
        guard !reach.enough, let lever = reach.lever else { return nil }
        let gaps = [
            (share: Self.share(Double(reach.now.longRideMin), Double(reach.needs.longRideMin)), lead: String(localized: "Tes journées s’arrêtent à \(Self.time(reach.now.longRideMin)) de vélo, \(race) en demande \(Self.time(reach.needs.longRideMin)),"), short: String(localized: "Sortie vélo de \(Self.time(reach.now.longRideMin)), il en faut \(Self.time(reach.needs.longRideMin))")),
            (share: Self.share(Double(reach.now.longRunMin), Double(reach.needs.longRunMin)), lead: String(localized: "Tes journées s’arrêtent à \(Self.time(reach.now.longRunMin)) de course à pied, il en faudrait \(Self.time(reach.needs.longRunMin)),"), short: String(localized: "Sortie à pied de \(Self.time(reach.now.longRunMin)), il en faut \(Self.time(reach.needs.longRunMin))")),
            (share: Self.share(reach.now.hours, reach.needs.hours), lead: String(localized: "Tes semaines tiennent \(Int(reach.now.hours.rounded())) h, \(race) en demande \(Int(reach.needs.hours.rounded())),"), short: String(localized: "\(Int(reach.now.hours.rounded())) h par semaine, il en faut \(Int(reach.needs.hours.rounded()))")),
        ]
        guard let widest = gaps.min(by: { $0.share < $1.share }) else { return nil }
        lead = widest.lead
        short = widest.short
        word = switch (lever.openWeekday, lever.sessionsPerWeek) {
        case (6, _): String(localized: "ouvrir le samedi ?")
        case (0, _): String(localized: "ouvrir le dimanche ?")
        case (_, let sessions?): String(localized: "passer à \(sessions) séances ?")
        default: String(localized: "changer tes jours ?")
        }
    }

    private static func share(_ now: Double, _ need: Double) -> Double { need > 0 ? now / need : 1 }

    private static func time(_ minutes: Int) -> String {
        minutes % 60 == 0 ? "\(minutes / 60) h" : minutes < 60 ? "\(minutes) min" : "\(minutes / 60) h \(String(format: "%02d", minutes % 60))"
    }
}
