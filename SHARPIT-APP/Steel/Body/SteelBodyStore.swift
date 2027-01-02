import Foundation
import Observation
import SwiftData

/// What the body is read from, over the clients the shipped pages use.
struct SteelBodyServices {
    var health: any BodyServing & HealthOverviewServing = BodyClient()
    var profile: any AthleteProfileServing & BodyCompositionServing = AthleteProfileClient()
    var recovery: any RecoveryServing
    /// Nil where the server's client does not read it.
    var adaptation: (any AdaptationServing)?
    var muscles: any MuscleFreshnessServing = MuscleFreshnessClient()
    var zones: any SensitiveZoneServing = PhysicalNoteClient()
    var blood: any BloodTestServing & BloodTestWriting & BloodTestReading = BloodTestClient()
    var meals: any FoodLogServing = FoodLogClient()
    /// Nil where the day's own client does not read them.
    var nutrition: (any NutritionServing)?
    var journal: any JournalServing = JournalClient()
    var wellness: (any WellnessServing)?
    var weight: any BodyWeightWriting = BodyWeightClient()
    var healthWriter: (any HealthWriting)? = HealthKitWriter()
    /// The sessions a load is added up from.
    var activities: (any ActivityServing)?
}

/// The page open over the body.
enum SteelBodyLeaf: Hashable, Identifiable {
    case fuel, journal, sleep, recovery, effort, muscles, zones, hurt, age, blood, bloodImport, share
    case zone(String)
    case marker(V1HealthMarker.Key)

    var id: Self { self }
}

@Observable
final class SteelBodyStore {
    let day: SteelDayStore
    // Read and decoded from the iPhone as each is made: they wait for Santé, closed at launch.
    @ObservationIgnored private(set) lazy var health = SanteStore(client: services.health, tokenProvider: tokenProvider, modelContext: modelContext)
    @ObservationIgnored private(set) lazy var corps = CorpsStore(
        overviewClient: services.health, profileClient: services.profile, bodyClient: services.profile, recoveryClient: services.recovery,
        tokenProvider: tokenProvider, healthWriter: services.healthWriter
    )
    @ObservationIgnored private(set) lazy var muscles = MuscleFreshnessStore(client: services.muscles, tokenProvider: tokenProvider, modelContext: modelContext)
    /// Its dates are read once a reading: the page asks for it at every step of the finger.
    var muscleCourse: SteelMuscleCourse? {
        let timeline = muscles.reading?.timeline
        if timeline != courseRead.of { courseRead = (timeline, SteelMuscleCourse(timeline)) }
        return courseRead.course
    }
    @ObservationIgnored private var courseRead: (of: V1MuscleTimeline?, course: SteelMuscleCourse?) = (nil, nil)
    @ObservationIgnored private(set) lazy var blood = BloodTestsStore(client: services.blood, tokenProvider: tokenProvider, modelContext: modelContext)
    @ObservationIgnored private(set) lazy var journal = makeJournal()
    /// Nil where the journal's client compares nothing.
    @ObservationIgnored private(set) lazy var effects = (services.journal as? any JournalAnalysesServing).map { [tokenProvider] in JournalAnalysesStore(client: $0, tokenProvider: tokenProvider) }
    let zones: SensitiveZonesStore
    let food: SteelFoodStore
    private(set) var adaptation: V1AdaptationResponse?
    private(set) var profile: V1AthleteProfile?
    /// Known from the last opening: the right body stands there from the first frame.
    @ObservationIgnored private lazy var keptSex = ResponseCache.read(V1AthleteProfile.self, key: ResponseCacheKey.athleteProfile, context: modelContext)?.sex
    var sex: AthleteSex? { profile?.sex ?? keptSex }
    /// A year of nights: the six months and the six weeks are cut in it.
    private(set) var heart: [CorpsPoint] = []
    /// A year of each measure a graph is drawn from.
    private(set) var tracks: [Track: [CorpsPoint]] = [:]
    /// The nights' courses read, by the morning they end on.
    private(set) var courses: [String: SteelNightCourse] = [:]
    var leaf: SteelBodyLeaf?

    enum Track: CaseIterable { case sleep, heart, pulse, stress, load, age, readiness, strain, weight }

    private let services: SteelBodyServices
    let tokenProvider: () async throws -> String
    private let gate = LoadGate()
    private let modelContext: ModelContext?

    init(day: SteelDayStore, services: SteelBodyServices, tokenProvider: @escaping () async throws -> String, modelContext: ModelContext?) {
        self.day = day
        self.services = services
        self.tokenProvider = tokenProvider
        self.modelContext = modelContext
        zones = SensitiveZonesStore(client: services.zones, tokenProvider: tokenProvider, modelContext: modelContext)
        food = SteelFoodStore(
            client: services.meals, nutrition: services.nutrition ?? SharpitClient(), dayId: day.today.dayId, tokenProvider: tokenProvider,
            healthWriter: services.healthWriter, modelContext: modelContext, shelf: services.healthWriter == nil ? nil : .shared
        )
        food.onChanged = { [day, food] in if food.dayId == day.today.dayId { Task { await day.nutrition.load(trainingDayId: food.dayId) } } }
    }

    private func makeJournal() -> JournalStore {
        let wellness = services.wellness
        return JournalStore(
            client: services.journal, tokenProvider: tokenProvider, modelContext: modelContext,
            checkin: wellness.map { client in
                { @Sendable dayId, token in
                    try await client.wellnessCheckin(trainingDayId: dayId, token: token).entry
                }
            }
        )
    }

    /// The meals and the journal can be turned to another day: opened again, they are back on Jour's.
    func settle(_ leaf: SteelBodyLeaf, on asked: String? = nil) {
        let shown = asked ?? day.today.dayId
        if leaf == .fuel { Task { await food.show(day: shown) } }
        if leaf == .journal, journal.trainingDayId != shown, let date = TrainingDayId.date(shown) { Task { await journal.selectDate(date) } }
    }

    /// Coming back from a page of its own reads nothing again; what is written here reads itself.
    func loadIfStale() async {
        await gate.run {
            await self.load()
            return self.overview != nil
        }
    }

    func load() async {
        await SharpitLastAnswer.load(self) { await readAll() }
        // The server keeps no past of it: the iPhone writes it down, one value a day.
        if let age = self.overview?.synthesis.biologicalAge { tracks[.age] = SteelAgeLog.keep(age.years) }
    }

    /// The body as the iPhone kept it, laid out before Santé is opened.
    func recall() async { await SharpitLastAnswer.recall(self) { await readAll() } }

    private func readAll() async {
        async let overview: Void = health.load()
        async let metrics: Void = corps.load()
        async let fresh: Void = muscles.load()
        async let sore: Void = zones.load()
        async let tests: Void = blood.load()
        async let nights: Void = readTracks()
        async let who: Void = readProfile()
        async let answer: Void = readAdaptation()
        _ = await (overview, metrics, fresh, sore, tests, nights, who, answer)
    }

    func refresh() async {
        async let body: Void = load()
        async let today: Void = day.load(force: true)
        _ = await (body, today)
    }

    private func readTracks() async {
        guard let token = try? await tokenProvider() else { return }
        async let heart = try? services.health.bodySeries(metric: .hrv, range: .year, token: token)
        async let pulse = try? services.health.bodySeries(metric: .restingHr, range: .year, token: token)
        async let weight = try? services.health.bodySeries(metric: .weight, range: .year, token: token)
        async let sleep = series("sleepMin", token: token)
        async let stress = series("stress", token: token)
        async let load = readLoad(token: token)
        async let readiness = series("readiness", token: token)
        async let strain = series("strain", token: token)
        let (readHeart, readPulse, readSleep, readStress, readLoad) = await (heart, pulse, sleep, stress, load)
        let (readReadiness, readStrain) = await (readiness, strain)
        if let readReadiness { tracks[.readiness] = readReadiness }
        if let readStrain { tracks[.strain] = readStrain }
        if let readHeart {
            self.heart = CorpsReadout.points(from: readHeart)
            tracks[.heart] = self.heart
        }
        if let readWeight = await weight { tracks[.weight] = CorpsReadout.points(from: readWeight) }
        if let readPulse { tracks[.pulse] = CorpsReadout.points(from: readPulse) }
        if let readSleep { tracks[.sleep] = readSleep }
        if let readStress { tracks[.stress] = readStress }
        if let readLoad { tracks[.load] = readLoad }
    }

    /// A year of a night's own measure; nil when the server does not serve it.
    func year(of metric: String) async -> [CorpsPoint]? {
        guard let token = try? await tokenProvider() else { return nil }
        return await series(metric, token: token)
    }

    private func series(_ metric: String, token: String) async -> [CorpsPoint]? {
        guard let client = services.health as? any DaySeriesServing else { return nil }
        return (try? await client.daySeries(metric, range: .year, token: token)).map(CorpsReadout.points(from:))
    }

    /// What was done each day of a year; nil when it cannot be read.
    func sportsByDay() async -> [Date: [V1ActivityType]]? {
        guard let token = try? await tokenProvider(), let done = try? await services.activities?.lastYear(token: token) else { return nil }
        return Dictionary(grouping: done) { Calendar.current.startOfDay(for: $0.date) }.mapValues { $0.map(\.type) }
    }

    /// What was trained, day by day over a year; a day of rest counts for nothing, and is drawn so.
    private func readLoad(token: String) async -> [CorpsPoint]? {
        let calendar = Calendar.current, today = calendar.startOfDay(for: .now)
        guard let from = calendar.date(byAdding: .day, value: -364, to: today),
              let done = try? await services.activities?.lastYear(token: token), let first = done.map(\.date).min() else { return nil }
        let loads = Dictionary(grouping: done) { calendar.startOfDay(for: $0.date) }.mapValues { $0.compactMap(\.load).reduce(0, +) }
        let start = max(from, calendar.startOfDay(for: first))
        return (0...(calendar.dateComponents([.day], from: start, to: today).day ?? 0)).compactMap { step in
            calendar.date(byAdding: .day, value: step, to: start).map { CorpsPoint(date: $0, value: loads[$0] ?? 0) }
        }
    }

    /// A year when the server gives it, else the month the day itself carries.
    func track(_ track: Track, on day: String) -> [CorpsPoint] {
        if let known = tracks[track], !known.isEmpty { return known }
        switch track {
        case .sleep:
            return (self.day.reads[day]?.sleep?.history ?? []).compactMap { night in night.minutes.flatMap { minutes in TrainingDayId.date(night.date).map { CorpsPoint(date: $0, value: minutes) } } }
        case .pulse: return marker(.restingHr)?.series ?? []
        case .heart: return marker(.hrv)?.series ?? []
        case .weight: return marker(.weight)?.series ?? []
        case .stress, .load, .age: return []
        case .readiness: return month { $0.recovery?.readinessScore }
        case .strain: return month { $0.effort?.strain.score }
        }
    }

    /// Out of the days that came with the page: there before a year of them is.
    private func month(_ value: (V1BodyDay) -> Double?) -> [CorpsPoint] {
        day.bodily.days.values.compactMap { one in value(one).flatMap { value in TrainingDayId.date(one.trainingDayId).map { CorpsPoint(date: $0, value: value) } } }.sorted { $0.date < $1.date }
    }

    private func readProfile() async {
        guard let token = try? await tokenProvider(), let read = try? await services.profile.athleteProfile(token: token) else { return }
        profile = read
        SteelHumanShape.keep(read.sex)
    }

    private func readAdaptation() async {
        guard let client = services.adaptation, let token = try? await tokenProvider() else { return }
        adaptation = try? await client.adaptation(trainingDayId: day.today.dayId, token: token)
    }

    /// The watch's own course when Apple Health has it, else one drawn from the night's totals, and said so.
    func readNight(_ dayId: String) async {
        guard let sleep = day.night(dayId), let morning = TrainingDayId.date(sleep.trainingDayId) else { return }
        let reader = HealthKitReader()
        let recorded = reader.isAvailable ? await reader.sleepSegments(nightEndingOn: morning) : []
        if let course = SteelNightCourse(recorded, isEstimate: false), course != courses[dayId] { courses[dayId] = course }
    }

    /// There from the first frame: the watch's own once read, until then the night's totals laid out.
    func course(of sleep: V1SleepResponse) -> SteelNightCourse? {
        courses[sleep.trainingDayId] ?? SleepCourseEstimate.segments(sleep).flatMap { SteelNightCourse($0, isEstimate: true) }
    }

    /// The night shown and those a finger reaches next. A night gone by asks for nothing but its month, known
    /// most of the time; only today's has a read of its own.
    func openNight(_ shown: String) async {
        await day.readNights(around: shown)
        if day.nights.isEmpty { await turn(to: shown) } else if day.night(shown) == nil || shown == TrainingDayId.today() { await day.read(shown, ifStale: true) }
        for step in [0, -1, 1, -2, 2, -3, 3] {
            guard !Task.isCancelled, let near = SteelDayStore.day(shown, moved: step) else { return }
            if step == 0 || courses[near] == nil { await readNight(near) }
        }
    }

    /// A day's recovery and effort, as `openNight` does a night: a day gone by asks for nothing but its month.
    func openBodyDay(_ shown: String) async {
        async let days: Void = day.readBodyDays(around: shown)
        async let nights: Void = day.readNights(around: shown)
        _ = await (days, nights)
        if day.bodily.days.isEmpty {
            await turn(to: shown)
        } else if shown == TrainingDayId.today() || day.recovery(on: shown) == nil || day.effort(on: shown) == nil {
            await day.read(shown, ifStale: true)
        }
    }

    func refreshBodyDay(_ shown: String) async {
        async let month: Void = day.readBodyDays(around: shown, force: true)
        async let live: Void = day.read(shown)
        _ = await (month, live)
    }

    func refreshNight(_ shown: String) async {
        async let month: Void = day.readNights(around: shown, force: true)
        async let live: Void = day.read(shown)
        _ = await (month, live)
    }

    /// A page turned to another day: that day, then the ones beside it.
    func turn(to dayId: String) async {
        await day.read(dayId, ifStale: true)
        await day.readBeside(dayId)
    }

    // MARK: - Read

    var overview: V1HealthOverview? { health.overview }

    func marker(_ key: V1HealthMarker.Key) -> V1HealthMarker? { overview?.marker(key) }

    /// Only what the server keeps: a year of heart, a month of nights, eight weeks of load, nothing of meals.
    /// `day` ends it on a day gone by.
    func factor(_ kind: SteelGauge.Kind, isLong: Bool, until day: String? = nil) -> SteelFactor? {
        let heart = day.flatMap(TrainingDayId.date).map { last in heart.filter { Calendar.current.startOfDay(for: $0.date) <= last } } ?? heart
        switch kind {
        case .sleep:
            let nights = self.day.sleep?.history.compactMap { night in
                night.minutes.flatMap { minutes in TrainingDayId.date(night.date).map { CorpsPoint(date: $0, value: minutes) } }
            } ?? []
            return SteelFactor(days: (marker(.sleep)?.series ?? []) + nights, last: 30, floor: 25)
        case .recovery:
            return isLong ? SteelFactor(weeks: heart, last: 26, floor: 3.5) : SteelFactor(days: heart, last: 42, floor: 3.5)
        case .effort: return SteelFactor(named: self.day.effort?.weeklyTss.map { ($0.label, $0.tss) } ?? [], floor: 40)
        case .fuel:
            let days = food.history.compactMap { past in past.calories.flatMap { eaten in TrainingDayId.date(past.date).map { CorpsPoint(date: $0, value: eaten) } } }
            return SteelFactor(days: days, last: 14, floor: 180)
        }
    }

    /// A marker's whole history the server keeps, else its month.
    func series(of key: V1HealthMarker.Key, range: CorpsRange) async -> [CorpsPoint] {
        guard let metric = SanteReadout.corpsKey(key) else { return marker(key)?.series ?? [] }
        if let token = try? await tokenProvider(), let read = try? await services.health.bodySeries(metric: metric, range: range, token: token) {
            return CorpsReadout.points(from: read)
        }
        return range.filter(marker(key)?.series ?? [])
    }

    /// The muscles that carry a reading, most tired first.
    var tired: [V1MuscleFreshnessEntry] { MuscleFreshnessReadout.ranked(muscles.reading?.muscles ?? []).filter { $0.state == .fatigued || $0.state == .exhausted } }
    /// Those that still carry something, however little, most tired first.
    var loaded: [V1MuscleFreshnessEntry] { MuscleFreshnessReadout.ranked(muscles.reading?.muscles ?? []).filter { $0.state != .calibrating && $0.freshnessPct < 95 } }
    var hasMuscles: Bool { muscles.reading?.muscles.contains { $0.state != .calibrating } == true }

    /// The open zones, the sorest first.
    var sore: [V1SensitiveZone] { (zones.zones?.open ?? []).sorted { ($0.severity ?? -1) > ($1.severity ?? -1) } }

    // MARK: - Write

    /// Shown at once and sent behind; put back when the server refuses for good.
    private func patch(_ patch: AthleteProfilePatch) {
        guard let before = profile, !patch.isEmpty else { return }
        profile = before.applying(patch)
        Task {
            do {
                profile = try await SharpitRetry.run { try await self.services.profile.patchAthleteProfile(patch, token: try await self.tokenProvider()) }
                await corps.load()
                await health.load()
            } catch {
                profile = before
                SharpitWriteFailures.shared.report(String(localized: "Ton objectif n’a pas pu être gardé."))
            }
        }
    }

    func aim(sleepMinutes: Int) {
        var change = AthleteProfilePatch()
        change.setIfChanged(.sleepTargetMinutes, int: sleepMinutes, was: profile?.sleepTargetMinutes)
        patch(change)
    }

    /// Nil goes back to the bedtime SharpIt advises.
    func aim(bedtime minutes: Int?) {
        var change = AthleteProfilePatch()
        change.setIfChanged(.sleepBedtimeTargetMin, int: minutes, was: profile?.sleepBedtimeTargetMin)
        patch(change)
    }

    /// Nil aims at none.
    func aim(kilograms: Double?) {
        var change = AthleteProfilePatch()
        change.setIfChanged(.targetWeightKg, double: kilograms, was: profile?.targetWeightKg)
        patch(change)
    }

    func weighed(_ kilograms: Double) async -> Bool {
        do {
            try await SharpitRetry.run { try await self.services.weight.saveWeight(kilograms: kilograms, on: .now, token: try await self.tokenProvider()) }
            await health.load()
            await corps.load()
            return true
        } catch {
            SharpitWriteFailures.shared.report(String(localized: "Ta pesée n’a pas pu être gardée."))
            return false
        }
    }

    func importStore() -> BloodTestImportStore {
        gate.invalidate()
        return BloodTestImportStore(client: services.blood, tokenProvider: tokenProvider)
    }

    func readingStore() -> BloodTestReadingStore { BloodTestReadingStore(client: services.blood, tokenProvider: tokenProvider) }
}

/// The age of the body, written down on the iPhone the days it is read.
enum SteelAgeLog {
    static let key = "sharpit.bodyAge.log"

    /// Erased with the account's other local data when another athlete signs in.
    static func keep(_ years: Double, on day: String = TrainingDayId.today(), in defaults: UserDefaults = .standard) -> [CorpsPoint] {
        let owner = defaults.string(forKey: LocalAccountData.ownerKey) ?? ""
        var kept = (defaults.dictionary(forKey: key) as? [String: [String: Double]])?[owner] ?? [:]
        kept[day] = years
        defaults.set([owner: kept], forKey: key)
        return kept.compactMap { day, years in TrainingDayId.date(day).map { CorpsPoint(date: $0, value: years) } }.sorted { $0.date < $1.date }
    }
}
