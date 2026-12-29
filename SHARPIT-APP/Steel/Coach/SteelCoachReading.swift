import Foundation

/// What the coach may open on, read from what the app already holds.
nonisolated struct SteelCoachFacts: Equatable, Sendable {
    /// A sore place: its name and its readings, oldest first.
    struct Pain: Equatable, Sendable {
        var name: String
        var levels: [Double]
        var since: Date?
    }

    struct Session: Equatable, Sendable {
        var id: String
        var name: String
        var hour: Double?
        var isTonight: Bool { (hour ?? 0) >= 17 }
    }

    var hour: Double
    var pain: Pain?
    var nightMinutes: Double?
    var nightTarget: Double?
    /// Today's next session.
    var session: Session?
    var talksFood = true
    /// The day's verdict, in the server's own words.
    var instruction: String?
    /// Why the night changes today's session, while the proposal waits; what was answered, once it is.
    var offer: Offer?
    var answer: SteelOfferAnswer?

    struct Offer: Equatable, Sendable {
        var isEasier: Bool
        var why: String
    }
}

/// A question the athlete can send with one touch.
struct SteelCoachHint: Identifiable, Equatable {
    var text: String
    var symbol: String
    var ink: SteelInk
    var context: CoachDiscussContext?

    var id: String { text }
}

/// How an empty thread opens: a sentence, and the question its glass word sends.
struct SteelCoachOpening: Equatable {
    var lead: String
    var word: String?
    var question: String?
    var context: CoachDiscussContext?
    /// What the sentence stands on, said under it.
    var why: String?
    /// The pain going down, when that is what it speaks of.
    var curve: [Double] = []
    var curveEnds: (from: String, to: String)?

    static func == (left: Self, right: Self) -> Bool {
        left.lead == right.lead && left.word == right.word && left.question == right.question && left.why == right.why && left.curve == right.curve
    }
}

enum SteelCoachReading {
    /// One thing worth bringing up, or nothing at all: the coach never makes up a reason to talk.
    static func opening(_ facts: SteelCoachFacts) -> SteelCoachOpening {
        let week = CoachDiscuss.describe(.planning(horizonDays: 7))
        // What waits for an answer comes before anything else.
        if let offer = facts.offer {
            return SteelCoachOpening(lead: offer.isEasier ? String(localized: "On allège aujourd’hui ?") : String(localized: "On en fait un peu plus ?"), why: offer.why)
        }
        if let answer = facts.answer {
            let lead = !answer.isAccepted ? String(localized: "On garde ton plan,") : answer.isEasier ? String(localized: "C’est allégé,") : String(localized: "C’est renforcé,")
            return SteelCoachOpening(
                lead: lead, word: String(localized: "comment la faire ?"), question: String(localized: "Comment bien faire ma séance d’aujourd’hui ?"),
                context: about(.init(id: answer.sessionId, name: answer.name))
            )
        }
        if let pain = facts.pain, pain.levels.count > 2, let last = pain.levels.last, let worst = pain.levels.max(), worst >= 3, last <= 1 {
            let from = [pain.name, pain.since.map(SteelBodyWords.shortDay)].compactMap(\.self).joined(separator: ", ")
            return SteelCoachOpening(
                lead: String(localized: "Tu as moins mal,"), word: String(localized: "je relance ?"),
                question: String(localized: "\(pain.name) : la douleur est passée de \(Int(worst)) à \(Int(last)) sur 10. On peut relancer ?"), context: week,
                curve: pain.levels, curveEnds: (from, String(localized: "\(Int(last)) sur 10"))
            )
        }
        if let session = facts.session, let slept = facts.nightMinutes, let target = facts.nightTarget, target - slept >= 60 {
            let night = SteelWords.duration(Int(slept))
            return SteelCoachOpening(
                lead: String(localized: "Ta nuit a été courte,"), word: String(localized: "on allège ?"),
                question: String(localized: "J’ai dormi \(night). On allège ma séance d’aujourd’hui ?"), context: about(session),
                why: String(localized: "\(night) sur \(SteelWords.duration(Int(target))), et \(session.name) aujourd’hui.")
            )
        }
        if let session = facts.session {
            return SteelCoachOpening(
                lead: "\(session.name)" + (session.hour.map { " \(SteelWords.at) \(SteelWords.clock($0))" } ?? "") + ",", word: String(localized: "comment la faire ?"),
                question: String(localized: "Comment bien faire ma séance d’aujourd’hui ?"), context: about(session), why: facts.instruction
            )
        }
        return SteelCoachOpening(lead: String(localized: "Dis-moi tout."), why: facts.instruction)
    }

    static func hints(_ facts: SteelCoachFacts) -> [SteelCoachHint] {
        let week = CoachDiscuss.describe(.planning(horizonDays: 7))
        var hints: [SteelCoachHint] = []
        if let session = facts.session {
            hints.append(.init(text: facts.hour < 12 ? String(localized: "Je suis fatigué ce matin") : String(localized: "Je suis fatigué aujourd’hui"), symbol: "moon.zzz.fill", ink: .sky, context: about(session)))
            hints.append(.init(text: session.isTonight ? String(localized: "J’ai 30 minutes ce soir") : String(localized: "J’ai 30 minutes aujourd’hui"), symbol: "stopwatch.fill", ink: .copper, context: about(session)))
            if facts.talksFood { hints.append(.init(text: String(localized: "Que manger avant ma séance ?"), symbol: "fork.knife", ink: .flame, context: about(session))) }
        } else {
            hints.append(.init(text: String(localized: "Je suis fatigué cette semaine"), symbol: "moon.zzz.fill", ink: .sky, context: week))
            if facts.talksFood { hints.append(.init(text: String(localized: "Que manger aujourd’hui ?"), symbol: "fork.knife", ink: .flame, context: CoachDiscuss.describe(.nutrition(trainingDayId: TrainingDayId.today())))) }
        }
        hints.append(.init(text: String(localized: "Ajuste ma semaine"), symbol: "calendar", ink: .moss, context: week))
        hints.append(.init(text: String(localized: "Comment va ma forme ?"), symbol: "chart.line.uptrend.xyaxis", ink: .plum, context: CoachDiscuss.describe(.today)))
        return hints
    }

    /// The thread is about today's proposal: begun from it, or left on the message that announced it.
    nonisolated static func speaksOfOffer(_ messages: [CoachMessage], on day: String) -> Bool {
        if let first = messages.first(where: { $0.role == .user })?.context, first.target == .morningBrief(trainingDayId: day) { return true }
        return messages.last.map { CoachInboxAction.isMorning($0, on: day) } ?? false
    }

    private static func about(_ session: SteelCoachFacts.Session) -> CoachDiscussContext {
        CoachDiscussContext(target: .plannedSession(sessionId: session.id), label: session.name)
    }

    /// The shipped readouts join their parts with a dot; here a comma does it.
    nonisolated static func plain(_ line: String) -> String { line.replacingOccurrences(of: " · ", with: ", ") }

    // MARK: - An answer

    /// The most a first sentence may hold to be said large.
    nonisolated static let longestLead = 56

    enum Lead: Equatable {
        /// Still being written: whether it is short enough is not known yet.
        case waiting
        case none
        case said(String, rest: String)
    }

    /// The answer's first sentence, said large when it is short. While it is written nothing is shown until
    /// it is known: words would otherwise change size under the eyes.
    nonisolated static func lead(of text: String, isStreaming: Bool) -> Lead {
        let said = text.drop { $0.isWhitespace }
        guard let first = said.first, !"#-*>|`".contains(first) else { return said.isEmpty && isStreaming ? .waiting : .none }
        // « 1. » opens a list, « 6 h 36 » a sentence.
        if said.prefix(while: \.isNumber).count > 0, said.drop(while: \.isNumber).hasPrefix(".") { return .none }
        var index = said.startIndex, count = 0
        while index < said.endIndex {
            let letter = said[index], next = said.index(after: index)
            if letter.isNewline { return .said(String(said[..<index]), rest: String(said[next...]).trimmingCharacters(in: .whitespacesAndNewlines)) }
            if letter == "*" || letter == "`" || letter == "|" || letter == "[" { return .none }
            count += 1
            if count > longestLead { return .none }
            if ".!?".contains(letter) {
                if next == said.endIndex {
                    if isStreaming { return .waiting }
                    return .said(String(said), rest: "")
                }
                if said[next].isWhitespace { return .said(String(said[...index]), rest: String(said[next...]).trimmingCharacters(in: .whitespacesAndNewlines)) }
            }
            index = next
        }
        return isStreaming ? .waiting : .said(String(said).trimmingCharacters(in: .whitespacesAndNewlines), rest: "")
    }

    // MARK: - A session the coach draws

    /// The line of a session's steps. Metres take what the session has left of its time; a step whose length
    /// stays unknown draws nothing.
    nonisolated static func shape(of steps: CoachWorkout.Endurance?, minutes: Double?, effort: (String?) -> Double) -> [SteelSession.Stretch]? {
        guard let blocks = steps?.blocks, !blocks.isEmpty else { return nil }
        let all = blocks.flatMap { block in (0..<min(60, block.repeats)).flatMap { _ in block.steps } }
        let timed = all.reduce(0) { $0 + ($1.minutes ?? 0) * 60 }
        let metres = all.reduce(0) { $0 + ($1.minutes == nil ? $1.meters ?? 0 : 0) }
        let pace = minutes.flatMap { metres > 0 && $0 * 60 > timed ? ($0 * 60 - timed) / metres : nil }
        let shape = all.map { step in
            SteelSession.Stretch(
                seconds: step.minutes.map { $0 * 60 } ?? step.meters.flatMap { metres in pace.map { metres * $0 } } ?? 0,
                effort: heat(of: step, effort: effort)
            )
        }
        return shape.allSatisfy { $0.seconds > 0 } ? shape.map { .init(seconds: max(60, $0.seconds), effort: $0.effort) } : nil
    }

    private nonisolated static func heat(of step: CoachWorkout.Step, effort: (String?) -> Double) -> Double {
        switch step.kind {
        case "warmup": 0.38
        case "cooldown", "recovery": 0.32
        case "rest": 0.28
        default: effort(step.effort)
        }
    }

    /// The prescription a proposal carries, read from its own part.
    nonisolated static func prescription(in part: JSONValue?) -> (steps: CoachWorkout.Endurance?, minutes: Double?) {
        let input = part?["input"]
        let steps = input?["endurancePrescription"].flatMap { try? JSONEncoder().encode($0) }.flatMap { try? JSONDecoder().decode(CoachWorkout.Endurance.self, from: $0) }
        return (steps, input?["durationMin"]?.number)
    }

    // MARK: - Past conversations

    struct Group: Equatable {
        let name: String
        let talks: [CoachConversationSummary]
    }

    static func groups(_ talks: [CoachConversationSummary], matching query: String, now: Date = .now, calendar: Calendar = .current) -> [Group] {
        let asked = query.trimmingCharacters(in: .whitespaces)
        let kept = talks.filter { asked.isEmpty || $0.title.localizedStandardContains(asked) }.sorted { $0.updatedAt > $1.updatedAt }
        let today = calendar.startOfDay(for: now), week = calendar.date(byAdding: .day, value: -6, to: today) ?? today
        return [
            Group(name: String(localized: "Aujourd’hui"), talks: kept.filter { $0.updatedAt >= today }),
            Group(name: String(localized: "Cette semaine"), talks: kept.filter { $0.updatedAt < today && $0.updatedAt >= week }),
            Group(name: String(localized: "Plus tôt"), talks: kept.filter { $0.updatedAt < week }),
        ].filter { !$0.talks.isEmpty }
    }
}
