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

/// The « + » card's pages: what can be joined to the message, or the sessions to pick one from.
enum CoachPanelPage: Equatable {
    case actions
    case subjects(CoachSubjectPick)
}

/// What the « + » joins to the message, as ChatGPT's « + » joins a file (the athlete's call,
/// 2026-12-19: the « + » listed the same starting points as the lines over the box). The lines
/// say what to ask; the « + » says what the coach should read.
enum CoachAttachment: CaseIterable, Identifiable {
    case plannedSession, doneSession, today, week, nutrition

    var id: Self { self }

    static func offered(nutritionIsOn: Bool = true) -> [CoachAttachment] {
        allCases.filter { nutritionIsOn || $0 != .nutrition }
    }

    var label: String {
        switch self {
        case .plannedSession: String(localized: "Une séance prévue")
        case .doneSession: String(localized: "Une séance faite")
        case .today: String(localized: "Ma forme du jour")
        case .week: String(localized: "Mon plan de la semaine")
        case .nutrition: String(localized: "Mon alimentation du jour")
        }
    }

    var symbol: String {
        switch self {
        case .plannedSession: "calendar.badge.clock"
        case .doneSession: "checkmark.circle"
        case .today: "heart.text.square"
        case .week: "calendar"
        case .nutrition: "fork.knife"
        }
    }

    /// The tag joined at once; nil for the two that first ask which session.
    func context(trainingDayId: String) -> CoachDiscussContext? {
        let target: CoachDiscussTarget
        switch self {
        case .plannedSession, .doneSession: return nil
        case .today: target = .today
        case .week: target = .planning(horizonDays: 7)
        case .nutrition: target = .nutrition(trainingDayId: trainingDayId)
        }
        return CoachDiscussContext(target: target, label: label, symbol: symbol)
    }
}

/// Which list a picker shows, and why it was opened: a starting point over the box, or the « + ».
enum CoachSubjectPick: Equatable {
    case quickAction(CoachQuickAction)
    case attachment(CoachAttachment)

    /// Sessions done (the week's activities) rather than planned.
    var readsDone: Bool {
        self == .quickAction(.tiredOrHurt) || self == .attachment(.doneSession)
    }

    var title: String {
        switch self {
        case .quickAction(let action): action.pickerTitle
        case .attachment(.doneSession): String(localized: "Quelle séance faite ?")
        case .attachment: String(localized: "Quelle séance ?")
        }
    }

    /// The field's placeholder once picked: the starting point's question, or the composer's own.
    var prompt: String? {
        if case .quickAction(let action) = self { return action.prompt }
        return nil
    }

    /// The picked session's tag, with this pick's placeholder.
    func context(for subject: CoachSubject) -> CoachDiscussContext {
        var context = subject.context
        context.prompt = prompt
        return context
    }
}

/// A line of a picker: a session planned or done, as the athlete reads it, and the tag it puts on
/// the conversation.
struct CoachSubject: Identifiable, Equatable {
    let id: String
    let title: String
    let detail: String
    let sport: V1ActivityType
    let isDone: Bool
    let context: CoachDiscussContext
}

struct CoachSubjectSection: Identifiable, Equatable {
    let id: String
    let title: String
    let subjects: [CoachSubject]
}

extension CoachQuickAction {
    /// The starting points that first ask which session.
    var picksASession: Bool { self == .adjustSession || self == .tiredOrHurt }

    /// The picker's question.
    var pickerTitle: String {
        self == .tiredOrHurt ? String(localized: "Après quelle séance ?") : String(localized: "Quelle séance ?")
    }
}

extension CoachSessionChoices {
    static func subject(_ session: V1PlannedSessionItem, calendar: Calendar = .current) -> CoachSubject {
        CoachSubject(
            id: session.id,
            title: title(of: session),
            detail: detail(of: session, calendar: calendar),
            sport: sport(of: session),
            isDone: session.completed == true,
            context: context(for: session, calendar: calendar)
        )
    }

    /// Today's first — what is most often meant — then what comes, then yesterday's.
    static func sections(_ sessions: [V1PlannedSessionItem], today: Date, calendar: Calendar = .current) -> [CoachSubjectSection] {
        let start = calendar.startOfDay(for: today)
        let ordered = ordered(sessions, calendar: calendar)
        func pick(_ keep: (Date) -> Bool) -> [CoachSubject] {
            ordered.filter { keep(calendar.startOfDay(for: $0.date)) }.map { subject($0, calendar: calendar) }
        }
        return [
            CoachSubjectSection(id: "today", title: String(localized: "Aujourd'hui"), subjects: pick { $0 == start }),
            CoachSubjectSection(id: "ahead", title: String(localized: "À venir"), subjects: pick { $0 > start }),
            CoachSubjectSection(id: "yesterday", title: String(localized: "Hier"), subjects: pick { $0 < start }),
        ].filter { !$0.subjects.isEmpty }
    }
}

/// « Je suis fatigué ou blessé » asks after which session: what was done in the last seven days,
/// newest first (the athlete's call, 2026-12-19).
enum CoachActivityChoices {
    static let daysBack = 7

    static func title(of activity: V1ActivityListItem) -> String {
        let title = activity.title?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return title.isEmpty ? activity.type.label : title
    }

    static func dayLabel(_ date: Date, calendar: Calendar = .current) -> String {
        calendar.isDateInYesterday(date) ? String(localized: "Hier") : PlanTimelineReadout.dayLabel(date, calendar: calendar)
    }

    static func context(for activity: V1ActivityListItem, calendar: Calendar = .current) -> CoachDiscussContext {
        CoachDiscussContext(
            target: .activity(activityId: activity.id),
            label: "\(title(of: activity)) · \(dayLabel(activity.date, calendar: calendar))",
            symbol: activity.type.symbolName,
            prompt: CoachQuickAction.tiredOrHurt.prompt
        )
    }

    static func sections(_ activities: [V1ActivityListItem], today: Date, calendar: Calendar = .current) -> [CoachSubjectSection] {
        let start = calendar.startOfDay(for: today)
        let earliest = calendar.date(byAdding: .day, value: -daysBack, to: start) ?? start
        let recent = activities.filter { $0.date >= earliest && $0.date <= today }.sorted { $0.date > $1.date }
        let subjects = recent.map { activity in
            CoachSubject(
                id: activity.id,
                title: title(of: activity),
                detail: [
                    dayLabel(activity.date, calendar: calendar),
                    activity.duration.map { SharpitFigureFormat.duration(seconds: $0) },
                ].compactMap { $0 }.joined(separator: " · "),
                sport: activity.type,
                isDone: true,
                context: context(for: activity, calendar: calendar)
            )
        }
        return subjects.isEmpty ? [] : [CoachSubjectSection(id: "done", title: String(localized: "Ces 7 derniers jours"), subjects: subjects)]
    }
}

/// What the pickers read, kept for the tab: read when Coach opens, painted from the iPhone's
/// copy before that, so a picker shows its lines on its first frame — never a wait on the tap.
@MainActor
@Observable
final class CoachSubjectsStore {
    private(set) var planned: [V1PlannedSessionItem]?
    private(set) var activities: [V1ActivityListItem]?

    private let sessions: (any PlannedSessionServing)?
    private let activityClient: (any ActivityServing)?
    private let tokenProvider: (() async throws -> String)?
    private var refreshing: Task<Void, Never>?

    init(
        sessions: (any PlannedSessionServing)?,
        activities: (any ActivityServing)?,
        tokenProvider: (() async throws -> String)?
    ) {
        self.sessions = sessions
        self.activityClient = activities
        self.tokenProvider = tokenProvider
        self.activities = activities?.storedActivityPage(limit: 30)
    }

    func sections(for pick: CoachSubjectPick, now: Date = .now) -> [CoachSubjectSection]? {
        pick.readsDone
            ? activities.map { CoachActivityChoices.sections($0, today: now) }
            : planned.map { CoachSessionChoices.sections($0, today: now) }
    }

    /// Reads both lists again; what is shown stays until the answer. One read at a time.
    func refresh() async {
        if let refreshing { return await refreshing.value }
        let task = Task { await read() }
        refreshing = task
        await task.value
        refreshing = nil
    }

    private func read() async {
        guard let tokenProvider, let token = try? await tokenProvider() else {
            settleEmpty()
            return
        }
        let window = CoachSessionChoices.window(today: .now)
        let since = Calendar.current.date(byAdding: .day, value: -CoachActivityChoices.daysBack, to: Calendar.current.startOfDay(for: .now))
        async let readPlanned = try? sessions?.plannedSessions(from: window.from, to: window.to, token: token)
        async let readDone = try? activityClient?.activities(from: since, to: nil, token: token)
        let (planned, done) = await (readPlanned, readDone)
        if let planned { self.planned = planned }
        if let done { activities = done }
        settleEmpty()
    }

    /// A list never read stays empty rather than waiting forever.
    private func settleEmpty() {
        if planned == nil { planned = [] }
        if activities == nil { activities = [] }
    }
}
