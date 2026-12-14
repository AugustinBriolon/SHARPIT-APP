import Foundation

nonisolated struct V1PlannedSessionItem: Decodable, Sendable, Hashable, Identifiable {
    let id: String
    let date: Date
    /// "HH:mm", athlete-local, when the session has a time — the coach places it in a free slot.
    let startTime: String?
    let title: String?
    let type: String?
    let durationMin: Int?
    let intensity: String?
    let load: Double?
    let notes: String?
    /// The written déroulé, as the athlete or the coach wrote it.
    let description: String?
    /// The strength exercises as the server stores them, kept whole: an edit sends back what
    /// it does not show (the watch's exercise, the movement's intent) untouched.
    let strengthPrescription: JSONValue?
    /// The structured endurance steps, kept only to know they exist — the app does not edit them.
    let endurancePrescription: JSONValue?
    let goalId: String?
    let completed: Bool?
    let activityId: String?
    let activity: V1PlannedSessionActivitySummary?
    /// What to actually do, with endurance targets already resolved against the athlete's
    /// thresholds. Server-side, so the app never resolves a band itself. Absent on payloads written before the field existed.
    let breakdown: V1PlannedSessionBreakdown?
    /// Shared by the legs of one brick — a multisport chain done without a break.
    let brickGroupId: String?
    /// The leg's place in its brick, 0 first.
    let brickOrder: Int?
    /// One of the week's two or three key sessions (SHARPIT F2); false on payloads written
    /// before the field existed.
    let isKey: Bool
    /// Why the coach wrote this session — Decision Memory rationale; absent on older payloads.
    let rationale: String?
    /// The Garmin workout this session was last sent as, nil when it never reached the watch.
    let garminWorkoutId: String?
    /// The day that workout was scheduled on, "yyyy-MM-dd": a moved session no longer matches.
    let garminWorkoutScheduledDate: String?
    /// What the forecast asks of the session (`environmentContext`), nil until the server read it.
    let conditions: V1SessionConditions?
    /// The newest accepted change that rewrote this session (a morning recalibration), nil when
    /// none did or on older payloads.
    let change: V1PlannedSessionChange?

    enum CodingKeys: String, CodingKey {
        case id, date, startTime, title, type, durationMin, intensity, load, notes, breakdown
        case description, strengthPrescription, endurancePrescription
        case goalId, completed, activityId, activity, brickGroupId, brickOrder, isKey, rationale
        case garminWorkoutId, garminWorkoutScheduledDate
        case conditions = "environmentContext"
        case change
    }

    init(
        id: String,
        date: Date,
        startTime: String? = nil,
        title: String? = nil,
        type: String? = nil,
        durationMin: Int? = nil,
        intensity: String? = nil,
        load: Double? = nil,
        notes: String? = nil,
        description: String? = nil,
        strengthPrescription: JSONValue? = nil,
        endurancePrescription: JSONValue? = nil,
        goalId: String? = nil,
        completed: Bool? = nil,
        activityId: String? = nil,
        activity: V1PlannedSessionActivitySummary? = nil,
        breakdown: V1PlannedSessionBreakdown? = nil,
        brickGroupId: String? = nil,
        brickOrder: Int? = nil,
        isKey: Bool = false,
        rationale: String? = nil,
        garminWorkoutId: String? = nil,
        garminWorkoutScheduledDate: String? = nil,
        conditions: V1SessionConditions? = nil,
        change: V1PlannedSessionChange? = nil
    ) {
        self.id = id
        self.date = date
        self.startTime = startTime
        self.title = title
        self.type = type
        self.durationMin = durationMin
        self.intensity = intensity
        self.load = load
        self.notes = notes
        self.description = description
        self.strengthPrescription = strengthPrescription
        self.endurancePrescription = endurancePrescription
        self.goalId = goalId
        self.completed = completed
        self.activityId = activityId
        self.activity = activity
        self.breakdown = breakdown
        self.brickGroupId = brickGroupId
        self.brickOrder = brickOrder
        self.isKey = isKey
        self.rationale = rationale
        self.garminWorkoutId = garminWorkoutId
        self.garminWorkoutScheduledDate = garminWorkoutScheduledDate
        self.conditions = conditions
        self.change = change
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        date = try Date.fromPlannedAPI(container.decode(String.self, forKey: .date))
        startTime = try? container.decodeIfPresent(String.self, forKey: .startTime)
        title = try container.decodeIfPresent(String.self, forKey: .title).named
        type = try container.decodeIfPresent(String.self, forKey: .type)
        durationMin = try container.decodeIfPresent(Int.self, forKey: .durationMin)
        intensity = try container.decodeIfPresent(String.self, forKey: .intensity)
        load = try container.decodeIfPresent(Double.self, forKey: .load)
        notes = try container.decodeIfPresent(String.self, forKey: .notes)
        description = try? container.decodeIfPresent(String.self, forKey: .description)
        strengthPrescription = Self.present(try? container.decodeIfPresent(JSONValue.self, forKey: .strengthPrescription))
        endurancePrescription = Self.present(try? container.decodeIfPresent(JSONValue.self, forKey: .endurancePrescription))
        goalId = try container.decodeIfPresent(String.self, forKey: .goalId)
        completed = try container.decodeIfPresent(Bool.self, forKey: .completed)
        activityId = try container.decodeIfPresent(String.self, forKey: .activityId)
        activity = try container.decodeIfPresent(V1PlannedSessionActivitySummary.self, forKey: .activity)
        breakdown = try container.decodeIfPresent(
            V1PlannedSessionBreakdown.self,
            forKey: .breakdown
        )
        brickGroupId = try container.decodeIfPresent(String.self, forKey: .brickGroupId)
        brickOrder = try container.decodeIfPresent(Int.self, forKey: .brickOrder)
        isKey = (try? container.decodeIfPresent(Bool.self, forKey: .isKey)) ?? false
        rationale = try container.decodeIfPresent(String.self, forKey: .rationale)
        garminWorkoutId = try? container.decodeIfPresent(String.self, forKey: .garminWorkoutId)
        garminWorkoutScheduledDate = try? container.decodeIfPresent(String.self, forKey: .garminWorkoutScheduledDate)
        conditions = try? container.decodeIfPresent(V1SessionConditions.self, forKey: .conditions)
        change = try? container.decodeIfPresent(V1PlannedSessionChange.self, forKey: .change)
    }

    /// A JSON `null` read as absent, so « has a prescription » is one nil check.
    private static func present(_ value: JSONValue?) -> JSONValue? {
        guard let value, value != .null else { return nil }
        return value
    }

    var displayType: String {
        type == nil ? String(localized: "Séance") : activityType.label
    }

    var activityType: V1ActivityType {
        V1ActivityType(rawValue: type?.uppercased() ?? "") ?? .other
    }

    var symbolName: String { activityType.symbolName }
}

extension Date {
    nonisolated static func fromPlannedAPI(_ value: String) throws -> Date {
        if let date = APIDate.instant(value) ?? APIDate.day(value) { return date }
        throw DecodingError.dataCorrupted(.init(codingPath: [], debugDescription: "Invalid planned session date"))
    }
}

/// A session's breakdown, resolved for reading.
///
/// Endurance and strength arrive as one row shape: the reader wants an ordered list of
/// what to do, not two vocabularies.
/// Encodable too: the app keeps the last one read per session (`ActivityDiskCache`).
nonisolated struct V1PlannedSessionBreakdown: Codable, Sendable, Hashable {
    let steps: [V1PlannedSessionStep]
    /// True when the session carried no structure and this was inferred from duration
    /// and intensity — worth saying, because the athlete did not write it.
    let derived: Bool
    /// Athlete-facing reasons a target could not be resolved.
    let warnings: [String]
    /// Warm-up before and stretches after (SHARPIT ADR-114); endurance sessions only, absent
    /// from an older server.
    let routines: V1SessionRoutines?

    init(
        steps: [V1PlannedSessionStep], derived: Bool = false, warnings: [String] = [],
        routines: V1SessionRoutines? = nil
    ) {
        self.steps = steps
        self.derived = derived
        self.warnings = warnings
        self.routines = routines
    }
}

/// The session's joint warm-up and its stretches: the sport's, completed for the athlete's
/// zones, or the coach's when written for this session.
nonisolated struct V1SessionRoutines: Codable, Sendable, Hashable {
    let warmup: V1SessionRoutine
    let cooldown: V1SessionRoutine
}

nonisolated struct V1SessionRoutine: Codable, Sendable, Hashable {
    let moves: [V1RoutineMove]
    let minutes: Int
    /// `coach` when written for this very session, `library` otherwise.
    let source: String
    /// True for the stretches (SHARPIT ADR-115). Absent on payloads written before it.
    var optional: Bool? = nil
    /// What the athlete said they did with it, as the server stores it; nil until said.
    var status: String? = nil

    var isCustom: Bool { source == "coach" }
    var isOptional: Bool { optional ?? false }
    /// An unknown word from a newer server reads as unsaid rather than failing the decode.
    var routineStatus: V1RoutineStatus? { status.flatMap(V1RoutineStatus.init(rawValue:)) }
}

/// Which routine of a session: the warm-up before, or the stretches after.
nonisolated enum V1RoutinePart: Sendable {
    case warmup, cooldown

    /// The planned session's field that stores what the athlete said of it.
    var statusField: String {
        switch self {
        case .warmup: "warmupStatus"
        case .cooldown: "cooldownStatus"
        }
    }
}

nonisolated enum V1RoutineStatus: String, CaseIterable, Sendable {
    case done = "DONE"
    case shortened = "SHORTENED"
    case skipped = "SKIPPED"

    var label: String {
        switch self {
        case .done: String(localized: "Fait")
        case .shortened: String(localized: "Raccourci")
        case .skipped: String(localized: "Sauté")
        }
    }
}

nonisolated struct V1RoutineMove: Codable, Sendable, Hashable {
    let name: String
    let dose: String
    let cue: String?
}

nonisolated struct V1PlannedSessionStep: Codable, Sendable, Hashable, Identifiable {
    let key: String
    let label: String
    let detail: String?
    let target: String?
    /// Steps sharing a group are done together, `repeatCount` times. Absent on payloads
    /// written before the field existed.
    let group: String?
    /// Repetitions of the group this step belongs to. 1 for a plain step.
    /// Named around Swift's `repeat` keyword; the wire key stays `repeat`.
    let repeatCount: Int
    let notes: String?
    /// Endurance only, from a server that sends them: what the step is (`warmup`, `interval`,
    /// `recovery`, `rest`, `cooldown`) and how long it lasts when it is timed.
    var kind: String?
    var seconds: Double?
    /// Endurance only, on an easy step with no target (server ADR-191): the one bound worth
    /// respecting (« max 5:38/km ») and the effort to feel (« RPE 2–4 · monte progressivement »).
    /// A guide, never a target: shown quieter than one, and never alerted on by the watch.
    var guideCeiling: String?
    var guideFeel: String?

    var id: String { key }

    enum CodingKeys: String, CodingKey {
        case key, label, detail, target, group, notes, kind, seconds, guideCeiling, guideFeel
        case repeatCount = "repeat"
    }

    init(
        key: String,
        label: String,
        detail: String? = nil,
        target: String? = nil,
        group: String? = nil,
        repeatCount: Int = 1,
        notes: String? = nil,
        kind: String? = nil,
        seconds: Double? = nil,
        guideCeiling: String? = nil,
        guideFeel: String? = nil
    ) {
        self.kind = kind
        self.seconds = seconds
        self.guideCeiling = guideCeiling
        self.guideFeel = guideFeel
        self.key = key
        self.label = label
        self.detail = detail
        self.target = target
        self.group = group
        self.repeatCount = repeatCount
        self.notes = notes
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        key = try container.decode(String.self, forKey: .key)
        label = try container.decode(String.self, forKey: .label)
        detail = try container.decodeIfPresent(String.self, forKey: .detail)
        target = try container.decodeIfPresent(String.self, forKey: .target)
        group = try container.decodeIfPresent(String.self, forKey: .group)
        repeatCount = try container.decodeIfPresent(Int.self, forKey: .repeatCount) ?? 1
        notes = try container.decodeIfPresent(String.self, forKey: .notes)
        kind = try? container.decodeIfPresent(String.self, forKey: .kind)
        seconds = try? container.decodeIfPresent(Double.self, forKey: .seconds)
        guideCeiling = try? container.decodeIfPresent(String.self, forKey: .guideCeiling)
        guideFeel = try? container.decodeIfPresent(String.self, forKey: .guideFeel)
    }
}

/// A session's shape: its steps laid end to end, each as long as it lasts and as tall as it is
/// hard — a repeated set unrolled. Drawn only when every step is timed.
nonisolated struct SessionShapeSegment: Hashable, Sendable {
    let kind: String
    let seconds: Double

    /// How tall the step stands, 0…1: the work is the top, a rest the floor.
    var level: Double {
        switch kind {
        case "interval": 1
        case "warmup": 0.5
        case "cooldown": 0.42
        case "recovery": 0.3
        case "rest": 0.18
        default: 0.6
        }
    }

    var isWork: Bool { kind == "interval" }

    static func segments(from steps: [V1PlannedSessionStep]) -> [SessionShapeSegment]? {
        var segments: [SessionShapeSegment] = []
        for set in PlannedStepSet.sets(from: steps) {
            var once: [SessionShapeSegment] = []
            for step in set.steps {
                guard let kind = step.kind, let seconds = step.seconds, seconds > 0 else { return nil }
                once.append(SessionShapeSegment(kind: kind, seconds: seconds))
            }
            for _ in 0..<max(1, set.repeatCount) { segments += once }
        }
        return segments.count > 1 ? segments : nil
    }
}

/// Steps done together, `repeatCount` times. A plain step is a set of one, done once.
///
/// Listed flat, a 5 × (bloc + récup) reads as five blocks then five recoveries; gathered, it
/// reads as the block and its recovery, five times — which is what the athlete does.
nonisolated struct PlannedStepSet: Hashable, Identifiable, Sendable {
    let id: String
    let repeatCount: Int
    let steps: [V1PlannedSessionStep]

    var isRepeated: Bool { repeatCount > 1 }

    static func sets(from steps: [V1PlannedSessionStep]) -> [PlannedStepSet] {
        var sets: [PlannedStepSet] = []
        for step in steps {
            let group = groupKey(of: step)
            if let last = sets.last, last.id == group {
                sets[sets.count - 1] = PlannedStepSet(id: group, repeatCount: last.repeatCount, steps: last.steps + [step])
            } else {
                sets.append(PlannedStepSet(id: group, repeatCount: step.repeatCount, steps: [step]))
            }
        }
        return sets
    }

    /// The server's group, else — on a breakdown read before it sent one — the block half of
    /// an endurance key (`block-step`), for a repeated step only: a plain step stands alone.
    private static func groupKey(of step: V1PlannedSessionStep) -> String {
        if let group = step.group { return group }
        guard step.repeatCount > 1, let block = step.key.split(separator: "-").first else { return step.key }
        return "legacy-\(block)"
    }
}

nonisolated struct V1PlannedSessionActivitySummary: Decodable, Sendable, Hashable, Identifiable {
    let id: String
    let duration: Double?
    let load: Double?
    let type: String?

    init(id: String, duration: Double? = nil, load: Double? = nil, type: String? = nil) {
        self.id = id
        self.duration = duration
        self.load = load
        self.type = type
    }
}
