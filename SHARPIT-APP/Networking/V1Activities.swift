import Foundation

/// What the watch measured of a session, whatever its sport (SHARPIT ADR-224).
nonisolated struct V1ActivityMeasures: Decodable, Sendable, Hashable {
    var distanceM: Double?
    var avgHr: Double?
    var maxHr: Double?
    var maxSpeedMps: Double?
    var calories: Double?
    var elevationM: Double?
    var elevationLossM: Double?
    var steps: Double?
    /// The watch, as Garmin names it: « Garmin Forerunner 955 ».
    var device: String?
}

nonisolated struct V1ActivityListItem: Decodable, Sendable, Hashable, Identifiable {
    let id: String
    let type: V1ActivityType
    let date: Date
    let title: String?
    let duration: Double?
    let load: Double?
    let rpe: Double?
    let weather: String?
    let distanceM: Double?
    let elevationM: Double?
    let plannedSession: V1ActivityPlannedSession?
    /// A strength session's kilos lifted (sets × reps × load) and exercises done; nil for
    /// another sport, without a load, and from a server that lists the exercises' names only.
    var strengthVolumeKg: Double? = nil
    var strengthExerciseCount: Int? = nil
    /// The sport as the watch named it: « soccer », « trail_running ». Nil from another source or an older server.
    var sport: String? = nil

    enum CodingKeys: String, CodingKey {
        case id, type, date, title, duration, load, rpe, weather, sport, measures
        case runMetrics, bikeMetrics, swimMetrics, hikeMetrics, plannedSession, strengthSets
    }

    private struct ListedSet: Decodable {
        let exercise: String
        let sets: Int?
        let reps: Int?
        let weightKg: Double?
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        let decodedType = try container.decodeIfPresent(V1ActivityType.self, forKey: .type) ?? .other
        type = decodedType
        date = try Date.sessionStart(container.decode(String.self, forKey: .date))
        title = try container.decodeIfPresent(String.self, forKey: .title).named
        duration = try container.decodeIfPresent(Double.self, forKey: .duration)
        load = try container.decodeIfPresent(Double.self, forKey: .load)
        rpe = try container.decodeIfPresent(Double.self, forKey: .rpe)
        weather = try container.decodeIfPresent(String.self, forKey: .weather)
        plannedSession = try container.decodeIfPresent(V1ActivityPlannedSession.self, forKey: .plannedSession)
        let sets = (try? container.decodeIfPresent([ListedSet].self, forKey: .strengthSets)) ?? []
        let kilos = sets.reduce(0.0) { $0 + Double(($1.sets ?? 0) * ($1.reps ?? 0)) * ($1.weightKg ?? 0) }
        strengthVolumeKg = kilos > 0 ? kilos : nil
        strengthExerciseCount = sets.isEmpty ? nil : Set(sets.map { $0.exercise.lowercased() }).count

        let metrics = try container.decodeIfPresent(V1ActivityMetricBundle.self, forKey: Self.metricsKey(for: type))
        // A sport of its own has no table on the server: what the watch measured stands in.
        let measures = decodedType == .other ? try? container.decodeIfPresent(V1ActivityMeasures.self, forKey: .measures) : nil
        distanceM = metrics?.distanceM ?? measures?.distanceM
        elevationM = metrics?.elevationM
        sport = try? container.decodeIfPresent(String.self, forKey: .sport)
    }

    init(
        id: String = UUID().uuidString,
        type: V1ActivityType = .run,
        date: Date,
        title: String? = nil,
        duration: Double? = nil,
        load: Double? = nil,
        rpe: Double? = nil,
        weather: String? = nil,
        distanceM: Double? = nil,
        elevationM: Double? = nil,
        plannedSession: V1ActivityPlannedSession? = nil,
        strengthVolumeKg: Double? = nil,
        strengthExerciseCount: Int? = nil,
        sport: String? = nil
    ) {
        self.sport = sport
        self.strengthVolumeKg = strengthVolumeKg
        self.strengthExerciseCount = strengthExerciseCount
        self.id = id
        self.type = type
        self.date = date
        self.title = title
        self.duration = duration
        self.load = load
        self.rpe = rpe
        self.weather = weather
        self.distanceM = distanceM
        self.elevationM = elevationM
        self.plannedSession = plannedSession
    }

    private static func metricsKey(for type: V1ActivityType) -> CodingKeys {
        switch type {
        case .run: .runMetrics
        case .bike: .bikeMetrics
        case .swim: .swimMetrics
        case .hike: .hikeMetrics
        default: .runMetrics
        }
    }
}

nonisolated struct V1ActivityMetricBundle: Codable, Sendable, Equatable {
    let distanceM: Double?
    let elevationM: Double?
    let paceSecPerKm: Double?
    let avgPaceSecPer100m: Double?
    let avgHr: Double?
    let cadence: Double?
    let avgCadence: Double?
    let avgPower: Double?
    let sets: Double?
    let swolf: Double?
    let calories: Double?
    /// A pool swim's lengths, read from the watch's FIT (SHARPIT `garmin-fit-swim.ts`); nil elsewhere.
    var lengths: [V1SwimLength]? = nil
}

/// One length of a pool swim; an inactive one is a rest at the wall.
nonisolated struct V1SwimLength: Codable, Sendable, Equatable {
    let startSec: Double
    let durationSec: Double
    let distanceM: Double
    let active: Bool
    let strokes: Int?
    let stroke: String?
}

nonisolated struct V1ActivityStrengthSet: Decodable, Sendable, Hashable {
    let exercise: String
    let sets: Int
    let reps: Int
    let durationSec: Int?
    let weightKg: Double?
    /// The catalog exercise the set was logged as, when the server knows it: a sure match for
    /// the muscles worked, where the name alone is a guess.
    var exerciseCatalogId: String? = nil
    /// How hard the last sets were (SHARPIT ADR-158), kept through an edit.
    var rpe: Int? = nil
    /// WARMUP | DROP | FAILURE, nil for a working block (SHARPIT ADR-163), kept through an edit.
    var kind: String? = nil
}

/// How heavy a session was for the athlete (SHARPIT `load-impact.ts`): its load over the usual
/// daily load (CTL) on its eve, and the band that ratio falls in.
nonisolated struct V1LoadImpact: Decodable, Sendable, Hashable {
    enum Band: String, Decodable, Sendable { case light = "LIGHT", moderate = "MODERATE", high = "HIGH", veryHigh = "VERY_HIGH" }

    let ratio: Double
    let ctl: Double
    let band: Band
}

nonisolated struct V1ActivityPlannedSession: Decodable, Sendable, Hashable {
    let id: String?
    let title: String?
    let analysis: V1PlannedSessionAnalysis?
    /// The goal the planned session was written for; nil for a session outside any goal, and
    /// from a server that predates it.
    var goal: V1PlannedSessionGoal? = nil

    /// Linked, and the server's compliance reading is still on its way: it is written a few
    /// seconds after the session arrives, so a copy read before then must not be kept. Half an
    /// hour after the session's end it is not coming by waiting (the reading failed): the page
    /// then offers to ask for it instead of « Calcul en cours ».
    func awaitsAnalysis(sessionDate: Date, duration: Double?, now: Date = .now) -> Bool {
        let sessionEnd = sessionDate.addingTimeInterval(duration ?? 0)
        return analysis == nil && now.timeIntervalSince(sessionEnd) < 30 * 60
    }
}

nonisolated struct V1PlannedSessionGoal: Decodable, Sendable, Hashable {
    let id: String
    let title: String
}

nonisolated struct V1PlannedSessionAnalysis: Decodable, Sendable, Hashable {
    let complianceScore: Double?
    let verdict: String?
    let summary: String?
    let remarks: [String]?
    let strengths: [String]?
    let improvements: [String]?
    let scoreTags: [String]?
    let recommendation: String?
    let physicalReassessments: [V1PhysicalReassessment]?
}

nonisolated struct V1PhysicalReassessment: Decodable, Sendable, Hashable {
    let noteId: String
    let noteTitle: String
    let question: String
    let suggestedSeverity: Double?
}

nonisolated struct V1ActivityNarrative: Decodable, Sendable, Equatable {
    let headline: String
    let narrative: String
}

nonisolated struct V1ActivityStream: Decodable, Sendable, Equatable {
    let available: Bool
    let polyline: String?
    let data: V1ActivityStreamData?

    var route: [V1ActivityCoordinate] {
        data?.latlng ?? []
    }
}

nonisolated struct V1ActivityStreamData: Decodable, Sendable, Equatable {
    let latlng: [V1ActivityCoordinate]

    enum CodingKeys: String, CodingKey {
        case latlng
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let raw = try container.decodeIfPresent([[Double]].self, forKey: .latlng) ?? []
        latlng = raw.compactMap { pair in
            guard pair.count >= 2 else { return nil }
            return V1ActivityCoordinate(latitude: pair[0], longitude: pair[1])
        }
    }
}

nonisolated struct V1ActivityCoordinate: Codable, Sendable, Equatable, Hashable {
    let latitude: Double
    let longitude: Double
}

nonisolated struct V1ActivityStreamSample: Decodable, Sendable, Equatable {
    let t: Double
    let d: Double
    let alt: Double?
    let hr: Double?
    let watts: Double?
    let cadence: Double?
    let speed: Double?
    /// A pool swim's length at this moment, laid over the recording by the app
    /// (`SwimReadout.samples`): seconds plus strokes; never sent by the server.
    var swolf: Double? = nil

    enum CodingKeys: String, CodingKey { case t, d, alt, hr, watts, cadence, speed }
}

nonisolated struct V1ActivityStreamPayload: Decodable, Sendable, Equatable {
    let available: Bool
    let path: [[Double]]?
    let samples: [V1ActivityStreamSample]
    let stats: V1ActivityStreamStats?
    /// The technical reading the server computed from these streams — shown in the expert
    /// reading only (ADR 0006).
    var analysis: V1ActivityAnalysis? = nil

    /// A route or a distance: the provider's own recording. Without either it may be an Apple
    /// Health copy (heart rate alone) the server later replaces with Garmin's or Strava's.
    var isComplete: Bool {
        !(path ?? []).isEmpty || (stats?.totalDistance ?? 0) > 0
    }

    /// False for a copy kept before the server sent each zone's bounds: its zones would name no
    /// range, so it is asked again. The samples never change; the reading made of them does.
    var namesZoneRanges: Bool {
        ((analysis?.hr?.zones ?? []) + (analysis?.power?.zones ?? [])).allSatisfy { $0.min != nil }
    }

    var route: [V1ActivityCoordinate] {
        (path ?? []).compactMap { pair in
            guard pair.count >= 2 else { return nil }
            return V1ActivityCoordinate(latitude: pair[0], longitude: pair[1])
        }
    }
}

nonisolated struct V1ActivityStreamStats: Decodable, Sendable, Equatable {
    let totalDistance: Double?
    let avgSpeed: Double?
    let totalAscent: Double?
}

nonisolated struct V1MultisportLeg: Codable, Sendable, Equatable, Identifiable {
    let kind: String
    let label: String
    let durationSec: Double
    let movingDurationSec: Double?
    let distanceM: Double?
    let avgHr: Double?
    let avgSpeedMs: Double?
    let elevationM: Double?
    let calories: Double?
    let transitionIndex: Int?
    /// The hidden leg row a Strava- or Apple-built triathlon was assembled from; nil for a
    /// Garmin leg and on servers that predate it.
    var sourceActivityId: String? = nil

    var id: String {
        "\(kind)-\(transitionIndex ?? 0)-\(label)"
    }

    var activityType: V1ActivityType {
        switch kind {
        case "swim": .swim
        case "bike": .bike
        case "run": .run
        default: .other
        }
    }

    var symbolName: String {
        if kind == "transition" {
            return "arrow.triangle.2.circlepath"
        }
        return activityType.symbolName
    }
}

/// `/api/v1/activities/[id]/multisport-streams`: each sport leg's own recording, read from the
/// server's cache (the detail read already stored them); transitions carry none.
nonisolated struct V1MultisportStreams: Decodable, Sendable, Equatable {
    let legs: [V1MultisportLegStream]
}

nonisolated struct V1MultisportLegStream: Decodable, Sendable, Equatable {
    let leg: V1MultisportLeg
    let stream: V1ActivityStreamPayload
}

/// The goal a session was raced for (`Activity.goalId`).
nonisolated struct V1ActivityGoal: Codable, Sendable, Equatable {
    let id: String
    let title: String
    let raceFormat: String?
    let targetPerformance: String?
    let targetDate: String?
    /// Nil from a server that predates it: the race header then offers nothing.
    var achieved: Bool? = nil
}

struct V1ActivityWeather: Sendable, Equatable {
    let city: String?
    let temperature: Double?
    /// A weather noted as plain words, before the server wrote it as JSON: said as it is.
    let note: String?

    init(rawValue: String?) {
        guard
            let rawValue,
            let data = rawValue.data(using: .utf8),
            let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        else {
            city = nil
            temperature = nil
            note = rawValue
            return
        }
        city = (object["city"] as? String).flatMap { $0.isEmpty ? nil : $0 }
        temperature = object["avgTempC"] as? Double
        note = nil
    }
}

nonisolated struct V1ActivityDetail: Decodable, Sendable, Equatable, Identifiable {
    let id: String
    let type: V1ActivityType
    let date: Date
    let title: String?
    let duration: Double?
    let load: Double?
    let rpe: Double?
    let feeling: String?
    let weather: String?
    let notes: String?
    let distanceM: Double?
    let elevationM: Double?
    let paceSecPerKm: Double?
    let avgPaceSecPer100m: Double?
    let avgHr: Double?
    let cadence: Double?
    let avgCadence: Double?
    let avgPower: Double?
    let swimSets: Double?
    let swolf: Double?
    let calories: Double?
    let strengthSets: [V1ActivityStrengthSet]
    let plannedSession: V1ActivityPlannedSession?
    let narrativeAnalysis: V1ActivityNarrative?
    let stream: V1ActivityStream?
    let multisportLegs: [V1MultisportLeg]
    /// Nil when unlinked, and on servers that predate the link.
    let goal: V1ActivityGoal?
    /// Nil unless the session is a triathlon or raced for a goal, and on older servers.
    let raceAnalysis: V1RaceAnalysis?
    /// The session's load against the athlete's usual one; nil without a load or a history, and
    /// from older servers.
    var loadImpact: V1LoadImpact? = nil
    /// A pool swim's lengths, rests included; empty where the watch's file gave none.
    var swimLengths: [V1SwimLength] = []
    /// The sport as the watch named it, and what it measured.
    var sport: String? = nil
    var measures: V1ActivityMeasures? = nil
    /// The Garmin device that recorded it, or Garmin alone when it is not known; nil from elsewhere.
    var credit: String? = nil

    static func credit(source: String?, device: String?) -> String? {
        // « both » is Garmin and Strava, from before the sources were spelled out.
        guard let source, source == "both" || source.split(separator: "+").contains("garmin") else { return nil }
        guard let device, !device.isEmpty else { return "Garmin" }
        return device.lowercased().hasPrefix("garmin") ? device : "Garmin \(device)"
    }

    var goalId: String? { goal?.id }

    static func preview(from activity: V1ActivityListItem) -> V1ActivityDetail {
        V1ActivityDetail(
            id: activity.id,
            type: activity.type,
            date: activity.date,
            title: activity.title,
            duration: activity.duration,
            load: activity.load,
            rpe: activity.rpe,
            feeling: nil,
            weather: activity.weather,
            notes: nil,
            distanceM: activity.distanceM,
            elevationM: activity.elevationM,
            paceSecPerKm: nil,
            avgPaceSecPer100m: nil,
            avgHr: nil,
            cadence: nil,
            avgCadence: nil,
            avgPower: nil,
            swimSets: nil,
            swolf: nil,
            calories: nil,
            strengthSets: [],
            plannedSession: activity.plannedSession,
            narrativeAnalysis: nil,
            stream: nil,
            multisportLegs: [],
            goal: nil,
            raceAnalysis: nil
        ).wearing(activity.sport, nil)
    }

    /// The same session after the athlete rated it — applied locally so the page does not
    /// refetch, and flash, for a value it already knows.
    func withSubjective(rpe: Double?, feeling: String?) -> V1ActivityDetail {
        V1ActivityDetail(
            id: id, type: type, date: date, title: title, duration: duration, load: load,
            rpe: rpe, feeling: feeling, weather: weather, notes: notes,
            distanceM: distanceM, elevationM: elevationM, paceSecPerKm: paceSecPerKm,
            avgPaceSecPer100m: avgPaceSecPer100m, avgHr: avgHr, cadence: cadence,
            avgCadence: avgCadence, avgPower: avgPower, swimSets: swimSets, swolf: swolf,
            calories: calories, strengthSets: strengthSets, plannedSession: plannedSession,
            narrativeAnalysis: narrativeAnalysis, stream: stream, multisportLegs: multisportLegs,
            goal: goal, raceAnalysis: raceAnalysis
        ).keeping(self)
    }

    /// What a local copy carries over that the memberwise init does not take.
    private func keeping(_ source: V1ActivityDetail) -> V1ActivityDetail {
        var copy = self
        copy.loadImpact = source.loadImpact
        (copy.sport, copy.measures, copy.credit) = (source.sport, source.measures, source.credit)
        return copy
    }

    private func wearing(_ sport: String?, _ measures: V1ActivityMeasures?) -> V1ActivityDetail {
        var copy = self
        (copy.sport, copy.measures) = (sport, measures)
        return copy
    }

    /// The same session once the athlete delinked it from its planned session.
    func withoutPlannedSession() -> V1ActivityDetail {
        V1ActivityDetail(
            id: id, type: type, date: date, title: title, duration: duration, load: load,
            rpe: rpe, feeling: feeling, weather: weather, notes: notes,
            distanceM: distanceM, elevationM: elevationM, paceSecPerKm: paceSecPerKm,
            avgPaceSecPer100m: avgPaceSecPer100m, avgHr: avgHr, cadence: cadence,
            avgCadence: avgCadence, avgPower: avgPower, swimSets: swimSets, swolf: swolf,
            calories: calories, strengthSets: strengthSets, plannedSession: nil,
            narrativeAnalysis: narrativeAnalysis, stream: stream, multisportLegs: multisportLegs,
            goal: goal, raceAnalysis: raceAnalysis
        ).keeping(self)
    }

    /// One leg of this multisport session read as a session of its own sport, so the page's
    /// sport sections take it as they take any session. Pace is derived as the server words it:
    /// per km for a run, per 100 m for a swim, none for a ride.
    func leg(_ leg: V1MultisportLeg, after seconds: Double = 0) -> V1ActivityDetail {
        let distance = leg.distanceM.flatMap { $0 > 0 ? $0 : nil }
        let type = leg.activityType
        return V1ActivityDetail(
            id: id, type: type, date: date.addingTimeInterval(seconds), title: leg.label, duration: leg.durationSec, load: nil,
            rpe: nil, feeling: nil, weather: nil, notes: nil,
            distanceM: distance, elevationM: leg.elevationM,
            paceSecPerKm: type == .run ? distance.map { leg.durationSec / $0 * 1_000 } : nil,
            avgPaceSecPer100m: type == .swim ? distance.map { leg.durationSec / $0 * 100 } : nil,
            avgHr: leg.avgHr, cadence: nil, avgCadence: nil, avgPower: nil, swimSets: nil, swolf: nil,
            calories: leg.calories, strengthSets: [], plannedSession: nil, narrativeAnalysis: nil,
            stream: nil, multisportLegs: [], goal: nil, raceAnalysis: nil
        )
    }

    /// Nil when nothing was lifted with a load.
    var strengthVolumeKg: Double? {
        let volume = strengthSets.reduce(0.0) { $0 + Double($1.sets * $1.reps) * ($1.weightKg ?? 0) }
        return volume > 0 ? volume : nil
    }

    /// The same session linked to `goal`, or unlinked with nil — shown before the server answers.
    /// The fields the edit sheet changes, as typed, before the server answers.
    @MainActor
    func applying(_ draft: ActivityDraft) -> V1ActivityDetail {
        var shown = V1ActivityDetail(
            id: id, type: draft.sport, date: draft.date, title: draft.title.isEmpty ? nil : draft.title,
            duration: draft.durationMin.map { Double($0 * 60) }, load: load,
            rpe: draft.rpe.map(Double.init), feeling: draft.feeling?.storedValue,
            weather: weather, notes: draft.notes.isEmpty ? nil : draft.notes,
            distanceM: distanceM, elevationM: elevationM, paceSecPerKm: paceSecPerKm,
            avgPaceSecPer100m: avgPaceSecPer100m, avgHr: avgHr, cadence: cadence,
            avgCadence: avgCadence, avgPower: avgPower, swimSets: swimSets, swolf: swolf,
            calories: calories, strengthSets: strengthSets, plannedSession: plannedSession,
            narrativeAnalysis: narrativeAnalysis, stream: stream, multisportLegs: multisportLegs,
            goal: goal, raceAnalysis: raceAnalysis
        )
        shown.swimLengths = swimLengths
        (shown.sport, shown.measures, shown.credit) = (sport, measures, credit)
        return shown
    }

    func withGoal(_ goal: V1ActivityGoal?) -> V1ActivityDetail {
        var linked = V1ActivityDetail(
            id: id, type: type, date: date, title: title, duration: duration, load: load,
            rpe: rpe, feeling: feeling, weather: weather, notes: notes,
            distanceM: distanceM, elevationM: elevationM, paceSecPerKm: paceSecPerKm,
            avgPaceSecPer100m: avgPaceSecPer100m, avgHr: avgHr, cadence: cadence,
            avgCadence: avgCadence, avgPower: avgPower, swimSets: swimSets, swolf: swolf,
            calories: calories, strengthSets: strengthSets, plannedSession: plannedSession,
            narrativeAnalysis: narrativeAnalysis, stream: stream, multisportLegs: multisportLegs,
            goal: goal, raceAnalysis: raceAnalysis
        )
        linked.swimLengths = swimLengths
        (linked.sport, linked.measures, linked.credit) = (sport, measures, credit)
        return linked
    }

    private init(
        id: String,
        type: V1ActivityType,
        date: Date,
        title: String?,
        duration: Double?,
        load: Double?,
        rpe: Double?,
        feeling: String?,
        weather: String?,
        notes: String?,
        distanceM: Double?,
        elevationM: Double?,
        paceSecPerKm: Double?,
        avgPaceSecPer100m: Double?,
        avgHr: Double?,
        cadence: Double?,
        avgCadence: Double?,
        avgPower: Double?,
        swimSets: Double?,
        swolf: Double?,
        calories: Double?,
        strengthSets: [V1ActivityStrengthSet],
        plannedSession: V1ActivityPlannedSession?,
        narrativeAnalysis: V1ActivityNarrative?,
        stream: V1ActivityStream?,
        multisportLegs: [V1MultisportLeg],
        goal: V1ActivityGoal?,
        raceAnalysis: V1RaceAnalysis?
    ) {
        self.id = id
        self.type = type
        self.date = date
        self.title = title
        self.duration = duration
        self.load = load
        self.rpe = rpe
        self.feeling = feeling
        self.weather = weather
        self.notes = notes
        self.distanceM = distanceM
        self.elevationM = elevationM
        self.paceSecPerKm = paceSecPerKm
        self.avgPaceSecPer100m = avgPaceSecPer100m
        self.avgHr = avgHr
        self.cadence = cadence
        self.avgCadence = avgCadence
        self.avgPower = avgPower
        self.swimSets = swimSets
        self.swolf = swolf
        self.calories = calories
        self.strengthSets = strengthSets
        self.plannedSession = plannedSession
        self.narrativeAnalysis = narrativeAnalysis
        self.stream = stream
        self.multisportLegs = multisportLegs
        self.goal = goal
        self.raceAnalysis = raceAnalysis
    }

    enum CodingKeys: String, CodingKey {
        case id, type, date, title, duration, load, rpe, feeling, weather, notes
        case runMetrics, bikeMetrics, swimMetrics, hikeMetrics, plannedSession
        case narrativeAnalysis, stream
        case strengthSets, multisportLegs, goal, raceAnalysis, source, loadImpact, sport, measures
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        let decodedType = try container.decodeIfPresent(V1ActivityType.self, forKey: .type) ?? .other
        type = decodedType
        date = try Date.sessionStart(container.decode(String.self, forKey: .date))
        title = try container.decodeIfPresent(String.self, forKey: .title).named
        duration = try container.decodeIfPresent(Double.self, forKey: .duration)
        load = try container.decodeIfPresent(Double.self, forKey: .load)
        rpe = try container.decodeIfPresent(Double.self, forKey: .rpe)
        feeling = try container.decodeIfPresent(String.self, forKey: .feeling)
        weather = try container.decodeIfPresent(String.self, forKey: .weather)
        notes = try container.decodeIfPresent(String.self, forKey: .notes)
        plannedSession = try container.decodeIfPresent(V1ActivityPlannedSession.self, forKey: .plannedSession)
        narrativeAnalysis = try container.decodeIfPresent(V1ActivityNarrative.self, forKey: .narrativeAnalysis)
        stream = try container.decodeIfPresent(V1ActivityStream.self, forKey: .stream)
        multisportLegs = (try? container.decodeIfPresent([V1MultisportLeg].self, forKey: .multisportLegs)) ?? []
        goal = try? container.decodeIfPresent(V1ActivityGoal.self, forKey: .goal)
        raceAnalysis = try? container.decodeIfPresent(V1RaceAnalysis.self, forKey: .raceAnalysis)
        loadImpact = try? container.decodeIfPresent(V1LoadImpact.self, forKey: .loadImpact)

        let metrics: V1ActivityMetricBundle? = {
            switch decodedType {
            case .run: try? container.decodeIfPresent(V1ActivityMetricBundle.self, forKey: .runMetrics)
            case .bike: try? container.decodeIfPresent(V1ActivityMetricBundle.self, forKey: .bikeMetrics)
            case .swim: try? container.decodeIfPresent(V1ActivityMetricBundle.self, forKey: .swimMetrics)
            case .hike: try? container.decodeIfPresent(V1ActivityMetricBundle.self, forKey: .hikeMetrics)
            default: nil
            }
        }()
        sport = try? container.decodeIfPresent(String.self, forKey: .sport)
        measures = try? container.decodeIfPresent(V1ActivityMeasures.self, forKey: .measures)
        credit = Self.credit(source: try? container.decodeIfPresent(String.self, forKey: .source), device: measures?.device)
        let own = decodedType == .other ? measures : nil
        distanceM = metrics?.distanceM ?? own?.distanceM
        elevationM = metrics?.elevationM ?? own?.elevationM
        paceSecPerKm = metrics?.paceSecPerKm
        avgPaceSecPer100m = metrics?.avgPaceSecPer100m
        avgHr = metrics?.avgHr ?? measures?.avgHr
        cadence = metrics?.cadence
        avgCadence = metrics?.avgCadence
        avgPower = metrics?.avgPower
        swimSets = metrics?.sets
        swolf = metrics?.swolf
        calories = metrics?.calories ?? measures?.calories
        swimLengths = metrics?.lengths ?? []
        strengthSets = (try? container.decodeIfPresent([V1ActivityStrengthSet].self, forKey: .strengthSets)) ?? []
    }
}

extension Date {
    /// The API's ISO-8601 timestamps, with or without fractional seconds.
    nonisolated static func fromAPI(_ value: String) throws -> Date {
        if let date = APIDate.instant(value) { return date }
        throw DecodingError.dataCorrupted(.init(codingPath: [], debugDescription: "Invalid activity date"))
    }

    /// A session's start (`APIDate.sessionStart`).
    nonisolated static func sessionStart(_ value: String) throws -> Date {
        if let date = APIDate.sessionStart(value) { return date }
        throw DecodingError.dataCorrupted(.init(codingPath: [], debugDescription: "Invalid session start"))
    }

    /// The inverse of `fromAPI`, for a payload the app writes itself rather than sends —
    /// today, only its own read cache (`docs/adr/0007`).
    nonisolated var toAPI: String { APIDate.string(from: self) }
}
