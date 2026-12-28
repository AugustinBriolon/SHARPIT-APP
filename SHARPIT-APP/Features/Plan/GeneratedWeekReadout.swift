import SwiftUI

/// How a generated week words its lines and its total.
nonisolated enum GeneratedWeekReadout {
    /// « 55 min · charge 68 »; the length alone without a load.
    static func detail(_ session: V1GeneratedSession) -> String {
        [session.durationMin > 0 ? duration(session.durationMin) : nil,
         session.load > 0 ? String(localized: "charge \(Int(session.load.rounded()))") : nil]
            .compactMap(\.self).joined(separator: " · ")
    }

    /// A line of the week: a session, or a day without one.
    struct Row: Identifiable, Equatable {
        let day: String
        var sessionIndex: Int?
        /// 0 for the day's first session.
        var rank = 0
        /// Not written yet: neither a session nor a rest day.
        var isAwaited = false
        /// The one the coach is on.
        var isNext = false

        var id: String { sessionIndex.map { "\(day)-\($0)" } ?? day }
    }

    /// The coach writes in the order of the days: while it does, a day before its last session is
    /// free, a day after it is still to come.
    static func rows(days: [String], sessions: [V1GeneratedSession], isWriting: Bool) -> [Row] {
        let lastWritten = sessions.map(\.date).max() ?? ""
        let next = isWriting ? days.first { $0 > lastWritten } : nil
        return days.flatMap { day -> [Row] in
            let onDay = sessions.indices.filter { sessions[$0].date == day }
            guard onDay.isEmpty else {
                return onDay.enumerated().map { Row(day: day, sessionIndex: $1, rank: $0) }
            }
            return [Row(day: day, isAwaited: isWriting && day > lastWritten, isNext: day == next)]
        }
    }

    /// The days asked for, from the first; a session outside them still gets its line.
    static func days(from start: Date, count: Int, sessions: [V1GeneratedSession] = [], calendar: Calendar = .current) -> [String] {
        let asked = (0..<max(count, 1)).compactMap { offset in
            calendar.date(byAdding: .day, value: offset, to: start).map { TrainingDayId.today(now: $0) }
        }
        return Set(asked + sessions.map(\.date)).sorted()
    }

    /// « Mar. 22 · 18:30 », « 2ᵉ séance » for another on the same day.
    @MainActor static func overline(_ session: V1GeneratedSession, rank: Int) -> String {
        [rank == 0 ? dayLabel(session.date) : String(localized: "\(rank + 1)ᵉ séance"), session.startTime]
            .compactMap(\.self).joined(separator: " · ")
    }

    @MainActor static func dayLabel(_ day: String) -> String {
        TrainingDayId.date(day).map { PlanTimelineReadout.dayLabel($0) } ?? day
    }

    @MainActor static func initial(_ day: String) -> String {
        TrainingDayId.date(day)?.sharpitFormatted(.dateTime.weekday(.narrow)).uppercased() ?? ""
    }

    static func stageTitle(_ stage: V1PlanStage, written: Int) -> String {
        switch stage {
        case .reading: String(localized: "Le coach lit tes données")
        case .thinking: String(localized: "Le coach construit ta semaine")
        case .writing: written < 2 ? String(localized: "Première séance écrite") : String(localized: "\(written) séances écrites")
        case .checking: String(localized: "Dernier contrôle de sécurité")
        }
    }

    static func fact(_ fact: V1PlanFact) -> String {
        let value = Int((fact.value ?? 0).rounded())
        let label = fact.label ?? ""
        return switch fact.kind {
        case .load: String(localized: "Charge des 7 derniers jours : \(value)")
        case .recovery: String(localized: "Récupération du jour : \(value)")
        case .busyDays: value == 1
            ? String(localized: "1 jour avec des rendez-vous")
            : String(localized: "\(value) jours avec des rendez-vous")
        case .zone: String(localized: "À ménager : \(label)")
        case .travel: String(localized: "Déplacement : \(label)")
        case .goal: fact.value.map { _ in String(localized: "\(label), dans \(value) jours") } ?? label
        case .targetLoad: String(localized: "Charge visée : \(value)")
        }
    }

    /// « Ajouter à mon plan », or how many when some were set aside.
    static func add(_ count: Int) -> String {
        count == 1 ? String(localized: "Ajouter 1 séance") : String(localized: "Ajouter \(count) séances")
    }

    /// « 45 min », « 1 h 30 », « 2 h ».
    static func duration(_ minutes: Double) -> String {
        SharpitFigureFormat.duration(minutes: minutes)
    }

    /// « Semaine du 17 novembre », from the first session's day; nil when it cannot be read.
    @MainActor static func title(_ sessions: [V1GeneratedSession], locale: Locale = SharpitLocale.current) -> String? {
        guard let first = sessions.compactMap({ TrainingDayId.date($0.date) }).min() else { return nil }
        return String(localized: "Semaine du \(first.formatted(.dateTime.day().month(.wide).locale(locale)))")
    }
}
