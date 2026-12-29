import Foundation

/// What the head of Semaine says: how the week stands, and the one thing it asks.
nonisolated struct SteelWeekSentence: Equatable, Sendable {
    enum Ask: Equatable, Sendable { case isItRight, review, fill, again, pro }

    var lead: String
    /// Nil where there is nothing to ask.
    var word: String?
    var ask: Ask?
}

nonisolated enum SteelWeekReading {
    /// `offset` is 0 for this week, -1 for the last one.
    /// The sessions ahead, each with its day: what the athlete said yes to.
    static func ahead(_ sessions: [SteelSession]) -> Set<String> {
        Set(sessions.filter { $0.state == .ahead }.map { "\($0.id)@\($0.day)" })
    }

    /// `agreed` is what was already said yes to: a session moved or added since is asked about again, one done
    /// is not.
    static func sentence(for sessions: [SteelSession], offset: Int, agreed: Set<String> = []) -> SteelWeekSentence {
        let done = sessions.count { $0.state == .done }
        let ahead = sessions.count { $0.state == .ahead }
        guard !sessions.isEmpty else {
            return offset < 0
                ? .init(lead: String(localized: "Rien cette semaine-là."))
                : .init(lead: String(localized: "Rien de prévu,"), word: String(localized: "remplis-la."), ask: .fill)
        }
        if ahead > 0 {
            let lead = switch (offset == 0, ahead) {
            case (true, 1): String(localized: "Encore une séance,")
            case (true, _): String(localized: "Encore \(ahead) séances,")
            case (false, 1): String(localized: "Une séance,")
            case (false, _): String(localized: "\(ahead) séances,")
            }
            let word = Self.ahead(sessions).isSubset(of: agreed) ? String(localized: "c’est parti.") : String(localized: "ça te va ?")
            return .init(lead: lead, word: word, ask: .isItRight)
        }
        let lead = String(localized: "\(done) sur \(sessions.count),")
        let word = done == sessions.count ? String(localized: "bonne semaine.") : String(localized: "ton bilan.")
        // The review is written for the week that has just ended.
        guard offset >= -1 else { return .init(lead: String(localized: "\(done) séances sur \(sessions.count).")) }
        return .init(lead: lead, word: word, ask: .review)
    }

    /// « 21–27 décembre ».
    static func title(from start: Date, calendar: Calendar = .current, locale: Locale = AppLanguage.locale) -> String {
        span(start, calendar.date(byAdding: .day, value: 6, to: start) ?? start, calendar: calendar, locale: locale)
    }

    static func span(_ start: Date, _ end: Date, calendar: Calendar = .current, locale: Locale = AppLanguage.locale) -> String {
        let days = Date.IntervalFormatStyle(date: .omitted, time: .omitted, locale: locale, calendar: calendar).day().month(.wide)
        return (start..<max(start, end)).formatted(days)
    }

    /// The nearest free day still ahead, for a session to catch up.
    static func freeDay(for sessions: [SteelSession], today: Int) -> Int? {
        guard today < 7 else { return nil }
        let taken = Set(sessions.filter { $0.state != .missed }.map(\.day))
        return (max(0, today)..<7).first { !taken.contains($0) }
    }

    /// Sessions of one day stand side by side on their seat, in the order of their hours.
    static func aside(_ session: SteelSession, among sessions: [SteelSession]) -> Double {
        let mates = sessions.filter { $0.day == session.day }.sorted { ($0.hour ?? 24) < ($1.hour ?? 24) }
        guard mates.count > 1, let rank = mates.firstIndex(of: session) else { return 0 }
        return (Double(rank) - Double(mates.count - 1) / 2) * 20
    }
}
