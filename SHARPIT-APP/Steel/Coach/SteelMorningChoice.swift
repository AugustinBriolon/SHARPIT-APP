import Foundation

/// The lengths today's session can take: those the server worked out, then the plan's own. Nil when there is
/// only the change advised to take or to leave (strength, work added at the same length, an older server).
nonisolated struct SteelMorningChoice: Equatable, Sendable {
    struct Option: Equatable, Sendable {
        var minutes: Int
        var steps: [V1SessionShapes.Step]
        /// The day's effort once it is done.
        var strain: Double?
        /// Nil on the session as planned.
        var work: Work?
    }

    /// The hard part, or the intensity, before and after.
    struct Work: Equatable, Sendable {
        var from: String
        var to: String

        /// The server opens its summary on it: « 2 × 10 min tempo → 2 × 6 min tempo · 55 → 47 min ».
        init?(summary: String?) {
            let sides = summary?.components(separatedBy: " · ").first?.components(separatedBy: " → ") ?? []
            guard sides.count == 2 else { return nil }
            (from, to) = (sides[0], sides[1])
        }
    }

    /// Shortest first; the last is the session as planned.
    let options: [Option]
    let planned: Int
    let advised: Int

    init?(_ proposal: V1TodayMorningProposal) {
        guard let planned = proposal.from.durationMin, let steps = proposal.shapes?.from, !steps.isEmpty else { return nil }
        let shorter = (proposal.lengths ?? []).filter { $0.durationMin < planned && !$0.steps.isEmpty }.sorted { $0.durationMin < $1.durationMin }
        guard let longest = shorter.last else { return nil }
        options = shorter.map { .init(minutes: $0.durationMin, steps: $0.steps, strain: $0.strain, work: .init(summary: $0.summary)) } + [.init(minutes: planned, steps: steps, strain: proposal.from.strain)]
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

/// Why today's session is changed, said as a coach would: what was seen, its proof, what is done about it.
nonisolated struct SteelMorningCause: Equatable, Sendable {
    enum Kind: Equatable, Sendable { case beside, night, fatigue, recovery, ready }

    let kind: Kind
    let title: String
    /// The measure behind it, against the athlete's own; nil when the title holds it.
    let proof: String?
    /// What the coach does about it, in the server's words.
    let answer: String?

    init(_ proposal: V1TodayMorningProposal, recovery: Int?) {
        let first = SteelDayReading.firstSentence(proposal.why)
        let rest = proposal.why.dropFirst(first.count).trimmingCharacters(in: .whitespaces)
        let off = (proposal.evidence ?? []).filter { $0.status != .good }
        func isOff(_ key: String) -> Bool { off.contains { $0.key == key } }
        answer = rest.isEmpty ? nil : rest
        // What was done beside the plan is told with its minutes; the body's own reasons hold no figure.
        if first.contains(where: \.isNumber) {
            (kind, title, proof) = (.beside, first, nil)
        } else if proposal.direction == .up {
            (kind, title, proof) = (.ready, String(localized: "Tu as bien récupéré."), nil)
        } else {
            kind = isOff("SLEEP") ? .night : isOff("FATIGUE") ? .fatigue : .recovery
            title = switch kind {
            case .night: String(localized: "Ta nuit a été courte.")
            case .fatigue: String(localized: "La fatigue de tes séances s’accumule.")
            default: recovery.map { String(localized: "Ta récupération est à \($0) : trop juste pour tout faire.") } ?? String(localized: "Tu n’as pas tout récupéré.")
            }
            let said = off.compactMap(Self.proof)
            proof = said.isEmpty ? nil : said.prefix(2).joined(separator: " ")
        }
    }

    /// Two words for Jour's ring.
    func lead(recovery: Int?) -> String {
        switch kind {
        case .beside: String(localized: "Grosse journée,")
        case .night: String(localized: "Nuit courte,")
        case .fatigue: String(localized: "Fatigue haute,")
        case .recovery: recovery.map { String(localized: "Récup à \($0),") } ?? String(localized: "Récup juste,")
        case .ready: String(localized: "Tu es en forme,")
        }
    }

    private static func proof(_ signal: V1BodySignal) -> String? {
        func usual(_ value: Double?) -> String? { value.map { BodySignalReadout.figure($0, key: signal.key) } }
        switch signal.key {
        case "SLEEP": return String(localized: "Tu as dormi \(signal.value).")
        case "RESTING_HR":
            return usual(signal.high).map { String(localized: "Ton cœur au repos bat à \(signal.value), contre \($0) au plus d’habitude.") }
        case "HRV_TREND": return usual(signal.low).map { String(localized: "Ta variabilité cardiaque baisse depuis une semaine : \(signal.value), contre \($0) au moins d’habitude.") }
        case "HRV_NIGHT": return usual(signal.low).map { String(localized: "Ta variabilité cardiaque de la nuit est basse : \(signal.value), contre \($0) au moins d’habitude.") }
        case "HARD_WORK": return String(localized: "Tes séances dures sont trop rapprochées.")
        default: return nil
        }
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
    /// The morning's recovery, out of 100.
    var recovery: Int?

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
