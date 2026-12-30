import Foundation

/// What the ring says for one hour of the day: a small line, a sentence whose last words are glass,
/// and why. Everything in it comes from the day's own data.
nonisolated struct SteelDaySentence: Equatable, Sendable {
    enum Action: Equatable, Sendable {
        case openSession(String)
        case openWeek, openSleep, openFood, openSources, openRace, openStatus
        /// The night proposes to change today's session.
        case answerProposal
        /// The morning calls for less than the session asks, and nothing was proposed: its id.
        case ease(String)
    }

    var small: String
    var lead: String
    var word: String
    var why: String?
    var action: Action
    /// Stands where the hour does, once there is no hour to say.
    var symbol: String?
    /// The coach's own question: its mark stands over it.
    var isAsked = false
    /// Said of an answer just given, which can be taken back here.
    var canUndo = false

    /// The session it speaks of; empty when it speaks of something else.
    var sessionId: String { if case .openSession(let id) = action { id } else { "" } }
}

/// What the morning's verdict asks of a hard session: nothing, to go easy, or to rest.
nonisolated enum SteelDayStance: Equatable, Sendable {
    case free, easy, rest

    init(_ code: VerdictStateCode?) {
        self = switch code {
        case .recover: .rest
        case .caution, .trainEasy: .easy
        default: .free
        }
    }
}

/// Everything the sentence is read from.
nonisolated struct SteelDayFacts: Equatable, Sendable {
    var sessions: [SteelSession] = []
    var status: ActivityStatusId = .active
    var race: String?
    /// What the night proposes for one of today's sessions, and what was answered.
    var proposal: V1TodayMorningProposal?
    var decided: V1TodayMorningProposal?
    var hasJustDecided = false
    /// The morning's recovery, out of 100.
    var recovery: Int?
    var instruction: String?
    var stance = SteelDayStance.free
    /// What holds the athlete back this morning, in a few words: « Nuit trop courte ».
    var cause: String?
    /// Calories left to eat today, nil without a goal.
    var caloriesLeft: Int?
    /// Tonight's bedtime, in hours after midnight; past midnight it goes over 24.
    var bedtime: Double?
    /// This morning's wake-up, in hours after midnight.
    var wake: Double?
    var isWaitingForData = false
    /// The day is over: it is told, nothing in it is asked for.
    var isPast = false
    var strain: Double?
    var eaten: Int?

    /// The hours the ring covers: from waking up to going to bed.
    var hours: ClosedRange<Double> {
        let start = min(11, max(4, wake ?? 7))
        return start...max(start + 10, bedtime ?? 23)
    }

    func share(of hour: Double) -> Double {
        min(1, max(0, (hour - hours.lowerBound) / (hours.upperBound - hours.lowerBound)))
    }

    func hour(atShare share: Double) -> Double {
        hours.lowerBound + share * (hours.upperBound - hours.lowerBound)
    }
}

nonisolated enum SteelDayReading {
    /// `now` is the clock's hour, nil on another day than today.
    static func sentence(for facts: SteelDayFacts, at hour: Double, now: Double? = nil) -> SteelDaySentence {
        let small = SteelWords.clock(hour)
        if facts.isWaitingForData {
            return .init(
                small: String(localized: "Bienvenue"), lead: String(localized: "Je t’attends,"),
                word: String(localized: "relie ta montre."), why: String(localized: "Une nuit suffit pour commencer."),
                action: .openSources
            )
        }
        if hour >= facts.hours.upperBound, now.map({ $0 >= facts.hours.upperBound }) ?? facts.isPast { return closed(facts, at: hour) }
        if let now, now < facts.hours.lowerBound, hour <= facts.hours.lowerBound, facts.wake == nil {
            return .init(
                small: String(localized: "C’est la nuit"), lead: String(localized: "Dors encore,"), word: String(localized: "je veille."),
                why: nil, action: .openSleep, symbol: "moon.stars.fill"
            )
        }
        if facts.isPast { return told(facts, small: small, at: hour) }
        if let held = status(facts.status, small: small) { return held }
        if let race = facts.race {
            return .init(small: small, lead: "\(race),", word: String(localized: "c’est aujourd’hui."), why: nil, action: .openRace)
        }
        let left = facts.sessions.filter { $0.state == .ahead }.sorted { ($0.hour ?? 24) < ($1.hour ?? 24) }
        let ahead = left.filter { !isOver($0, at: hour) }
        if let next = ahead.first {
            // Only of a session still to come: once its hour is there, nothing of it is left to change.
            func open(_ proposal: V1TodayMorningProposal?) -> (V1TodayMorningProposal, SteelSession)? {
                guard let proposal, let session = ahead.first(where: { $0.plannedId == proposal.sessionId }), SteelDayOffer.isOpen(hour: session.hour, now: hour) else { return nil }
                return (proposal, session)
            }
            if let (proposal, session) = open(facts.proposal) { return proposed(proposal, for: session, recovery: facts.recovery) }
            if facts.hasJustDecided, let (decided, session) = open(facts.decided) { return settled(decided, for: session) }
            if let eased = eased(next, facts: facts, small: small, at: hour) { return eased }
            return coming(next, facts: facts, small: small, at: hour, isAfterAnother: facts.sessions.contains { $0.state == .done })
        }
        // Its hour has passed and nothing says it was done: asked, never assumed.
        if let last = left.last, hour < (facts.bedtime ?? 23) - 1 {
            return .init(
                small: small, lead: "\(last.name),", word: String(localized: "c’est fait ?"), why: last.detail, action: .openSession(last.id)
            )
        }
        return settled(facts, small: small, at: hour)
    }

    /// The day is over: what it held, in place of the hour it stopped at.
    private static func closed(_ facts: SteelDayFacts, at hour: Double) -> SteelDaySentence {
        let done = facts.sessions.filter { $0.state == .done }
        var said = told(facts, small: "", at: hour)
        if done.count > 1 {
            said = .init(small: "", lead: String(localized: "\(done.count) séances,"), word: "", why: nil, action: .openWeek)
        }
        let minutes = done.compactMap(\.minutes).reduce(0, +)
        if minutes > 0 { said.word = SteelWords.longDuration(minutes) + "." } else if done.count > 1 { said.word = String(localized: "c’est fait.") }
        let rest = [
            facts.strain.map { String(localized: "Effort \($0.formatted(.number.precision(.fractionLength(0...1)).locale(AppLanguage.locale)))") },
            facts.eaten.map { String(localized: "\($0.formatted(.number.locale(AppLanguage.locale))) kcal mangées") },
        ].compactMap(\.self)
        said.why = rest.isEmpty ? nil : rest.joined(separator: ", ")
        (said.small, said.symbol) = (String(localized: "Journée finie"), "moon.stars.fill")
        return said
    }

    /// A day gone by: the session of the hour held, or that there was none.
    private static func told(_ facts: SteelDayFacts, small: String, at hour: Double) -> SteelDaySentence {
        let sessions = facts.sessions.sorted { ($0.hour ?? 24) < ($1.hour ?? 24) }
        guard let session = sessions.last(where: { ($0.hour ?? 24) <= hour }) ?? sessions.first else {
            return .init(small: small, lead: String(localized: "Jour de repos,"), word: String(localized: "rien de prévu."), why: nil, action: .openWeek)
        }
        let word = session.state == .done ? String(localized: "c’est fait.") : String(localized: "pas faite.")
        return .init(small: small, lead: "\(session.name),", word: word, why: session.detail, action: .openSession(session.id))
    }

    /// Half an hour of grace after its planned end.
    private static func isOver(_ session: SteelSession, at hour: Double) -> Bool {
        session.hour.map { $0 + Double(session.minutes ?? 60) / 60 + 0.5 < hour } ?? false
    }

    private static func status(_ status: ActivityStatusId, small: String) -> SteelDaySentence? {
        let resume = String(localized: "Je reprends quand tu me dis.")
        switch status {
        case .active: return nil
        case .sick:
            return .init(small: small, lead: String(localized: "Malade,"), word: String(localized: "on met en pause."), why: resume, action: .openStatus)
        case .injured:
            return .init(small: small, lead: String(localized: "Blessé,"), word: String(localized: "on ménage."), why: resume, action: .openStatus)
        case .paused:
            return .init(small: small, lead: String(localized: "En pause,"), word: String(localized: "prends ton temps."), why: resume, action: .openStatus)
        }
    }

    static func firstSentence(_ text: String) -> String {
        text.range(of: ". ").map { String(text[..<$0.lowerBound]) + "." } ?? text
    }

    /// The reason in two words, the question on glass; all the rest is in what it opens.
    private static func proposed(_ proposal: V1TodayMorningProposal, for session: SteelSession, recovery: Int?) -> SteelDaySentence {
        let isEasier = proposal.direction == .down
        let lead = SteelMorningCause(proposal, recovery: recovery).lead(recovery: recovery)
        return .init(
            small: "", lead: lead, word: isEasier ? String(localized: "on allège ?") : String(localized: "on pousse ?"), why: named(session),
            action: .answerProposal, isAsked: true
        )
    }

    /// An answer just given, on the session it leaves.
    private static func settled(_ decided: V1TodayMorningProposal, for session: SteelSession) -> SteelDaySentence {
        let isChanged = decided.isAccepted == true, was = decided.from.durationMin, minutes = isChanged ? decided.to.durationMin : was
        let before = isChanged && was != minutes ? was.map { String(localized: "Au lieu de \(SteelWords.duration($0))") } : nil
        return .init(
            small: "", lead: "\(session.name),", word: minutes.map { SteelWords.longDuration($0) + "." } ?? String(localized: "c’est noté."),
            why: before ?? (isChanged ? nil : String(localized: "Gardée comme prévu")), action: .openSession(session.id), symbol: "checkmark", canUndo: true
        )
    }

    /// From a tempo on, in a sport of legs or lungs: what a cautious morning speaks of.
    private static func isHard(_ session: SteelSession) -> Bool {
        [.run, .bike, .swim, .triathlon].contains(session.sport) && session.effort >= SteelSessionReading.effort(of: "TEMPO")
    }

    /// The morning says to go easy and a hard session waits: the decision is the sentence, the session its reason's.
    /// Said « Cours ce soir, 40 minutes » over a small « baisse l’intensité », Jour answered both yes and no.
    /// Nothing once the athlete has answered, or once the session's hour has come.
    private static func eased(_ session: SteelSession, facts: SteelDayFacts, small: String, at hour: Double) -> SteelDaySentence? {
        guard facts.stance != .free, isHard(session), SteelDayOffer.isOpen(hour: session.hour, now: hour), !isAnswered(session, facts) else { return nil }
        let isRest = facts.stance == .rest
        return .init(
            small: small, lead: isRest ? String(localized: "Repose-toi,") : String(localized: "Reste facile,"),
            word: isRest ? String(localized: "laisse ta séance.") : String(localized: "allège ta séance."),
            why: [facts.cause, named(session)].compactMap(\.self).joined(separator: "\n"), action: .ease(session.id)
        )
    }

    private static func answered(_ decided: V1TodayMorningProposal) -> String {
        guard decided.isAccepted == true else { return String(localized: "Gardée comme prévu") }
        return decided.direction == .down ? String(localized: "Allégée avec ton coach") : String(localized: "Renforcée avec ton coach")
    }

    private static func isAnswered(_ session: SteelSession, _ facts: SteelDayFacts) -> Bool {
        facts.decided.map { $0.sessionId == session.plannedId } ?? false
    }

    /// « Tempo à 18 h 30 ».
    private static func named(_ session: SteelSession) -> String {
        session.hour.map { "\(session.name) \(SteelWords.at) \(SteelWords.clock($0))" } ?? session.name
    }

    private static func coming(
        _ session: SteelSession, facts: SteelDayFacts, small: String, at hour: Double, isAfterAnother: Bool
    ) -> SteelDaySentence {
        let action = SteelDaySentence.Action.openSession(session.id)
        // Answered this morning, the advice is behind: what was decided stands in its place.
        let why = isAnswered(session, facts) ? facts.decided.map(answered) : facts.instruction
        if let start = session.hour, start - hour < 1.5 {
            let minutes = Int(((start - hour) * 60).rounded())
            let word = minutes > 0 ? String(localized: "dans \(minutes) min.") : String(localized: "maintenant.")
            return .init(small: small, lead: session.name, word: word, why: session.detail, action: action)
        }
        if isAfterAnother {
            let word = session.hour.map { String(localized: "à \(SteelWords.clock($0)).") } ?? String(localized: "aujourd’hui.")
            return .init(small: small, lead: "\(session.name),", word: word, why: why, action: action)
        }
        let word = session.minutes.map { "\(SteelWords.longDuration($0))." } ?? String(localized: "ta séance.")
        return .init(small: small, lead: "\(verb(for: session)) \(moment(of: session.hour)),", word: word, why: why, action: action)
    }

    /// Nothing left to do today: the night, a meal, or rest.
    private static func settled(_ facts: SteelDayFacts, small: String, at hour: Double) -> SteelDaySentence {
        if let bedtime = facts.bedtime, hour >= bedtime - 3 {
            return .init(
                small: small, lead: String(localized: "Couche-toi vers"), word: "\(SteelWords.clock(bedtime)).",
                why: nil, action: .openSleep
            )
        }
        if let done = facts.sessions.last(where: { $0.state == .done }) {
            if let left = facts.caloriesLeft, left > 100 {
                return .init(
                    small: small, lead: String(localized: "Mange encore"), word: "\(left.formatted()) kcal.",
                    why: String(localized: "\(done.name), c’est fait."), action: .openFood
                )
            }
            return .init(small: small, lead: "\(done.name),", word: String(localized: "c’est fait."), why: done.detail, action: .openSession(done.id))
        }
        return .init(
            small: small, lead: String(localized: "Repose-toi,"), word: String(localized: "rien aujourd’hui."),
            why: facts.instruction, action: .openWeek
        )
    }

    private static func verb(for session: SteelSession) -> String {
        switch session.sport {
        case .run: String(localized: "Cours")
        case .bike: String(localized: "Roule")
        case .swim: String(localized: "Nage")
        case .hike: String(localized: "Marche")
        case .strength: String(localized: "Renfo")
        case .triathlon, .other: session.name
        }
    }

    private static func moment(of hour: Double?) -> String {
        guard let hour else { return String(localized: "aujourd’hui") }
        return switch hour {
        case ..<11.5: String(localized: "ce matin")
        case ..<14: String(localized: "ce midi")
        case ..<17: String(localized: "cet après-midi")
        default: String(localized: "ce soir")
        }
    }
}

/// One of the four measures: what it says, what it is held against, and how much of that is reached.
nonisolated struct SteelGauge: Identifiable, Equatable, Sendable {
    enum Kind: String, Sendable { case sleep, recovery, fuel, effort }

    var kind: Kind
    var says: String
    /// What a full ring stands for, said by VoiceOver.
    var goal: String?
    /// How much of the ring is filled: 1 once the goal is reached; nil before it is known.
    var filled: Double?

    var id: Kind { kind }
    /// Where the usual range stands along a rule.
    static let band = 0.32...0.68

    var name: String {
        switch kind {
        case .sleep: String(localized: "Sommeil")
        case .recovery: String(localized: "Récupération")
        case .fuel: String(localized: "Carburant")
        case .effort: String(localized: "Effort")
        }
    }

    var ink: SteelInk {
        switch kind {
        case .sleep: .sky
        case .recovery: .moss
        case .fuel: .flame
        case .effort: .indigo
        }
    }

    /// A value that swings around a usual range.
    static func place(_ value: Double, in range: ClosedRange<Double>) -> Double {
        let width = max(range.upperBound - range.lowerBound, .ulpOfOne)
        let share = (value - range.lowerBound) / width
        return min(0.98, max(0.02, band.lowerBound + share * (band.upperBound - band.lowerBound)))
    }

    private static func share(_ value: Double, of goal: Double) -> Double? {
        goal > 0 ? min(1, max(0, value / goal)) : nil
    }

    static func sleep(minutes: Double?, target: Double?) -> SteelGauge {
        guard let minutes, minutes > 0 else { return .init(kind: .sleep, says: "—") }
        return .init(
            kind: .sleep, says: SteelWords.duration(Int(minutes.rounded())),
            goal: target.map { String(localized: "sur \(SteelWords.duration(Int($0.rounded())))") }, filled: target.flatMap { share(minutes, of: $0) }
        )
    }

    /// The morning's score, never the heart alone: its usual range is missing for many watches.
    static func recovery(score: Double?) -> SteelGauge {
        guard let score else { return .init(kind: .recovery, says: "—") }
        return .init(kind: .recovery, says: "\(Int(score.rounded()))", goal: String(localized: "sur 100"), filled: share(score, of: 100))
    }

    static func fuel(eaten: Double?, goal: Double?) -> SteelGauge {
        guard let eaten, eaten > 0 else { return .init(kind: .fuel, says: String(localized: "à noter")) }
        return .init(
            kind: .fuel, says: Int(eaten.rounded()).formatted(),
            goal: goal.map { String(localized: "sur \(Int($0.rounded()).formatted())") }, filled: goal.flatMap { share(eaten, of: $0) }
        )
    }

    /// Full from the lowest effort advised; without advice, along the scale's 21.
    static func effort(score: Double?, low: Double?, high: Double?) -> SteelGauge {
        guard let score else { return .init(kind: .effort, says: "—") }
        let says = score.formatted(.number.precision(.fractionLength(0...1)))
        guard let low, let high, min(low, high) > 0 else { return .init(kind: .effort, says: says, goal: String(localized: "sur \(21.formatted())"), filled: share(score, of: 21)) }
        let ends = [min(low, high), max(low, high)].map { Int($0.rounded()).formatted() }
        return .init(kind: .effort, says: says, goal: String(localized: "\(ends[0]) à \(ends[1])"), filled: share(score, of: min(low, high)))
    }
}
