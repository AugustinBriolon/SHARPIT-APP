import SwiftUI

/// A prescription, as any screen can describe it.
///
/// Plan holds a `V1PlannedSessionItem`; Today holds a `SessionCardModel` projected for
/// display. Both open the same drawer, so both map into this rather than the drawer
/// growing a second initialiser — or, worse, Today growing a second drawer.
struct PlannedSessionPreview: Identifiable, Hashable {
    /// Addresses the prescription itself. Absent when the surface only knows a display
    /// line (a brick's group, say), which is why the coach button is conditional.
    let sessionId: String?
    let title: String
    let sport: String
    let symbolName: String
    let date: Date?
    let metrics: [PlannedSessionMetric]
    /// The prescribed length, kept as a number beside its metric: a brick adds its legs up.
    let durationMin: Int?
    let notes: String?
    /// Why the coach wrote it — Decision Memory rationale when the session was accepted.
    let rationale: String?
    /// What to actually do. Empty when the surface has no structure to show.
    let steps: [V1PlannedSessionStep]
    /// True when the breakdown was inferred from duration and intensity rather than
    /// written — worth saying, because the athlete did not choose it.
    let stepsAreDerived: Bool
    /// Warm-up and stretches (SHARPIT ADR-114) from the breakdown, when the surface has it.
    let routines: V1SessionRoutines?
    /// STRENGTH / mobilité prescription — drives « Lancer la séance ».
    let strengthPrescription: JSONValue?

    /// One of the week's key sessions (SHARPIT F2).
    let isKey: Bool

    /// What the forecast asks of the session, most pressing first; empty once it is done or past.
    let conditions: [V1SessionAdvisory]
    /// The forecast's figures for a session still to do, nil once it is done or past.
    let weather: V1SessionWeather?
    /// The accepted proposal that rewrote the session, said under its title.
    let change: V1PlannedSessionChange?

    var id: String { sessionId ?? title }

    /// True when the prescription has at least one named exercise to follow on the phone.
    var canFollowOnPhone: Bool {
        StrengthExerciseDraft.exercises(in: strengthPrescription).contains(where: \.isNamed)
    }

    init(
        sessionId: String?,
        title: String,
        sport: String,
        symbolName: String,
        date: Date?,
        metrics: [PlannedSessionMetric],
        durationMin: Int? = nil,
        notes: String?,
        rationale: String? = nil,
        steps: [V1PlannedSessionStep],
        stepsAreDerived: Bool,
        routines: V1SessionRoutines? = nil,
        strengthPrescription: JSONValue? = nil,
        isKey: Bool = false,
        conditions: [V1SessionAdvisory] = [],
        weather: V1SessionWeather? = nil,
        change: V1PlannedSessionChange? = nil
    ) {
        self.conditions = conditions
        self.weather = weather
        self.change = change
        self.routines = routines
        self.isKey = isKey
        self.sessionId = sessionId
        self.title = title
        self.sport = sport
        self.symbolName = symbolName
        self.date = date
        self.metrics = metrics
        self.durationMin = durationMin
        self.notes = notes
        self.rationale = rationale
        self.steps = steps
        self.stepsAreDerived = stepsAreDerived
        self.strengthPrescription = strengthPrescription
    }
}

struct PlannedSessionMetric: Hashable {
    let label: String
    let value: String
    /// The figure's glyph, drawn in the sport's hue as a done activity's figures are.
    var symbol: String? = nil
}

extension PlannedSessionPreview {
    /// `isExpertReading` is passed rather than read from the environment: a preview is built
    /// outside any view, by the screen that owns the sheet.
    init(session: V1PlannedSessionItem, isExpertReading: Bool = false) {
        var metrics: [PlannedSessionMetric] = []
        if let durationMin = session.durationMin {
            metrics.append(PlannedSessionMetric(label: String(localized: "Durée"), value: SharpitFigureFormat.duration(minutes: Double(durationMin)), symbol: "clock"))
        }
        if let intensity = session.intensity, !intensity.isEmpty {
            metrics.append(PlannedSessionMetric(label: String(localized: "Intensité"), value: PlannedSessionIntensity(rawValue: intensity)?.label ?? intensity.capitalized, symbol: "flame"))
        }
        // What the session is expected to cost. Shown in both readings, named for the one it
        // is read in (ADR 0006, reversing the omission this comment used to record).
        if let load = session.load, load > 0 {
            metrics.append(PlannedSessionMetric(
                label: isExpertReading ? "TSS" : String(localized: "Charge"),
                value: "\(Int(load.rounded()))",
                symbol: "bolt"
            ))
        }

        self.init(
            sessionId: session.id,
            title: session.title ?? session.displayType,
            sport: session.displayType,
            symbolName: session.symbolName,
            date: session.date,
            metrics: metrics,
            durationMin: session.durationMin,
            // The déroulé the athlete wrote is the instruction; `notes` is an older payload's.
            notes: session.description ?? session.notes,
            rationale: session.rationale,
            steps: session.breakdown?.steps ?? [],
            stepsAreDerived: session.breakdown?.derived ?? false,
            routines: session.breakdown?.routines,
            strengthPrescription: session.strengthPrescription,
            isKey: session.isKey,
            conditions: Self.conditions(of: session),
            weather: Self.isAhead(session) ? session.conditions?.weather : nil,
            change: session.change
        )
    }

    /// A forecast speaks of a session still to do: one done or past has its activity's weather.
    static func conditions(of session: V1PlannedSessionItem, now: Date = .now) -> [V1SessionAdvisory] {
        isAhead(session, now: now) ? session.conditions?.advisories ?? [] : []
    }

    static func isAhead(_ session: V1PlannedSessionItem, now: Date = .now) -> Bool {
        session.completed != true
            && Calendar.current.startOfDay(for: session.date) >= Calendar.current.startOfDay(for: now)
    }

    /// Today's own line. Its metrics are already resolved for display, so they travel as
    /// they are rather than being recomputed from a shape Today does not have.
    /// The breakdown of `sessionId` among the sessions of a day, nil when it is not there
    /// or carries none.
    static func breakdown(
        of sessionId: String,
        in sessions: [V1PlannedSessionItem]
    ) -> V1PlannedSessionBreakdown? {
        guard let breakdown = sessions.first(where: { $0.id == sessionId })?.breakdown,
              !breakdown.steps.isEmpty else { return nil }
        return breakdown
    }

    /// A session the coach proposes and the athlete has not added yet: no id, so nothing to
    /// discuss, link or push — only what it holds and why.
    init(generated session: V1GeneratedSession, isExpertReading: Bool = false) {
        var metrics: [PlannedSessionMetric] = []
        if session.durationMin > 0 {
            metrics.append(PlannedSessionMetric(label: String(localized: "Durée"), value: SharpitFigureFormat.duration(minutes: session.durationMin), symbol: "clock"))
        }
        metrics.append(PlannedSessionMetric(
            label: String(localized: "Intensité"),
            value: CoachProposal.intensityLabels[session.intensity] ?? session.intensity.capitalized,
            symbol: "flame"
        ))
        if session.load > 0 {
            metrics.append(PlannedSessionMetric(
                label: isExpertReading ? "TSS" : String(localized: "Charge"),
                value: "\(Int(session.load.rounded()))",
                symbol: "bolt"
            ))
        }
        self.init(
            sessionId: nil,
            title: session.title,
            sport: session.type.label,
            symbolName: session.type.symbolName,
            date: TrainingDayId.date(session.date),
            metrics: metrics,
            // The steps are the instruction: the coach writes no prose beside them any more.
            notes: nil,
            rationale: session.rationale,
            steps: session.breakdown?.steps ?? [],
            stepsAreDerived: session.breakdown?.derived ?? false,
            routines: session.breakdown?.routines,
            isKey: session.isKey
        )
    }

    init(card: SessionCardModel) {
        self.init(
            sessionId: card.plannedSessionId,
            title: card.title,
            sport: card.sport ?? String(localized: "Séance"),
            symbolName: SharpitSportTone.symbolName(for: card.sport ?? ""),
            date: nil,
            metrics: card.metrics.map {
                PlannedSessionMetric(
                    label: $0.label,
                    value: $0.unit.isEmpty ? $0.value : "\($0.value) \($0.unit)"
                )
            },
            notes: card.subtitle,
            rationale: card.rationale,
            // Today's payload carries the line and its exercises, not the steps behind it:
            // the breakdown arrives with the plan, so it is shown there.
            steps: [],
            stepsAreDerived: false,
            strengthPrescription: card.strengthPrescription,
            isKey: card.isKey
        )
    }
}

extension GuidedStrengthSession: Identifiable {
    var id: String { plannedSessionId ?? title }
}
