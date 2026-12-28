import SwiftUI

// MARK: - MacroWeekRowView

/// The macro plan's marks and words.
enum MacroPlanReadout {
    /// A stretch of weeks in one phase.
    struct Run: Equatable {
        let phase: V1PlanPhase
        var weeks: [V1PlanWeek]
        var isCurrent: Bool
    }

    private static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.firstWeekday = 2
        return calendar
    }

    static func isCurrent(_ week: V1PlanWeek, now: Date = .now) -> Bool {
        calendar.isDate(week.weekStart, equalTo: now, toGranularity: .weekOfYear)
    }

    /// The weeks gathered phase by phase, in order; the one holding today is current.
    static func runs(_ weeks: [V1PlanWeek], now: Date = .now) -> [Run] {
        var runs: [Run] = []
        for week in weeks {
            if runs.last?.phase == week.phase {
                runs[runs.count - 1].weeks.append(week)
            } else {
                runs.append(Run(phase: week.phase, weeks: [week], isCurrent: false))
            }
            if isCurrent(week, now: now) { runs[runs.count - 1].isCurrent = true }
        }
        return runs
    }

    /// « Semaine 3 sur 12 » while the plan runs; its length before it starts or once it is over.
    static func standing(_ weeks: [V1PlanWeek], now: Date = .now) -> String {
        if let index = weeks.firstIndex(where: { isCurrent($0, now: now) }) {
            return String(localized: "Semaine \(index + 1) sur \(weeks.count)")
        }
        return String(localized: "\(weeks.count) semaines")
    }

    /// « 4 semaines · dès le 3 nov. »
    static func span(_ run: Run) -> String {
        let count = run.weeks.count == 1 ? String(localized: "1 semaine") : String(localized: "\(run.weeks.count) semaines")
        guard let first = run.weeks.first else { return count }
        let start = first.weekStart.sharpitFormatted(.dateTime.day().month(.abbreviated))
        return String(localized: "\(count) · dès le \(start)")
    }

    /// What a phase is for, in a few words.
    static func purpose(_ phase: V1PlanPhase) -> String {
        switch phase {
        case .base: String(localized: "du volume facile pour construire l'endurance.")
        case .build: String(localized: "l'intensité monte, semaine après semaine.")
        case .peak: String(localized: "les allures de course et les séances clés.")
        case .taper: String(localized: "la charge baisse pour arriver frais.")
        case .race: String(localized: "la semaine de ta course.")
        }
    }

    /// A phase's hue on the rail: the season cools into volume, greens into the specific work,
    /// warms into the taper — chart marks, never text.
    static func hue(_ phase: V1PlanPhase) -> Color {
        switch phase {
        case .base: SharpitColor.pillarSleep
        case .build: SharpitColor.pillarCoach
        case .peak: SharpitColor.pillarRecovery
        case .taper, .race: SharpitColor.pillarNutrition
        }
    }
}
