import Foundation

/// A done session as its form edits it — logged by hand, or one already recorded.
///
/// A value, so the form compares it with where it started: an edit carries only what changed
/// (`changes(from:)`). The contract is the web's `createActivitySchema` /
/// `updateActivitySchema`: the duration in seconds, the measures under the sport's own
/// metrics (`runMetrics`, `hikeMetrics`, …), the sets of a strength session as a whole list.
struct ActivityDraft: Equatable {
    /// The sports a session can be logged in by hand; a triathlon is recorded by a watch.
    static let sports: [V1ActivityType] = [.run, .bike, .swim, .strength, .hike, .other]

    var sport: V1ActivityType = .run
    var date: Date
    var title = ""
    var durationMin: Int? = 45
    /// Kilometres on land, metres in the water — as the athlete counts them.
    var distanceText = ""
    var elevationText = ""
    var avgHrText = ""
    var rpe: Int?
    var feeling: SessionFeeling?
    var notes = ""
    var exercises: [StrengthExerciseDraft] = []

    /// A session finished just now, an hour after it started.
    static func new(now: Date = .now) -> ActivityDraft {
        ActivityDraft(date: now.addingTimeInterval(-3600))
    }

    init(date: Date) {
        self.date = date
    }

    init(detail: V1ActivityDetail) {
        sport = detail.type
        date = detail.date
        title = detail.title ?? ""
        durationMin = detail.duration.map { Int(($0 / 60).rounded()) }
        if let distance = detail.distanceM {
            distanceText = detail.type == .swim ? Self.number(distance) : Self.number(distance / 1000, digits: 2)
        }
        elevationText = detail.elevationM.map { Self.number($0) } ?? ""
        avgHrText = detail.avgHr.map { Self.number($0) } ?? ""
        rpe = detail.rpe.map { Int($0.rounded()) }
        feeling = SessionFeeling(stored: detail.feeling)
        notes = detail.notes ?? ""
        exercises = detail.strengthSets.map {
            var exercise = StrengthExerciseDraft(name: $0.exercise, sets: $0.sets, reps: $0.reps, weightKg: $0.weightKg, durationSec: $0.durationSec)
            exercise.rpe = $0.rpe
            exercise.kind = StrengthSetKind(server: $0.kind)
            return exercise
        }
    }

    // MARK: - What the sport measures

    var measuresDistance: Bool { [.run, .bike, .swim, .hike].contains(sport) }

    /// Seconds per km on foot, per 100 m in the water; nil when the sport has no pace or the
    /// distance or duration is missing.
    var paceSeconds: Double? {
        guard let distanceM, distanceM > 0, let durationMin, durationMin > 0 else { return nil }
        let seconds = Double(durationMin * 60)
        switch sport {
        case .run: return seconds / (distanceM / 1000)
        case .swim: return seconds / (distanceM / 100)
        default: return nil
        }
    }

    var paceUnit: String { sport == .swim ? "/100 m" : "/km" }

    /// « 5:30 /km », or nil while the pace cannot be told.
    var paceText: String? {
        guard let paceSeconds, let total = Int(exactly: paceSeconds.rounded()) else { return nil }
        return String(format: "%d:%02d %@", total / 60, total % 60, paceUnit)
    }

    /// « 24,7 km/h » for a ride, which reads in speed rather than pace; nil while it cannot be told.
    var speedText: String? {
        guard sport == .bike, let distanceM, distanceM > 0, let durationMin, durationMin > 0 else { return nil }
        let kmh = distanceM / 1000 / (Double(durationMin) / 60)
        return "\(kmh.formatted(.number.precision(.fractionLength(1)).locale(AppLanguage.locale))) km/h"
    }

    static let durationRange = 5...1440

    /// The word for an RPE on the 1–10 scale.
    static func effortWord(_ rpe: Int) -> String {
        switch rpe {
        case ...2: String(localized: "Très facile")
        case 3...4: String(localized: "Facile")
        case 5...6: String(localized: "Modéré")
        case 7...8: String(localized: "Difficile")
        default: String(localized: "Maximal")
        }
    }

    /// Moves the duration by `minutes`, starting from 45 when none is set, kept inside the range.
    mutating func adjustDuration(by minutes: Int) {
        let next = (durationMin ?? 45) + minutes
        durationMin = min(max(next, Self.durationRange.lowerBound), Self.durationRange.upperBound)
    }

    /// Puts the session on the day `daysAgo` days back, keeping its time of day.
    mutating func move(toDaysAgo daysAgo: Int, now: Date = .now, calendar: Calendar = .current) {
        guard let day = calendar.date(byAdding: .day, value: -daysAgo, to: now) else { return }
        let time = calendar.dateComponents([.hour, .minute], from: date)
        var parts = calendar.dateComponents([.year, .month, .day], from: day)
        parts.hour = time.hour
        parts.minute = time.minute
        if let moved = calendar.date(from: parts) { date = min(moved, now) }
    }

    var measuresElevation: Bool { [.run, .bike, .hike].contains(sport) }
    var measuresHeartRate: Bool { [.run, .hike].contains(sport) }
    var isStrength: Bool { sport == .strength }
    var distanceUnit: String { sport == .swim ? "m" : "km" }

    /// What keeps the form from being sent, worded for the athlete; nil when it can go.
    var missingRequirement: String? {
        if date > .now.addingTimeInterval(300) { return String(localized: "Une séance faite ne peut pas être dans le futur.") }
        if measuresDistance, !distanceText.isEmpty, distanceM == nil { return String(localized: "La distance n’est pas un nombre.") }
        if measuresElevation, !elevationText.isEmpty, Self.parse(elevationText) == nil { return String(localized: "Le dénivelé n’est pas un nombre.") }
        if measuresHeartRate, !avgHrText.isEmpty, Self.parse(avgHrText) == nil { return String(localized: "La fréquence cardiaque n’est pas un nombre.") }
        if isStrength, !exercises.contains(where: \.isNamed) { return String(localized: "Ajoute au moins un exercice.") }
        return nil
    }

    // MARK: - Payloads

    /// Every field, for `POST /api/v1/activities`.
    func creation() -> [String: JSONValue] {
        var fields: [String: JSONValue] = [
            "type": .string(sport.rawValue),
            "date": .string(APIDate.withOffset(date)),
        ]
        fields["title"] = Self.text(title)
        fields["duration"] = durationSeconds
        fields["rpe"] = rpe.map { .number(Double($0)) } ?? .null
        fields["feeling"] = feeling.map { .string($0.storedValue) } ?? .null
        fields["notes"] = Self.text(notes)
        if let metrics = metrics(), let key = metricsKey {
            fields[key] = metrics
        }
        if isStrength {
            fields["strengthSets"] = strengthSets
        }
        return fields
    }

    /// The fields that differ from `original`, for `PATCH /api/v1/activities/[id]`.
    func changes(from original: ActivityDraft) -> [String: JSONValue] {
        var fields: [String: JSONValue] = [:]
        let sportChanged = sport != original.sport
        if sportChanged { fields["type"] = .string(sport.rawValue) }
        if date != original.date { fields["date"] = .string(APIDate.withOffset(date)) }
        if title != original.title { fields["title"] = Self.text(title) }
        if durationMin != original.durationMin { fields["duration"] = durationSeconds }
        if rpe != original.rpe { fields["rpe"] = rpe.map { .number(Double($0)) } ?? .null }
        if feeling != original.feeling { fields["feeling"] = feeling.map { .string($0.storedValue) } ?? .null }
        if notes != original.notes { fields["notes"] = Self.text(notes) }

        // A new sport takes its measures whole; the same sport only the ones that moved.
        if let key = metricsKey {
            let changed = sportChanged ? metrics() : metrics(changedFrom: original)
            if let changed { fields[key] = changed }
        }
        // The server rewrites the sets from the list, and only reads them with the type.
        if isStrength, sportChanged || exercises != original.exercises {
            fields["type"] = .string(sport.rawValue)
            fields["strengthSets"] = strengthSets
        }
        return fields
    }

    private var durationSeconds: JSONValue {
        durationMin.map { .number(Double($0 * 60)) } ?? .null
    }

    private var metricsKey: String? {
        switch sport {
        case .run: "runMetrics"
        case .bike: "bikeMetrics"
        case .swim: "swimMetrics"
        case .hike: "hikeMetrics"
        default: nil
        }
    }

    private var paceKey: String? {
        switch sport {
        case .run: "paceSecPerKm"
        case .swim: "avgPaceSecPer100m"
        default: nil
        }
    }

    private var distanceM: Double? {
        guard let value = Self.parse(distanceText) else { return nil }
        return sport == .swim ? value : value * 1000
    }

    /// The sport's measures; nil when none is given, so a session logged without them sends none.
    private func metrics(changedFrom original: ActivityDraft? = nil) -> JSONValue? {
        var object: [String: JSONValue] = [:]
        if measuresDistance, original.map({ $0.distanceText != distanceText }) ?? !distanceText.isEmpty {
            object["distanceM"] = distanceM.map(JSONValue.number) ?? .null
        }
        // The pace follows distance and duration, so it moves with either.
        let paceMoved = original.map { $0.distanceText != distanceText || $0.durationMin != durationMin } ?? true
        if paceMoved, let paceKey, !(original == nil && paceSeconds == nil) {
            object[paceKey] = paceSeconds.map(JSONValue.number) ?? .null
        }
        if measuresElevation, original.map({ $0.elevationText != elevationText }) ?? !elevationText.isEmpty {
            object["elevationM"] = Self.parse(elevationText).map(JSONValue.number) ?? .null
        }
        if measuresHeartRate, original.map({ $0.avgHrText != avgHrText }) ?? !avgHrText.isEmpty {
            object["avgHr"] = Self.parse(avgHrText).map { .number($0.rounded()) } ?? .null
        }
        return object.isEmpty ? nil : .object(object)
    }

    private var strengthSets: JSONValue {
        .array(exercises.filter(\.isNamed).enumerated().map { order, exercise in
            var object: [String: JSONValue] = [
                "exercise": .string(exercise.name.trimmingCharacters(in: .whitespacesAndNewlines)),
                "sets": .number(Double(exercise.sets)),
                // A done set counts at least one repetition (including a timed hold).
                "reps": .number(Double(max(exercise.reps, 1))),
                "weightKg": exercise.weightKg.map(JSONValue.number) ?? .null,
                "order": .number(Double(order)),
            ]
            if let durationSec = exercise.durationSec {
                object["durationSec"] = .number(Double(durationSec))
            }
            if let rpe = exercise.rpe {
                object["rpe"] = .number(Double(rpe))
            }
            if let kind = exercise.kind.serverValue {
                object["kind"] = .string(kind)
            }
            // An exercise of the athlete's own says which zone it works: kept with its sets.
            if let notes = exercise.notes, !notes.isEmpty {
                object["notes"] = .string(notes)
            }
            return .object(object)
        })
    }

    // MARK: - Text

    /// Accepts the French decimal comma.
    static func parse(_ text: String) -> Double? {
        let trimmed = text.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")
        guard let value = Double(trimmed), value >= 0 else { return nil }
        return value
    }

    static func number(_ value: Double, digits: Int = 0) -> String {
        let formatter = NumberFormatter()
        formatter.locale = AppLanguage.locale
        formatter.minimumFractionDigits = 0
        formatter.maximumFractionDigits = digits
        formatter.usesGroupingSeparator = false
        return formatter.string(from: NSNumber(value: value)) ?? String(value)
    }

    private static func text(_ value: String) -> JSONValue {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? .null : .string(trimmed)
    }
}
