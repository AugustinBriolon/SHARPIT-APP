import Foundation

/// The athlete's practiced sports, as stored in AthleteProfile.practicedSports.
nonisolated struct V1AthletePracticedSports: Codable, Sendable, Equatable {
    var version: Int = 1
    var sports: [String] = []
}

/// The speed work the plan may place.
nonisolated enum V1SprintChoice: String, Codable, Sendable { case strides, hills }

/// The days the athlete can train, as stored in AthleteProfile.trainingAvailability.
///
/// Mirrors the web's `src/lib/training-availability/types.ts`: weekdays follow `Date#getDay`
/// (0 = Sunday … 6 = Saturday) and are stored Monday-first, and `targetSessionsPerWeek` is the
/// number of days picked — N days ⇒ N possible sessions, `nil` when nothing is declared.
nonisolated struct V1TrainingAvailability: Codable, Sendable, Equatable {
    var version: Int = 1
    var targetSessionsPerWeek: Int?
    var availableWeekdays: [Int] = []
    /// How hard the athlete wants the weeks — asked before the days in the onboarding
    /// (SHARPIT ADR-123); nil when only days were declared.
    var intensity: TrainingIntensity?
    /// The structured week (SHARPIT ADR-152), all optional: « 07:30 », « 20:00 », each weekday's
    /// shape keyed by `Date#getDay` as a string, the gap between two sessions.
    var earliestStart: String?
    var latestEnd: String?
    var days: [String: V1DayPlan]?
    var minHoursBetweenSessions: Int?
    /// Strides, or strides then hill sprints: only when asked for (SHARPIT ADR-234).
    var sprints: V1SprintChoice?

    /// A training week starts on Monday, not Sunday.
    static let weekdaysMondayFirst = [1, 2, 3, 4, 5, 6, 0]

    /// Days spread across the week for a session count, about 48 h apart where the week allows,
    /// so a pre-filled week already reads as recovery between efforts.
    static func spread(_ count: Int) -> [Int] {
        switch count {
        case ...0: []
        case 1: [6]
        case 2: [2, 6]
        case 3: [2, 4, 6]
        case 4: [1, 3, 5, 0]
        case 5: [1, 2, 4, 5, 0]
        case 6: [1, 2, 3, 5, 6, 0]
        default: weekdaysMondayFirst
        }
    }

    init(availableWeekdays: [Int] = []) {
        let ordered = Self.ordered(availableWeekdays)
        self.availableWeekdays = ordered
        targetSessionsPerWeek = ordered.isEmpty ? nil : ordered.count
    }

    /// Intensity first, then a count, then that many days: the count is its own answer here.
    init(intensity: TrainingIntensity?, sessionsPerWeek: Int?, availableWeekdays: [Int]) {
        self.intensity = intensity
        targetSessionsPerWeek = sessionsPerWeek
        self.availableWeekdays = Self.ordered(availableWeekdays)
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        version = (try? container.decodeIfPresent(Int.self, forKey: .version)) ?? 1
        targetSessionsPerWeek = try? container.decodeIfPresent(Int.self, forKey: .targetSessionsPerWeek)
        let days = (try? container.decodeIfPresent([Int].self, forKey: .availableWeekdays)) ?? []
        availableWeekdays = Self.ordered(days)
        // A word this build does not know reads as undeclared, as the server does.
        intensity = (try? container.decodeIfPresent(String.self, forKey: .intensity)).flatMap(TrainingIntensity.init(rawValue:))
        earliestStart = try? container.decodeIfPresent(String.self, forKey: .earliestStart)
        latestEnd = try? container.decodeIfPresent(String.self, forKey: .latestEnd)
        self.days = try? container.decodeIfPresent([String: V1DayPlan].self, forKey: .days)
        minHoursBetweenSessions = try? container.decodeIfPresent(Int.self, forKey: .minHoursBetweenSessions)
        sprints = (try? container.decodeIfPresent(String.self, forKey: .sprints)).flatMap(V1SprintChoice.init(rawValue:))
    }

    /// The weekday's shape; nil when the athlete said nothing of it.
    func dayPlan(_ weekday: Int) -> V1DayPlan? { days?[String(weekday)] }

    mutating func setDayPlan(_ plan: V1DayPlan?, for weekday: Int) {
        var all = days ?? [:]
        all[String(weekday)] = plan?.isEmpty == false ? plan : nil
        days = all.isEmpty ? nil : all
    }

    /// Monday-first and deduplicated — storage order matches reading order, and a value
    /// outside 0…6 is dropped rather than sent back.
    static func ordered(_ days: [Int]) -> [Int] {
        let present = Set(days)
        return weekdaysMondayFirst.filter { present.contains($0) }
    }
}

/// A preferred slot of a day, « 12:00 » to « 14:00 ».
nonisolated struct V1TimeWindow: Codable, Sendable, Equatable, Hashable {
    var start: String
    var end: String
}

/// What a weekday is for (SHARPIT ADR-152): its slots, long or short sessions, the sports it favours.
nonisolated struct V1DayPlan: Codable, Sendable, Equatable {
    enum Length: String, Codable, CaseIterable, Sendable {
        case long, short
    }

    var slots: [V1TimeWindow]?
    var length: Length?
    var sports: [String]?

    var isEmpty: Bool { (slots ?? []).isEmpty && length == nil && (sports ?? []).isEmpty }

    init(slots: [V1TimeWindow]? = nil, length: Length? = nil, sports: [String]? = nil) {
        self.slots = slots
        self.length = length
        self.sports = sports
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        slots = try? container.decodeIfPresent([V1TimeWindow].self, forKey: .slots)
        length = (try? container.decodeIfPresent(String.self, forKey: .length)).flatMap(Length.init(rawValue:))
        sports = try? container.decodeIfPresent([String].self, forKey: .sports)
    }
}

/// The effort the athlete wants from a week, mirroring the web's `TRAINING_INTENSITIES`.
/// Each level carries the session count it usually takes; the athlete can move it.
nonisolated enum TrainingIntensity: String, CaseIterable, Identifiable, Codable, Sendable {
    case easy
    case steady
    case hard
    case max

    var id: String { rawValue }

    var label: String {
        switch self {
        case .easy: String(localized: "Tranquille")
        case .steady: String(localized: "Régulier")
        case .hard: String(localized: "Soutenu")
        case .max: String(localized: "Intensif")
        }
    }

    var detail: String {
        switch self {
        case .easy: String(localized: "Bouger, sans forcer.")
        case .steady: String(localized: "Progresser à ton rythme.")
        case .hard: String(localized: "Viser un vrai cap.")
        case .max: String(localized: "Tout donner pour ton objectif.")
        }
    }

    var symbolName: String {
        switch self {
        case .easy: "figure.walk"
        case .steady: "figure.run"
        case .hard: "speedometer"
        case .max: "flame"
        }
    }

    var idealSessions: Int {
        switch self {
        case .easy: 2
        case .steady: 3
        case .hard: 4
        case .max: 5
        }
    }

    /// The intensity a weekly count of sessions amounts to — the onboarding asks the count alone.
    static func matching(sessions: Int) -> TrainingIntensity {
        allCases.last { $0.idealSessions <= sessions } ?? .easy
    }
}

/// How heart-rate zones are bounded (SHARPIT ADR-165).
nonisolated enum HrZoneMethod: String, CaseIterable, Identifiable, Codable, Sendable {
    case lthr = "LTHR"
    case maxHr = "MAX_HR"
    case hrReserve = "HR_RESERVE"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .lthr: String(localized: "Seuil lactique (LTHR)")
        case .maxHr: String(localized: "% FC max")
        case .hrReserve: String(localized: "% FC de réserve")
        }
    }
}

/// Whether a new zone method rewrites the history or starts today.
nonisolated enum HrZoneMethodScope: String, Sendable {
    case history
    case fromToday
}

/// Declared in Paramètres → Compte; biological age and HR norms depend on it.
nonisolated enum AthleteSex: String, CaseIterable, Identifiable, Codable, Sendable {
    case female
    case male
    case other

    var id: String { rawValue }

    var label: String {
        switch self {
        case .female: String(localized: "Femme")
        case .male: String(localized: "Homme")
        case .other: String(localized: "Autre")
        }
    }
}

/// Which pushes the athlete wants, as the web resolves them (`notification-prefs.ts`): the
/// server always serves a full v1, defaults included. The morning verdict, the weekly review,
/// « Séance dans la boîte », « Dommage pour hier » and the sync alerts are pushed by the server; session reminders are
/// scheduled on this iPhone.
nonisolated struct V1NotificationPrefs: Codable, Sendable, Equatable {
    var morningVerdict = true
    /// "HH:mm", athlete-local; nil is the default morning slot.
    var morningTime: String?
    var weeklyReview = true
    var sessionReminder = true
    var sessionDone = true
    var missedSession = true
    var syncAlerts = true
    /// « Cible du jour atteinte » when strain enters the target band.
    var targetStrain = true
    /// « FTP vélo : 170 W → 185 W » when a sync brings a new threshold proposal (web ADR-176).
    var thresholdProposal = true
    /// The on-device 10:00 reminder while no water is logged that day.
    var hydrationReminder = true
    /// The on-device 16:00 reminder to log the last coffee's time; off unless asked for.
    var caffeineReminder = false
    /// The on-device evening reminder to wind down, the night before a planned session.
    var windDown = true

    init() {}

    private enum CodingKeys: String, CodingKey {
        case morningVerdict, morningTime, weeklyReview, sessionReminder, sessionDone, missedSession, syncAlerts, targetStrain, thresholdProposal, hydrationReminder, caffeineReminder, windDown
    }

    /// The one switch both reminders had before 2026-12-03, read where the new one is absent.
    private enum LegacyKeys: String, CodingKey { case dayCheckIns }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        morningVerdict = (try? container.decodeIfPresent(Bool.self, forKey: .morningVerdict)) ?? true
        morningTime = try? container.decodeIfPresent(String.self, forKey: .morningTime)
        weeklyReview = (try? container.decodeIfPresent(Bool.self, forKey: .weeklyReview)) ?? true
        sessionReminder = (try? container.decodeIfPresent(Bool.self, forKey: .sessionReminder)) ?? true
        sessionDone = (try? container.decodeIfPresent(Bool.self, forKey: .sessionDone)) ?? true
        missedSession = (try? container.decodeIfPresent(Bool.self, forKey: .missedSession)) ?? true
        syncAlerts = (try? container.decodeIfPresent(Bool.self, forKey: .syncAlerts)) ?? true
        targetStrain = (try? container.decodeIfPresent(Bool.self, forKey: .targetStrain)) ?? true
        thresholdProposal = (try? container.decodeIfPresent(Bool.self, forKey: .thresholdProposal)) ?? true
        let legacy = try? decoder.container(keyedBy: LegacyKeys.self).decodeIfPresent(Bool.self, forKey: .dayCheckIns)
        hydrationReminder = (try? container.decodeIfPresent(Bool.self, forKey: .hydrationReminder)) ?? legacy ?? true
        caffeineReminder = (try? container.decodeIfPresent(Bool.self, forKey: .caffeineReminder)) ?? false
        windDown = (try? container.decodeIfPresent(Bool.self, forKey: .windDown)) ?? true
    }
}

/// The athlete's stable attributes, as `/api/athlete-profile` returns them.
///
/// Read as a whole, written one field at a time — see `AthleteProfilePatch`. The row holds
/// more than this (equipment, journal preferences, practiced sports, consents); the app
/// decodes what it renders and never sends back what it did not read.
nonisolated struct V1AthleteProfile: Codable, Sendable, Equatable {
    /// Reading density: `essential` or `expert`.
    var displayMode: String?
    /// Language the app shows (`fr` | `en`), so server copy follows it (iOS ADR 0019).
    var locale: String?
    var tier: String?

    // Identity and rhythm.
    var heightCm: Int?
    var birthDate: Date?
    var targetWeightKg: Double?
    var sleepTargetMinutes: Int?
    /// Minutes after local midnight, as the server stores them.
    var sleepBedtimeTargetMin: Int?

    // Thresholds — the yardstick load is read against.
    var ftpW: Int?
    var maxHr: Int?
    var lthr: Int?
    var runThresholdPaceSecPerKm: Double?
    /// Allure Z2 / endurance (s/km). Nil → coach dérive du seuil.
    var runEasyPaceSecPerKm: Double?
    var swimCssSecPer100m: Double?
    var defaultPoolLengthM: Int?
    var vo2maxRunning: Int?
    var vo2maxCycling: Int?
    var thresholdsSyncedAt: Date?
    /// How heart-rate zones are bounded (SHARPIT ADR-165); nil from a server before it — LTHR.
    var hrZoneMethod: HrZoneMethod?
    /// The training day (`YYYY-MM-DD`) the method applies from; nil = the whole history.
    var hrZoneMethodSince: String?
    /// The method before `hrZoneMethodSince`.
    var hrZoneMethodBefore: HrZoneMethod?
    var equipment: V1AthleteEquipment?
    var practicedSports: V1AthletePracticedSports?
    var trainingAvailability: V1TrainingAvailability?
    var sex: AthleteSex?
    /// Always served resolved by the web; nil only from a server before notification prefs.
    var notificationPrefs: V1NotificationPrefs?
    /// The parts of SharpIt the athlete uses; nil from a server older than the field — all on.
    var featurePrefs: V1FeaturePrefs?
    var onboardingCompletedAt: Date?
    /// True when the row carries `onboardingCompletedAt: null` — the first-login wizard has
    /// not been finished. Read from the key being present *and* null, as the web's gate does
    /// with the row it loads: a payload without the key (no row yet, an older server) never
    /// traps the athlete in the wizard.
    var needsOnboarding: Bool = false

    var isExpertReading: Bool { displayMode == AthleteProfileField.expertDisplayMode }
    var isPro: Bool { tier == "PRO" }

    init(
        displayMode: String? = nil,
        tier: String? = nil,
        heightCm: Int? = nil,
        birthDate: Date? = nil,
        targetWeightKg: Double? = nil,
        sleepTargetMinutes: Int? = nil,
        sleepBedtimeTargetMin: Int? = nil,
        ftpW: Int? = nil,
        maxHr: Int? = nil,
        lthr: Int? = nil,
        runThresholdPaceSecPerKm: Double? = nil,
        runEasyPaceSecPerKm: Double? = nil,
        swimCssSecPer100m: Double? = nil,
        defaultPoolLengthM: Int? = nil,
        vo2maxRunning: Int? = nil,
        vo2maxCycling: Int? = nil,
        thresholdsSyncedAt: Date? = nil,
        equipment: V1AthleteEquipment? = nil,
        practicedSports: V1AthletePracticedSports? = nil,
        trainingAvailability: V1TrainingAvailability? = nil,
        sex: AthleteSex? = nil,
        notificationPrefs: V1NotificationPrefs? = nil,
        featurePrefs: V1FeaturePrefs? = nil,
        onboardingCompletedAt: Date? = nil,
        needsOnboarding: Bool = false
    ) {
        self.displayMode = displayMode
        self.tier = tier
        self.heightCm = heightCm
        self.birthDate = birthDate
        self.targetWeightKg = targetWeightKg
        self.sleepTargetMinutes = sleepTargetMinutes
        self.sleepBedtimeTargetMin = sleepBedtimeTargetMin
        self.ftpW = ftpW
        self.maxHr = maxHr
        self.lthr = lthr
        self.runThresholdPaceSecPerKm = runThresholdPaceSecPerKm
        self.runEasyPaceSecPerKm = runEasyPaceSecPerKm
        self.swimCssSecPer100m = swimCssSecPer100m
        self.defaultPoolLengthM = defaultPoolLengthM
        self.vo2maxRunning = vo2maxRunning
        self.vo2maxCycling = vo2maxCycling
        self.thresholdsSyncedAt = thresholdsSyncedAt
        self.equipment = equipment
        self.practicedSports = practicedSports
        self.trainingAvailability = trainingAvailability
        self.sex = sex
        self.notificationPrefs = notificationPrefs
        self.featurePrefs = featurePrefs
        self.onboardingCompletedAt = onboardingCompletedAt
        self.needsOnboarding = needsOnboarding
    }

    private enum CodingKeys: String, CodingKey {
        case displayMode, locale, tier, heightCm, birthDate, targetWeightKg
        case sleepTargetMinutes, sleepBedtimeTargetMin
        case ftpW, maxHr, lthr, runThresholdPaceSecPerKm, runEasyPaceSecPerKm, swimCssSecPer100m
        case defaultPoolLengthM, vo2maxRunning, vo2maxCycling, thresholdsSyncedAt
        case hrZoneMethod, hrZoneMethodSince, hrZoneMethodBefore
        case equipment, practicedSports, trainingAvailability, onboardingCompletedAt
        case sex, notificationPrefs, featurePrefs
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        displayMode = try container.decodeIfPresent(String.self, forKey: .displayMode)
        locale = try container.decodeIfPresent(String.self, forKey: .locale)
        tier = try container.decodeIfPresent(String.self, forKey: .tier)
        heightCm = try container.decodeIfPresent(Int.self, forKey: .heightCm)
        birthDate = Self.date(in: container, forKey: .birthDate)
        targetWeightKg = try container.decodeIfPresent(Double.self, forKey: .targetWeightKg)
        sleepTargetMinutes = try container.decodeIfPresent(Int.self, forKey: .sleepTargetMinutes)
        sleepBedtimeTargetMin = try container.decodeIfPresent(Int.self, forKey: .sleepBedtimeTargetMin)
        ftpW = try container.decodeIfPresent(Int.self, forKey: .ftpW)
        maxHr = try container.decodeIfPresent(Int.self, forKey: .maxHr)
        lthr = try container.decodeIfPresent(Int.self, forKey: .lthr)
        runThresholdPaceSecPerKm = try container.decodeIfPresent(Double.self, forKey: .runThresholdPaceSecPerKm)
        runEasyPaceSecPerKm = try container.decodeIfPresent(Double.self, forKey: .runEasyPaceSecPerKm)
        swimCssSecPer100m = try container.decodeIfPresent(Double.self, forKey: .swimCssSecPer100m)
        defaultPoolLengthM = try container.decodeIfPresent(Int.self, forKey: .defaultPoolLengthM)
        vo2maxRunning = try container.decodeIfPresent(Int.self, forKey: .vo2maxRunning)
        vo2maxCycling = try container.decodeIfPresent(Int.self, forKey: .vo2maxCycling)
        thresholdsSyncedAt = Self.date(in: container, forKey: .thresholdsSyncedAt)
        hrZoneMethod = (try? container.decodeIfPresent(String.self, forKey: .hrZoneMethod)).flatMap(HrZoneMethod.init(rawValue:))
        hrZoneMethodSince = try? container.decodeIfPresent(String.self, forKey: .hrZoneMethodSince)
        hrZoneMethodBefore = (try? container.decodeIfPresent(String.self, forKey: .hrZoneMethodBefore)).flatMap(HrZoneMethod.init(rawValue:))
        equipment = try container.decodeIfPresent(V1AthleteEquipment.self, forKey: .equipment)
        practicedSports = try container.decodeIfPresent(V1AthletePracticedSports.self, forKey: .practicedSports)
        trainingAvailability = try? container.decodeIfPresent(
            V1TrainingAvailability.self,
            forKey: .trainingAvailability
        )
        sex = (try? container.decodeIfPresent(String.self, forKey: .sex)).flatMap(AthleteSex.init(rawValue:))
        notificationPrefs = try? container.decodeIfPresent(V1NotificationPrefs.self, forKey: .notificationPrefs)
        featurePrefs = try? container.decodeIfPresent(V1FeaturePrefs.self, forKey: .featurePrefs)
        onboardingCompletedAt = Self.date(in: container, forKey: .onboardingCompletedAt)
        needsOnboarding = container.contains(.onboardingCompletedAt)
            && ((try? container.decodeNil(forKey: .onboardingCompletedAt)) ?? false)
    }

    /// `birthDate` is a Prisma `@db.Date` and serialises as `1990-04-12T00:00:00.000Z`,
    /// while `thresholdsSyncedAt` carries fractional seconds. Both are read leniently, and a
    /// date the app cannot parse is dropped rather than failing the whole profile.
    private static func date(
        in container: KeyedDecodingContainer<CodingKeys>,
        forKey key: CodingKeys
    ) -> Date? {
        guard let raw = try? container.decodeIfPresent(String.self, forKey: key), !raw.isEmpty else {
            return nil
        }
        return try? Date.fromAPI(raw)
    }

    /// Written only for the app's own cache (`docs/adr/0007`) — the server never reads this
    /// encoding back, so it need only round-trip through `init(from:)` above.
    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encodeIfPresent(displayMode, forKey: .displayMode)
        try container.encodeIfPresent(locale, forKey: .locale)
        try container.encodeIfPresent(tier, forKey: .tier)
        try container.encodeIfPresent(heightCm, forKey: .heightCm)
        try container.encodeIfPresent(birthDate?.toAPI, forKey: .birthDate)
        try container.encodeIfPresent(targetWeightKg, forKey: .targetWeightKg)
        try container.encodeIfPresent(sleepTargetMinutes, forKey: .sleepTargetMinutes)
        try container.encodeIfPresent(sleepBedtimeTargetMin, forKey: .sleepBedtimeTargetMin)
        try container.encodeIfPresent(ftpW, forKey: .ftpW)
        try container.encodeIfPresent(maxHr, forKey: .maxHr)
        try container.encodeIfPresent(lthr, forKey: .lthr)
        try container.encodeIfPresent(runThresholdPaceSecPerKm, forKey: .runThresholdPaceSecPerKm)
        try container.encodeIfPresent(runEasyPaceSecPerKm, forKey: .runEasyPaceSecPerKm)
        try container.encodeIfPresent(swimCssSecPer100m, forKey: .swimCssSecPer100m)
        try container.encodeIfPresent(defaultPoolLengthM, forKey: .defaultPoolLengthM)
        try container.encodeIfPresent(vo2maxRunning, forKey: .vo2maxRunning)
        try container.encodeIfPresent(vo2maxCycling, forKey: .vo2maxCycling)
        try container.encodeIfPresent(thresholdsSyncedAt?.toAPI, forKey: .thresholdsSyncedAt)
        try container.encodeIfPresent(hrZoneMethod?.rawValue, forKey: .hrZoneMethod)
        try container.encodeIfPresent(hrZoneMethodSince, forKey: .hrZoneMethodSince)
        try container.encodeIfPresent(hrZoneMethodBefore?.rawValue, forKey: .hrZoneMethodBefore)
        try container.encodeIfPresent(equipment, forKey: .equipment)
        try container.encodeIfPresent(practicedSports, forKey: .practicedSports)
        try container.encodeIfPresent(trainingAvailability, forKey: .trainingAvailability)
        try container.encodeIfPresent(sex?.rawValue, forKey: .sex)
        try container.encodeIfPresent(notificationPrefs, forKey: .notificationPrefs)
        try container.encodeIfPresent(featurePrefs, forKey: .featurePrefs)
        // An explicit null keeps "not finished" through the cache, as the server sends it.
        if needsOnboarding {
            try container.encodeNil(forKey: .onboardingCompletedAt)
        } else {
            try container.encodeIfPresent(onboardingCompletedAt?.toAPI, forKey: .onboardingCompletedAt)
        }
    }
}

nonisolated extension V1AthleteProfile {
    /// The blobs the server merges key by key rather than replaces (the web's `jsonBlobPatch`).
    private static let mergedFields: Set<String> = ["notificationPrefs", "featurePrefs"]

    /// The profile as the server will hold it once `patch` lands — what a save shows at once.
    /// Built through the profile's own coding, so a field reads exactly as the server's echo
    /// would; a patch this cannot apply leaves the profile as it is, and the echo corrects it.
    func applying(_ patch: AthleteProfilePatch) -> V1AthleteProfile {
        guard let data = try? JSONEncoder().encode(self),
              case .object(var fields)? = try? JSONDecoder().decode(JSONValue.self, from: data)
        else { return self }
        for (key, value) in patch.fields {
            if Self.mergedFields.contains(key),
               case .object(let current)? = fields[key],
               case .object(let changes) = value {
                fields[key] = .object(current.merging(changes) { _, new in new })
            } else {
                fields[key] = value
            }
        }
        guard let merged = try? JSONEncoder().encode(JSONValue.object(fields)),
              let applied = try? JSONDecoder().decode(V1AthleteProfile.self, from: merged)
        else { return self }
        return applied
    }
}

/// The profile fields the app can write, with the server's key for each.
///
/// Named rather than stringly-typed at the call site so a patch cannot invent a key the API
/// would ignore in silence. `vo2max*` and `thresholdsSyncedAt` are absent on purpose: the
/// web's patch validator does not accept them, so they are read and never written — a VO₂max
/// comes from Garmin or from an estimate, never from a field.
nonisolated enum AthleteProfileField: String, CaseIterable, Sendable {
    case displayMode
    case locale
    case heightCm
    case birthDate
    case targetWeightKg
    case sleepTargetMinutes
    case sleepBedtimeTargetMin
    case ftpW
    case maxHr
    case lthr
    case runThresholdPaceSecPerKm
    case runEasyPaceSecPerKm
    case swimCssSecPer100m
    case defaultPoolLengthM
    case hrZoneMethod
    case equipment
    case practicedSports
    case trainingAvailability
    case trainingBackground
    case sex
    case notificationPrefs

    static let expertDisplayMode = "expert"
    static let essentialDisplayMode = "essential"
}

/// The fields of one save, and nothing else.
///
/// The web's validator is explicit about why this matters: a PATCH that materialised every
/// field it had not been given wrote ten nulls for a one-field save, and that is how a
/// profile lost its thresholds. So an untouched field is *absent* from the body, and only a
/// field the athlete cleared is sent as `null`. A Swift `Codable` struct of optionals cannot
/// express that difference — `encodeIfPresent` drops both — so the body is built key by key.
nonisolated struct AthleteProfilePatch: Equatable, Sendable {
    private(set) var fields: [String: JSONValue] = [:]

    init() {}

    var isEmpty: Bool { fields.isEmpty }

    /// Records an equipment inventory update.
    mutating func setEquipment(_ equipment: V1AthleteEquipment?) {
        guard let equipment else {
            fields[AthleteProfileField.equipment.rawValue] = .null
            return
        }
        var obj: [String: JSONValue] = [
            "version": .number(Double(equipment.version)),
            "owned": .array(equipment.owned.map { .string($0) })
        ]
        if let venue = equipment.strengthVenue {
            obj["strengthVenue"] = .string(venue)
        } else {
            obj["strengthVenue"] = .null
        }
        fields[AthleteProfileField.equipment.rawValue] = .object(obj)
    }

    /// Records a practiced sports update.
    mutating func setPracticedSports(_ practicedSports: V1AthletePracticedSports?) {
        guard let practicedSports else {
            fields[AthleteProfileField.practicedSports.rawValue] = .null
            return
        }
        let obj: [String: JSONValue] = [
            "version": .number(Double(practicedSports.version)),
            "sports": .array(practicedSports.sports.map { .string($0) })
        ]
        fields[AthleteProfileField.practicedSports.rawValue] = .object(obj)
    }

    /// Records the declared training week. An empty week is sent as declared-empty, not as
    /// `null`, as the web's onboarding does when the athlete skips the step.
    /// What the athlete does per endurance sport (SHARPIT-WEBAPP ADR-218); only answered sports go.
    mutating func setTrainingBackground(_ practice: [String: OnboardingPractice]) {
        let sports: [String: JSONValue] = practice.reduce(into: [:]) { result, entry in
            guard let span = entry.value.span, let minutes = entry.value.continuousMin else { return }
            result[entry.key] = .object([
                "span": .string(span.rawValue),
                "sessionsPerWeek": .number(Double(entry.value.sessionsPerWeek ?? 0)),
                "continuousMin": .number(Double(minutes)),
            ])
        }
        fields[AthleteProfileField.trainingBackground.rawValue] = .object([
            "version": .number(1),
            "sports": .object(sports),
        ])
    }

    mutating func setTrainingAvailability(_ availability: V1TrainingAvailability) {
        var obj: [String: JSONValue] = [
            "version": .number(Double(availability.version)),
            "targetSessionsPerWeek": availability.targetSessionsPerWeek.map { JSONValue.number(Double($0)) } ?? .null,
            "availableWeekdays": .array(availability.availableWeekdays.map { JSONValue.number(Double($0)) })
        ]
        if let intensity = availability.intensity { obj["intensity"] = .string(intensity.rawValue) }
        // The structured week rides along whole: the server replaces the object, so a field
        // left out here would be erased (SHARPIT ADR-152).
        if let start = availability.earliestStart { obj["earliestStart"] = .string(start) }
        if let end = availability.latestEnd { obj["latestEnd"] = .string(end) }
        if let days = availability.days, !days.isEmpty {
            obj["days"] = .object(days.mapValues { plan in
                var day: [String: JSONValue] = [:]
                if let slots = plan.slots, !slots.isEmpty {
                    day["slots"] = .array(slots.map { .object(["start": .string($0.start), "end": .string($0.end)]) })
                }
                if let length = plan.length { day["length"] = .string(length.rawValue) }
                if let sports = plan.sports, !sports.isEmpty { day["sports"] = .array(sports.map { .string($0) }) }
                return .object(day)
            })
        }
        if let gap = availability.minHoursBetweenSessions { obj["minHoursBetweenSessions"] = .number(Double(gap)) }
        if let sprints = availability.sprints { obj["sprints"] = .string(sprints.rawValue) }
        fields[AthleteProfileField.trainingAvailability.rawValue] = .object(obj)
    }

    /// Records the declared sex; nil clears it.
    mutating func setSex(_ sex: AthleteSex?) {
        fields[AthleteProfileField.sex.rawValue] = sex.map { .string($0.rawValue) } ?? .null
    }

    /// Records one or more notification preferences. The server merges them over what it
    /// stores, so a toggle sends only itself and never resets the others.
    /// One feature on or off; the server merges it over the others.
    mutating func setFeature(_ feature: SharpitFeature, on: Bool) {
        fields["featurePrefs"] = .object(["version": .number(1), feature.rawValue: .bool(on)])
    }

    /// Every feature at once — the onboarding's answer, which must not leave one at its default.
    mutating func setFeatures(_ choices: [SharpitFeature: Bool]) {
        var obj: [String: JSONValue] = ["version": .number(1)]
        for (feature, on) in choices { obj[feature.rawValue] = .bool(on) }
        fields["featurePrefs"] = .object(obj)
    }

    mutating func setNotificationPrefs(_ changes: [String: JSONValue]) {
        var obj = changes
        obj["version"] = .number(1)
        fields[AthleteProfileField.notificationPrefs.rawValue] = .object(obj)
    }

    /// A new zone method and where it applies (SHARPIT ADR-165): always sent with its scope, so
    /// the server never has to guess whether the history is rewritten.
    mutating func setHrZoneMethod(_ method: HrZoneMethod, scope: HrZoneMethodScope) {
        fields[AthleteProfileField.hrZoneMethod.rawValue] = .string(method.rawValue)
        fields["hrZoneMethodScope"] = .string(scope.rawValue)
    }

    /// Records a field the athlete changed. `nil` clears it server-side.
    mutating func set(_ field: AthleteProfileField, _ value: JSONValue?) {
        fields[field.rawValue] = value ?? .null
    }

    mutating func set(_ field: AthleteProfileField, int value: Int?) {
        set(field, value.map { JSONValue.number(Double($0)) })
    }

    mutating func set(_ field: AthleteProfileField, double value: Double?) {
        set(field, value.map(JSONValue.number))
    }

    mutating func set(_ field: AthleteProfileField, string value: String?) {
        let trimmed = value?.trimmingCharacters(in: .whitespaces)
        set(field, trimmed.flatMap { $0.isEmpty ? nil : JSONValue.string($0) })
    }

    /// Records a field only when it differs from what was loaded, so saving a form the
    /// athlete opened and closed sends nothing at all.
    mutating func setIfChanged(_ field: AthleteProfileField, int value: Int?, was previous: Int?) {
        guard value != previous else { return }
        set(field, int: value)
    }

    mutating func setIfChanged(_ field: AthleteProfileField, double value: Double?, was previous: Double?) {
        guard value != previous else { return }
        set(field, double: value)
    }

    var body: [String: Any] {
        fields.mapValues(\.foundationObject)
    }
}
