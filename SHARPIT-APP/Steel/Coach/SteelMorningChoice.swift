import Foundation

/// The lengths today's session can take: those the server worked out, then the plan's own. Nil when there is
/// only the change advised to take or to leave (strength, work added at the same length, an older server).
nonisolated struct SteelMorningChoice: Equatable, Sendable {
    struct Option: Equatable, Sendable {
        var minutes: Int
        var steps: [V1SessionShapes.Step]
        /// The day's effort once it is done.
        var strain: Double?
    }

    /// Shortest first; the last is the session as planned.
    let options: [Option]
    let planned: Int
    let advised: Int

    init?(_ proposal: V1TodayMorningProposal) {
        guard let planned = proposal.from.durationMin, let steps = proposal.shapes?.from, !steps.isEmpty else { return nil }
        let shorter = (proposal.lengths ?? []).filter { $0.durationMin < planned && !$0.steps.isEmpty }.sorted { $0.durationMin < $1.durationMin }
        guard let longest = shorter.last else { return nil }
        options = shorter.map { .init(minutes: $0.durationMin, steps: $0.steps, strain: $0.strain) } + [.init(minutes: planned, steps: steps, strain: proposal.from.strain)]
        self.planned = planned
        advised = proposal.advisedMin ?? proposal.to.durationMin ?? longest.durationMin
    }

    func option(near minutes: Double) -> Option {
        options.min { abs(Double($0.minutes) - minutes) < abs(Double($1.minutes) - minutes) } ?? options[0]
    }

    /// One length up or down, for a finger that cannot drag.
    func next(to minutes: Int, isLonger: Bool) -> Int {
        (isLonger ? options.first { $0.minutes > minutes } : options.last { $0.minutes < minutes })?.minutes ?? minutes
    }

    /// Where the day's effort falls against what the body can take.
    static func word(for strain: Double, in zone: ClosedRange<Double>) -> String {
        if strain > zone.upperBound { return String(localized: "au-dessus de ta zone") }
        return strain < zone.lowerBound ? String(localized: "sous ta zone") : String(localized: "dans ta zone")
    }

    /// The length the coach has just set, in its last answer.
    static func suggested(in messages: [CoachMessage]) -> Int? {
        guard let last = messages.last, last.role == .assistant else { return nil }
        let set = last.parts?.last { $0["type"]?.string == CoachCards.morningLengthToolType && $0["output"]?["ok"] == .bool(true) }
        return set?["output"]?["durationMin"]?.number.map { Int($0) }
    }
}

/// Today's change of plan as the app shows it, waiting or decided: read live from the day.
struct SteelDayOffer: Equatable {
    var proposal: V1TodayMorningProposal
    /// The session it changes, as the plan names it.
    var name: String
    var hour: Double?
    /// The effort the body can take today.
    var zone: ClosedRange<Double>?

    var isEasier: Bool { proposal.direction == .down }

    /// Once its hour has come there is nothing left to change: Jour asks whether it is done.
    nonisolated static func isOpen(hour: Double?, now: Double) -> Bool { hour.map { $0 > now } ?? true }

    /// « 30 min au lieu de 40 min », or that it stays as planned.
    var said: String {
        guard proposal.isAccepted == true else { return String(localized: "Gardée comme prévu") }
        guard let now = proposal.to.durationMin, let was = proposal.from.durationMin, was != now else {
            return isEasier ? String(localized: "Allégée dans ton plan") : String(localized: "Renforcée dans ton plan")
        }
        return String(localized: "\(SteelWords.duration(now)) au lieu de \(SteelWords.duration(was))")
    }
}

/// What the coach shows of today, and how it is answered.
struct SteelCoachDay {
    /// Still to be answered.
    var offer: SteelDayOffer?
    /// Answered today, and still open to another answer.
    var decided: SteelDayOffer?
    /// Not had on screen yet in the coach: it opens a conversation of its own.
    var isNew = false
    var seen: () -> Void = {}
    var settle: (MorningAnswer) -> Void = { _ in }
}
