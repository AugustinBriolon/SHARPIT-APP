import Foundation

/// A session of the week as the steel pages show it, whatever it came from: a prescription, an
/// activity, or a brick of either.
nonisolated struct SteelSession: Identifiable, Hashable, Sendable {
    /// One stretch of a session: its length, and how hard it is from 0 to 1.
    struct Stretch: Hashable, Sendable {
        var seconds: Double
        var effort: Double
    }

    var id: String
    /// The prescription's own id, nil for an activity and a brick.
    var plannedId: String?
    var activityId: String?
    var sport: V1ActivityType
    var name: String
    var minutes: Int?
    /// What it is made of, or how it went.
    var detail: String?
    /// 0 for Monday.
    var day: Int
    /// Hours after midnight, nil without a set time.
    var hour: Double?
    var state: SteelSeatState
    var effort: Double
    var isKey = false
    /// Nil when the session's shape is not known: none is made up.
    var shape: [Stretch]?
    /// The sport as the watch named it, once done.
    var watched: String?
    /// How close to the plan it was, out of 100: the colour of its check here, a figure on its own page only.
    /// Nil for a session no plan asked for.
    var score: Int?

    var face: SteelSport { .of(sport, key: watched) }
    var look: SteelSeatLook { .init(symbol: face.symbol, state: state, ink: face.ink) }
    var canMove: Bool { plannedId != nil && state != .done }
    /// Close enough to the plan for its check to be green; false without a plan to follow.
    var isAsPlanned: Bool { (score ?? 0) >= 80 }
}

nonisolated extension V1ActivityType {
    /// Cut in a ball or in the steel, a filled dumbbell reads where the standing figure blurs.
    var steelSymbol: String {
        switch self {
        case .strength: "dumbbell.fill"
        case .triathlon: "flag.checkered"
        default: symbolName
        }
    }

    var steelInk: SteelInk {
        switch self {
        case .run: .copper
        case .bike: .gold
        case .swim: .azure
        case .strength: .plum
        case .hike: .hike
        case .triathlon: .indigo
        case .other: .slate
        }
    }
}

enum SteelSessionReading {
    /// The week's sessions from Plan's own entries, so both designs always count the same.
    static func sessions(from entries: [PlanEntry], calendar: Calendar = .current) -> [SteelSession] {
        entries.map { session(from: $0, calendar: calendar) }
    }

    static func session(from entry: PlanEntry, calendar: Calendar = .current) -> SteelSession {
        switch entry {
        case .planned(let item): prescription(item, id: entry.id, state: .ahead, calendar: calendar)
        case .missed(let item): prescription(item, id: entry.id, state: .missed, calendar: calendar)
        case .executed(let done): activity(done, id: entry.id, calendar: calendar)
        case .brick(let brick):
            SteelSession(
                id: entry.id, sport: .triathlon, name: brick.chain, minutes: brick.totalDurationMin,
                day: weekday(brick.date, calendar), hour: clock(brick.legs.first?.startTime),
                state: brick.isMissed ? .missed : .ahead,
                effort: brick.legs.map { effort(of: $0.intensity) }.max() ?? effort(of: nil), isKey: brick.isKey
            )
        case .doneBrick(let brick):
            SteelSession(
                id: entry.id, sport: .triathlon, name: brick.chain, minutes: brick.totalDurationMin,
                day: weekday(brick.date, calendar), hour: hour(of: brick.date, calendar), state: .done,
                effort: brick.legs.map { effort(of: $0.session.intensity) }.max() ?? effort(of: nil)
            )
        }
    }

    private static func prescription(
        _ item: V1PlannedSessionItem, id: String, state: SteelSeatState, calendar: Calendar
    ) -> SteelSession {
        let title = titled(item.title, sport: item.activityType)
        return SteelSession(
            id: id, plannedId: item.id, activityId: item.activityId, sport: item.activityType,
            name: title.name, minutes: item.durationMin, detail: exercises(of: item) ?? mainStep(of: item) ?? title.detail, day: weekday(item.date, calendar),
            hour: clock(item.startTime), state: state, effort: effort(of: item.intensity), isKey: item.isKey,
            shape: shape(of: item)
        )
    }

    private static func activity(_ done: PlanExecutedEntry, id: String, calendar: Calendar) -> SteelSession {
        let item = done.activity
        let title = titled(done.plannedTitle, or: item.title, face: item.face, type: item.type)
        return SteelSession(
            id: id, activityId: item.id, sport: item.type,
            name: title.name,
            minutes: item.duration.map { Int(($0 / 60).rounded()) },
            detail: done.verdict.flatMap(SessionVerdict.init(rawValue:)).map(said) ?? title.detail,
            day: weekday(item.date, calendar), hour: hour(of: item.date, calendar), state: .done,
            effort: item.rpe.map { min(1, 0.4 + $0 / 10 * 0.6) } ?? 0.62, watched: item.sport, score: done.complianceScore.map { Int($0.rounded()) }
        )
    }

    /// How it went, whole: under a name in a list, « Plus long » alone could speak of anything.
    private static func said(_ verdict: SessionVerdict) -> String {
        switch verdict {
        case .asPlanned: String(localized: "Comme prévu")
        case .shorter: String(localized: "Plus courte que prévu")
        case .longer: String(localized: "Plus longue que prévu")
        case .different: String(localized: "Différente du plan")
        case .harder, .easier: verdict.label
        }
    }

    /// A session done: as it was planned, else by the sport the watch named, else by its own title.
    nonisolated static func titled(_ planned: String?, or title: String?, face: SteelSport, type: V1ActivityType) -> (name: String, detail: String?) {
        if let planned = planned.named { return titled(planned, sport: type) }
        // Without the watch's own word, the title is left as it is.
        guard face.label != type.label else { return titled(title, sport: type) }
        if let named = face.titled(title) { return named }
        let own = titled(title, sport: type)
        return (own.name, own.detail ?? (own.name.localizedCaseInsensitiveCompare(face.label) == .orderedSame ? nil : face.label))
    }

    /// « Course · Tempo » is « Tempo »: the sign beside it already says the sport. « Mobilité · Hanches »
    /// is « Mobilité », and « Hanches » its detail.
    nonisolated static func titled(_ raw: String?, sport: V1ActivityType) -> (name: String, detail: String?) {
        let title = raw?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !title.isEmpty else { return (sport.label, nil) }
        let parts = title.components(separatedBy: " · ")
        guard parts.count > 1, let head = parts.first else { return (title, nil) }
        let rest = parts.dropFirst().joined(separator: " · ")
        return head.compare(sport.label, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame
            ? (rest.capitalizedStart, nil)
            : (head, rest.capitalizedStart)
    }

    /// Where an intensity sits on the scale of heat.
    nonisolated static func effort(of intensity: String?) -> Double {
        switch intensity.flatMap({ PlannedSessionIntensity(rawValue: $0.uppercased()) }) {
        case .recovery: 0.46
        case .endurance, nil: 0.56
        case .tempo: 0.72
        case .threshold: 0.86
        case .vo2max, .race: 1
        }
    }

    /// How many exercises a strength session holds: one of them, « 1 × 10 par côté », says nothing of the rest.
    private static func exercises(of item: V1PlannedSessionItem) -> String? {
        let count = StrengthExerciseDraft.exercises(in: item.strengthPrescription).filter(\.isNamed).count
        return count > 0 ? SteelLiftWords.count(count) : nil
    }

    /// The step that makes the session: « 22 min, 5:20 à 5:38 ».
    private static func mainStep(of item: V1PlannedSessionItem) -> String? {
        guard let steps = item.breakdown?.steps else { return nil }
        let work = steps.filter { $0.kind == "interval" }
        guard let main = (work.isEmpty ? steps : work).max(by: { ($0.seconds ?? 0) < ($1.seconds ?? 0) }) else { return nil }
        // « 45 min » says more than « Bloc »; a step without a length keeps its own words.
        let length = main.seconds.flatMap { $0 >= 60 ? SteelWords.duration(Int(($0 / 60).rounded())) : nil } ?? main.detail ?? main.label
        let head = main.repeatCount > 1 ? "\(main.repeatCount) × \(length)" : length
        return [head, main.target].compactMap(\.self).joined(separator: ", ")
    }

    private static func shape(of item: V1PlannedSessionItem) -> [SteelSession.Stretch]? {
        SteelLegReading.shape(of: SteelLegReading.legs(of: item))
    }

    static func weekday(_ date: Date, _ calendar: Calendar) -> Int {
        (calendar.component(.weekday, from: date) + 5) % 7
    }

    static func hour(of date: Date, _ calendar: Calendar) -> Double {
        let parts = calendar.dateComponents([.hour, .minute], from: date)
        return Double(parts.hour ?? 0) + Double(parts.minute ?? 0) / 60
    }

    /// « 18:30 » in hours.
    static func clock(_ text: String?) -> Double? {
        guard let parts = text?.split(separator: ":"), parts.count >= 2, let hour = Double(parts[0]), let minute = Double(parts[1])
        else { return nil }
        return hour + minute / 60
    }
}

nonisolated enum SteelWords {
    /// « à » before an hour or a load; alone in the catalog, it is the « à » of « de 5 à 6 ».
    static var at: String { String(localized: "à \("")").trimmingCharacters(in: .whitespaces) }

    /// The end of « Tu te sens comment ? »: English asks “How do you feel?”, and « comment ? » alone is “how?”.
    static var feeling: String { AppLanguage.current == .french ? String(localized: "comment ?") : "you feel?" }

    /// « 18 h », « 18 h 05 »; « 18:05 » in English, where « 18 h » is a length.
    static func clock(_ hour: Double) -> String { clock(hour, in: .current) }

    static func clock(_ hour: Double, in language: AppLanguage) -> String {
        let minutes = Int((hour * 60).rounded())
        let (h, m) = (minutes / 60 % 24, minutes % 60)
        if language != .french { return "\(h):\(String(format: "%02d", m))" }
        return m == 0 ? String(localized: "\(h) h") : String(localized: "\(h) h \(String(format: "%02d", m))")
    }

    /// « Aujourd’hui, 18 h », « Samedi 26, 18 h ».
    static func moment(_ day: Date, hour: Double?, now: Date = .now, calendar: Calendar = .current) -> String {
        let name: String = if calendar.isDate(day, inSameDayAs: now) {
            String(localized: "Aujourd’hui")
        } else if calendar.date(byAdding: .day, value: 1, to: now).map({ calendar.isDate(day, inSameDayAs: $0) }) == true {
            String(localized: "Demain")
        } else {
            date(day, now: now, calendar: calendar)
        }
        return [name, hour.map(clock)].compactMap(\.self).joined(separator: ", ")
    }

    /// « Mercredi 9 », with its month once it is further than a month away.
    static func date(_ day: Date, now: Date = .now, calendar: Calendar = .current) -> String {
        let isNear = abs(day.timeIntervalSince(now)) < 20 * 86_400
        let format = Date.FormatStyle.dateTime.weekday(.wide).day().locale(AppLanguage.locale)
        return day.formatted(isNear ? format : Date.FormatStyle.dateTime.day().month(.wide).locale(AppLanguage.locale)).capitalizedStart
    }

    /// A day in the middle of a line: French writes « mercredi » small there, English never does.
    static func inline(_ day: String) -> String {
        AppLanguage.current == .french ? day.lowercasedFirst : day
    }

    static func duration(_ minutes: Int) -> String { SharpitFigureFormat.duration(minutes: Double(minutes)) }

    static func longDuration(_ minutes: Int) -> String {
        minutes < 60 ? String(localized: "\(minutes) minutes") : duration(minutes)
    }
}

nonisolated extension String {
    var capitalizedStart: String { prefix(1).uppercased() + dropFirst() }
    var lowercasedFirst: String { prefix(1).lowercased() + dropFirst() }
}
