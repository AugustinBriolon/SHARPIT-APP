import Foundation

/// A page of the first questions. Two of the store's steps that ask about the same thing share one.
nonisolated enum SteelFirstStage: Int, CaseIterable, Sendable {
    case sports, level, aim, you, week, body, data, sources, ready

    init(_ step: OnboardingStep) {
        self = switch step {
        case .sports, .motivation, .equipment: .sports
        case .practice: .level
        case .goal, .goalDetail: .aim
        case .identity, .measures: .you
        case .week: .week
        case .injuries: .body
        case .privacy, .account: .data
        case .sources: .sources
        case .firstWeek: .ready
        }
    }

    /// The pages this athlete goes through.
    static func path(of steps: [OnboardingStep]) -> [SteelFirstStage] {
        steps.map(SteelFirstStage.init).reduce(into: []) { if $0.last != $1 { $0.append($1) } }
    }

    /// How far along the rail is filled: something from the first page, all of it on the last.
    func share(in path: [SteelFirstStage]) -> Double {
        guard let index = path.firstIndex(of: self) else { return 0 }
        return Double(index + 1) / Double(path.count)
    }
}

/// An age said on a rule, kept as the birth date the server asks for.
nonisolated enum SteelAge {
    static let range = 16...90

    static func age(born: Date, now: Date = .now, calendar: Calendar = .current) -> Int {
        calendar.dateComponents([.year], from: born, to: now).year ?? 0
    }

    /// The middle of that year of life: right to six months, until the exact day is given in « Toi ».
    static func birth(atAge age: Int, now: Date = .now, calendar: Calendar = .current) -> Date {
        calendar.date(byAdding: .month, value: -(age * 12 + 6), to: calendar.startOfDay(for: now)) ?? now
    }
}

nonisolated enum SteelMeasures {
    static let height = 140...210
    static let weight = 40...130

    /// « 1 m 85 ».
    static func words(height centimetres: Int) -> String { "\(centimetres / 100) m \(String(format: "%02d", centimetres % 100))" }
}

nonisolated enum SteelSports {
    /// How warm a sport's ball is once chosen.
    static func heat(_ sport: String) -> Double {
        switch sport {
        case "run": 0.74
        case "bike": 0.56
        case "swim": 0.98
        case "triathlon": 0.88
        case "strength": 0.8
        case "mobility": 0.64
        case "stretching": 0.6
        default: 0.5
        }
    }

    static func symbol(_ sport: String) -> String {
        switch sport {
        case "run": V1ActivityType.run.steelSymbol
        case "bike": V1ActivityType.bike.steelSymbol
        case "swim": V1ActivityType.swim.steelSymbol
        case "triathlon": V1ActivityType.triathlon.steelSymbol
        case "strength": V1ActivityType.strength.steelSymbol
        case "mobility": "figure.flexibility"
        case "stretching": "figure.cooldown"
        default: V1ActivityType.hike.steelSymbol
        }
    }

    static func ink(_ sport: String) -> SteelInk {
        switch sport {
        case "run": .copper
        case "bike": .gold
        case "swim": .azure
        default: .indigo
        }
    }

    /// Short enough to stand under a ball.
    static func name(_ sport: String) -> String {
        switch sport {
        case "run": String(localized: "Course")
        case "bike": String(localized: "Vélo")
        case "swim": String(localized: "Natation")
        case "triathlon": String(localized: "Triathlon")
        case "strength": String(localized: "Renfo")
        case "mobility": String(localized: "Mobilité")
        case "stretching": String(localized: "Étirements")
        default: String(localized: "Randonnée")
        }
    }
}

nonisolated enum SteelFirstWords {
    /// « 5 séances, 5 h 36, ».
    static func week(_ sessions: [V1GeneratedSession]) -> String {
        let minutes = Int(sessions.reduce(0) { $0 + $1.durationMin }.rounded())
        let count = sessions.count == 1 ? String(localized: "1 séance") : String(localized: "\(sessions.count) séances")
        return "\(count), \(SteelWords.duration(minutes)),"
    }

    /// The seat of a written session on seven days that begin with the first one.
    static func day(of session: V1GeneratedSession, from first: String, calendar: Calendar = .current) -> Int? {
        guard let start = TrainingDayId.date(first), let date = TrainingDayId.date(session.date),
              let days = calendar.dateComponents([.day], from: start, to: date).day, (0..<7).contains(days)
        else { return nil }
        return days
    }
}

/// What an athlete does in a sport, as one sentence: « Je cours depuis plus de 3 ans, 2 fois par semaine,
/// et je tiens 1 h. ».
nonisolated enum SteelLevelWords {
    static func verb(_ sport: String) -> String {
        switch sport {
        case "bike": String(localized: "Je roule")
        case "swim": String(localized: "Je nage")
        default: String(localized: "Je cours")
        }
    }

    static func span(_ span: PracticeSpan) -> String {
        switch span {
        case .never: String(localized: "et je débute")
        case .returning: String(localized: "et je reprends")
        case .underOneYear: String(localized: "depuis moins d’un an")
        case .oneToThreeYears: String(localized: "depuis 1 à 3 ans")
        case .overThreeYears: String(localized: "depuis plus de 3 ans")
        }
    }

    static func week(_ count: Int) -> String {
        if count == 1 { return String(localized: "1 fois") }
        return count == OnboardingPractice.weeklyCounts.last ? String(localized: "\(count) fois ou plus") : String(localized: "\(count) fois")
    }

    static func hold(_ sport: String) -> String {
        sport == "bike" ? String(localized: "et ma plus longue sortie fait") : String(localized: "et je tiens sans pause")
    }

    static func length(_ minutes: Int) -> String {
        minutes == 0 ? String(localized: "quelques minutes") : OnboardingPractice.duration(minutes).replacingOccurrences(of: " ", with: "\u{00A0}")
    }
}
