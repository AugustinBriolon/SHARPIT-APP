import Foundation

/// What the composer offers: a starting point for a question the coach answers well, as a tag on
/// the conversation. The field stays the athlete's — empty, its placeholder hinting at the
/// sentence — and nothing goes out on the tap.
enum CoachQuickAction: CaseIterable, Identifiable {
    case adjustWeek, adjustSession, tiredOrHurt, timeOff, nutrition

    var id: Self { self }

    /// One list, the same everywhere (the athlete's call, 2026-12-17: three lines above the box and
    /// the two others behind the « + » read as half a menu): an empty thread shows it whole above the
    /// box, and the « + » shows it whole once a conversation runs. Nutrition leaves it while the
    /// athlete hides that page (Pages et widgets).
    static func offered(nutritionIsOn: Bool = true) -> [CoachQuickAction] {
        allCases.filter { nutritionIsOn || $0 != .nutrition }
    }

    var label: String {
        switch self {
        case .adjustWeek: String(localized: "Ajuster ma semaine")
        case .adjustSession: String(localized: "Ajuster une séance")
        case .tiredOrHurt: String(localized: "Je suis fatigué ou blessé")
        case .timeOff: String(localized: "Je ne peux pas m'entraîner")
        case .nutrition: String(localized: "Parler de ma nutrition")
        }
    }

    var symbol: String {
        switch self {
        case .adjustWeek: "calendar"
        case .adjustSession: "figure.run"
        case .tiredOrHurt: "bandage"
        case .timeOff: "pause.circle"
        case .nutrition: "fork.knife"
        }
    }

    /// The field's placeholder once the tag is on: what the coach needs to hear, never typed in.
    var prompt: String {
        switch self {
        case .adjustWeek: String(localized: "Qu'est-ce qui change cette semaine ?")
        case .adjustSession: String(localized: "Que veux-tu changer à ta séance ?")
        case .tiredOrHurt: String(localized: "Où, et depuis quand ?")
        case .timeOff: String(localized: "Quels jours, et pourquoi ?")
        case .nutrition: String(localized: "Ta question sur ton alimentation")
        }
    }

    /// What the conversation is tagged with, so the coach reads the right part of the athlete's
    /// data. The tag reads as the action picked, with its glyph.
    func context(trainingDayId: String) -> CoachDiscussContext {
        let target: CoachDiscussTarget = switch self {
        case .adjustWeek, .tiredOrHurt, .timeOff: .planning(horizonDays: 7)
        case .adjustSession: .today
        case .nutrition: .nutrition(trainingDayId: trainingDayId)
        }
        return CoachDiscussContext(target: target, label: label, symbol: symbol, prompt: prompt)
    }
}

/// « Ajuster une séance » asks which one first: the sessions from yesterday to six days ahead,
/// in the order they come, each tagging the conversation with itself — so the coach reads that
/// session, not the whole day (the athlete's call, 2026-12-19).
enum CoachSessionChoices {
    static let daysBack = 1
    static let daysAhead = 6

    /// The days the list reads, from yesterday to six days ahead.
    static func window(today: Date, calendar: Calendar = .current) -> (from: Date, to: Date) {
        let start = calendar.startOfDay(for: today)
        return (
            calendar.date(byAdding: .day, value: -daysBack, to: start) ?? start,
            calendar.date(byAdding: .day, value: daysAhead, to: start) ?? start
        )
    }

    /// By day, then by hour (a session without one after those with), then by brick leg.
    static func ordered(_ sessions: [V1PlannedSessionItem], calendar: Calendar = .current) -> [V1PlannedSessionItem] {
        sessions.sorted { lhs, rhs in
            let left = calendar.startOfDay(for: lhs.date), right = calendar.startOfDay(for: rhs.date)
            if left != right { return left < right }
            if lhs.startTime != rhs.startTime { return (lhs.startTime ?? "99:99") < (rhs.startTime ?? "99:99") }
            return (lhs.brickOrder ?? 0) < (rhs.brickOrder ?? 0)
        }
    }

    static func sport(of session: V1PlannedSessionItem) -> V1ActivityType {
        V1ActivityType(rawValue: session.type ?? "") ?? .other
    }

    static func title(of session: V1PlannedSessionItem) -> String {
        let title = session.title?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return title.isEmpty ? sport(of: session).label : title
    }

    /// « Aujourd'hui · 18:00 · 45 min », the parts it has.
    static func detail(of session: V1PlannedSessionItem, calendar: Calendar = .current) -> String {
        [
            PlanTimelineReadout.dayLabel(session.date, calendar: calendar),
            session.startTime,
            session.durationMin.map { SharpitFigureFormat.duration(seconds: Double($0) * 60) }
        ]
        .compactMap { $0 }
        .joined(separator: " · ")
    }

    /// The tag a picked session puts on the conversation: its title and day, its sport's glyph.
    static func context(for session: V1PlannedSessionItem, calendar: Calendar = .current) -> CoachDiscussContext {
        CoachDiscussContext(
            target: .plannedSession(sessionId: session.id),
            label: "\(title(of: session)) · \(PlanTimelineReadout.dayLabel(session.date, calendar: calendar))",
            symbol: sport(of: session).symbolName,
            prompt: CoachQuickAction.adjustSession.prompt
        )
    }
}

/// The « + » card's two pages.
enum CoachPanelPage {
    case actions, sessions
}
