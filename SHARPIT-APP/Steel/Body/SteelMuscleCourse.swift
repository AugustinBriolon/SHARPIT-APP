import Foundation

/// The muscles through the days around one (SHARPIT ADR-265): what the rail draws, and what is said at each moment of it.
struct SteelMuscleCourse: Equatable {
    struct Session: Equatable, Identifiable {
        let id: String
        let type: V1ActivityType
        let at: Date
        let isPlanned: Bool
        let doses: [String: Double]
    }

    /// A session's part in what is left of a muscle's fatigue.
    struct Source: Equatable, Identifiable {
        /// Nil for all that came before, together.
        let session: Session?
        let share: Double
        var id: String { session?.id ?? "rest" }
    }

    /// From there up, a muscle is ready.
    static let ready = 80

    let now: Date
    let times: [Date]
    let freshness: [String: [Int]]
    let sessions: [Session]
    private let halfLives: [String: Double]

    /// The athlete's wall clock is written as UTC: its days are read the same way.
    static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar
    }()

    init?(_ timeline: V1MuscleTimeline?) {
        let read = Date.ISO8601FormatStyle(includingFractionalSeconds: true)
        guard let timeline, let now = try? read.parse(timeline.now) else { return nil }
        times = timeline.times.compactMap { try? read.parse($0) }
        guard times.count == timeline.times.count, times.count > 1 else { return nil }
        self.now = now
        freshness = timeline.freshness.filter { [times] in $0.value.count == times.count }
        halfLives = timeline.halfLifeHours
        sessions = timeline.sessions.compactMap { session in
            (try? read.parse(session.at)).map { Session(id: session.id, type: session.type, at: $0, isPlanned: session.isPlanned, doses: session.doses) }
        }
    }

    var span: ClosedRange<Date> { times[0]...times[times.count - 1] }
    /// Those drawn on the rail; older ones only explain a fatigue.
    var shown: [Session] { sessions.filter { span.contains($0.at) } }

    func percent(_ muscle: String, at moment: Date) -> Int? {
        guard let values = freshness[muscle] else { return nil }
        guard let next = times.firstIndex(where: { $0 >= moment }) else { return values.last }
        guard next > 0, times[next] > moment else { return values[next] }
        let share = moment.timeIntervalSince(times[next - 1]) / times[next].timeIntervalSince(times[next - 1])
        return Int((Double(values[next - 1]) + Double(values[next] - values[next - 1]) * share).rounded())
    }

    /// The muscles as they stand at a moment. What was said of one holds from now on.
    func entries(at moment: Date, from entries: [V1MuscleFreshnessEntry]) -> [V1MuscleFreshnessEntry] {
        entries.map { entry in
            guard let percent = percent(entry.muscle, at: moment) else { return entry }
            return V1MuscleFreshnessEntry(
                muscle: entry.muscle, freshnessPct: percent, state: percent >= Self.ready ? .recovered : percent >= 40 ? .fatigued : .exhausted,
                lastLoadedAt: entry.lastLoadedAt, overriddenAt: moment < now ? nil : entry.overriddenAt
            )
        }
    }

    /// The one the rail follows when none was touched: the one that goes the lowest.
    var lead: String? { freshness.min { ($0.value.min() ?? 100, $0.key) < ($1.value.min() ?? 100, $1.key) }?.key }

    /// When a muscle is ready and stays so; nil past the days read.
    func readyMoment(_ muscle: String, after moment: Date) -> Date? {
        guard let values = freshness[muscle] else { return nil }
        let last = times.indices.last { times[$0] >= moment && values[$0] < Self.ready }
        guard let last else { return moment }
        return last + 1 < times.count ? times[last + 1] : nil
    }

    /// The sessions still to come between two moments.
    func planned(from start: Date, to end: Date) -> [Session] { sessions.filter { $0.isPlanned && !$0.doses.isEmpty && $0.at > start && $0.at <= end } }

    /// Where a muscle's fatigue comes from at a moment, the heaviest first. Under a twentieth, a session joins the rest.
    func sources(of muscle: String, at moment: Date) -> [Source] {
        let half = halfLives[muscle] ?? 30
        let left = sessions.filter { $0.at <= moment }.compactMap { session in
            session.doses[muscle].map { (session, $0 * pow(0.5, moment.timeIntervalSince(session.at) / 3_600 / half)) }
        }
        let whole = left.reduce(0) { $0 + $1.1 }
        guard whole > 0 else { return [] }
        let named = left.filter { $0.1 / whole >= 0.05 }.sorted { $0.1 > $1.1 }.prefix(3)
        let rest = 1 - named.reduce(0) { $0 + $1.1 } / whole
        return named.map { Source(session: $0.0, share: $0.1 / whole) } + (rest >= 0.01 ? [Source(session: nil, share: rest)] : [])
    }
}

/// What the page says of the muscles, at each moment of the rail.
enum SteelMuscleWords {
    /// « tes cuisses et tes fessiers »: two muscles of one place are said once; three places of the legs are the legs. Nil
    /// past that.
    static func places(_ muscles: [String]) -> String? {
        var said: [String] = []
        for muscle in muscles.compactMap(Muscle.init(rawValue:)).map(SteelMuscles.said) where !said.contains(muscle) { said.append(muscle) }
        let legs = [Muscle.glutes, .quads, .calves].map(SteelMuscles.said)
        if said.count > 2, said.allSatisfy(legs.contains) { return String(localized: "tes jambes") }
        return said.isEmpty || said.count > 2 ? nil : said.formatted(.list(type: .and).locale(AppLanguage.locale))
    }

    static func name(_ type: V1ActivityType) -> String {
        switch type {
        case .run: String(localized: "ta course")
        case .bike: String(localized: "ton vélo")
        case .swim: String(localized: "ta natation")
        case .strength: String(localized: "ta force")
        case .hike: String(localized: "ta randonnée")
        case .triathlon: String(localized: "ton triathlon")
        case .other: String(localized: "ta séance")
        }
    }

    /// « hier », « demain », « jeudi ».
    static func day(_ date: Date, from now: Date) -> String {
        let calendar = SteelMuscleCourse.calendar, days = calendar.dateComponents([.day], from: calendar.startOfDay(for: now), to: calendar.startOfDay(for: date)).day ?? 0
        return switch days {
        case -1: String(localized: "Hier").lowercasedFirst
        case 0: String(localized: "aujourd’hui")
        case 1: String(localized: "demain")
        default: weekday(date)
        }
    }

    private static func weekday(_ date: Date) -> String {
        date.formatted(Date.FormatStyle(locale: AppLanguage.locale, calendar: SteelMuscleCourse.calendar, timeZone: .gmt).weekday(.wide))
    }

    /// « ce soir », « demain matin », « lundi après-midi ».
    static func moment(_ date: Date, from now: Date) -> String {
        let hour = SteelMuscleCourse.calendar.component(.hour, from: date), isToday = SteelMuscleCourse.calendar.isDate(date, inSameDayAs: now), day = day(date, from: now)
        return switch hour {
        case ..<5: isToday ? String(localized: "cette nuit") : String(localized: "\(day) dans la nuit")
        case ..<12: isToday ? String(localized: "ce matin") : String(localized: "\(day) matin")
        case ..<18: isToday ? String(localized: "cet après-midi") : String(localized: "\(day) après-midi")
        default: isToday ? String(localized: "ce soir") : String(localized: "\(day) soir")
        }
    }

    private static func when(_ session: SteelMuscleCourse.Session, from now: Date) -> String {
        guard SteelMuscleCourse.calendar.isDate(session.at, inSameDayAs: now) else { return day(session.at, from: now) }
        return session.at.formatted(Date.FormatStyle(locale: AppLanguage.locale, calendar: SteelMuscleCourse.calendar, timeZone: .gmt).hour().minute())
    }

    /// « En forme lundi matin. », or what is about to end it: « En forme, avant ta course de 11:15. »
    static func ready(_ muscles: [String], in course: SteelMuscleCourse, after moment: Date) -> String {
        if muscles.allSatisfy({ (course.percent($0, at: moment) ?? 100) >= SteelMuscleCourse.ready }) {
            let next = course.planned(from: max(moment, course.now), to: course.span.upperBound).first { session in muscles.contains { (course.percent($0, at: session.at) ?? 100) < SteelMuscleCourse.ready } }
            return next.map { String(localized: "En forme, avant \(name($0.type)) de \(when($0, from: course.now)).") } ?? String(localized: "En forme.")
        }
        let moments = muscles.map { course.readyMoment($0, after: moment) }
        guard let last = moments.compactMap(\.self).max(), !moments.contains(nil) else { return String(localized: "Encore plus de deux jours de repos.") }
        return String(localized: "En forme \(self.moment(last, from: course.now)).")
    }

    /// The two lines under the body.
    static func said(of tired: [String], in course: SteelMuscleCourse, at moment: Date) -> (title: String, note: String) {
        let places = places(tired), isNow = abs(moment.timeIntervalSince(course.now)) < 60
        if isNow {
            let title = tired.isEmpty ? String(localized: "Tous tes muscles sont prêts.") : places.map { String(localized: "Encore un peu pour \($0).") } ?? String(localized: "Plusieurs muscles récupèrent.")
            // What is about to change it all comes before when it ends.
            if let next = course.planned(from: course.now, to: course.span.upperBound).first {
                let loaded = next.doses.sorted { ($0.value, $1.key) > ($1.value, $0.key) }.map(\.key)
                if let places = self.places(Array(loaded.prefix(2))) { return (title, String(localized: "\(name(next.type).capitalizedFirst) de \(when(next, from: course.now)) va recharger \(places).")) }
            }
            return (title, tired.isEmpty ? String(localized: "Rien ne te retient.") : ready(tired, in: course, after: moment))
        }
        let when = self.moment(moment, from: course.now).capitalizedFirst
        if moment < course.now {
            let just = course.sessions.last { !$0.isPlanned && !$0.doses.isEmpty && $0.at <= moment && moment.timeIntervalSince($0.at) < 4 * 3_600 }
            return (
                just.map { String(localized: "\(when), après \(name($0.type)).") } ?? "\(when).",
                tired.isEmpty ? String(localized: "Tout était prêt.") : places.map { String(localized: "Il fallait ménager \($0).") } ?? String(localized: "Plusieurs muscles récupéraient.")
            )
        }
        let coming = course.planned(from: course.now, to: moment)
        let title = tired.isEmpty ? String(localized: "\(when), tout est prêt.") : places.map { String(localized: "\(when), encore un peu pour \($0).") } ?? String(localized: "\(when), plusieurs muscles récupèrent.")
        return switch coming.count {
        case 0: (title, String(localized: "Si tu te reposes d’ici là."))
        case 1: (title, String(localized: "En comptant \(name(coming[0].type)) de \(self.when(coming[0], from: course.now))."))
        default: (title, String(localized: "En comptant tes \(coming.count) séances prévues."))
        }
    }
}
