import Foundation
import Observation
import SwiftData

/// Everything Jour reads, over the stores and clients the shipped Résumé already uses. Each measure
/// is read on its own: one that fails leaves its dash and never holds the page.
@Observable
final class SteelDayStore {
    let today: TodayStore
    let nutrition: NutritionTodayStore
    let status: ActivityStatusStore
    /// What was read of each day, kept: a day seen once is there at once, and the pages beside the one shown
    /// are drawn from it while a finger turns them.
    private(set) var reads: [String: Read] = [:]
    /// The nights gone by, whole: a month comes in one answer, kept on the iPhone, so that turning from one to the
    /// next asks nothing and no part of the page comes after another (`docs/adr/0116`).
    private(set) var nights: [String: V1SleepResponse] = [:]
    /// This morning's answer, nil until it is known whether there is one.
    private(set) var hasFeeling: Bool?
    /// Today's proposal was just answered: Jour says so, and offers to take it back, until it is left.
    var hasJustDecided = false
    private var seenOffer = UserDefaults.standard.string(forKey: SteelDayStore.seenOfferKey)
    static let seenOfferKey = "sharpit.dayOffer.seen"

    struct Read {
        var sleep: V1SleepResponse?
        var recovery: V1RecoveryResponse?
        var effort: V1EffortResponse?
        /// The day's meals; nil until they are read, or when nothing was written down.
        var food: V1NutritionDay?
        /// The heart through the day, from Apple Health.
        var beats: [SteelBeat] = []
        var moves: [SteelMove] = []
        /// The battery through the day.
        var battery = SteelBattery()
        /// The server answered, or could not.
        var isAsked = false
    }

    var sleep: V1SleepResponse? { reads[today.dayId]?.sleep }
    var recovery: V1RecoveryResponse? { reads[today.dayId]?.recovery }
    var effort: V1EffortResponse? { reads[today.dayId]?.effort }

    @ObservationIgnored private var markers: [V1DataDaysDomain: DataDaysMarker] = [:]
    /// The day the meals' own store stands on: before it answers, its figures are another day's.
    private var fedDay: String?
    private let meals: any NutritionServing
    private let heart: any SteelHeartReading
    /// The watch's own, by the server; a demo makes it up or has none.
    private let pulse: (any DayHeartServing)?
    private let signals: any SleepServing & RecoveryServing & EffortServing
    /// Nil where the client reads its nights one by one.
    private let nightly: (any SleepNightsServing)?
    @ObservationIgnored private var nightsAt: Date?
    /// The one on its way, joined rather than asked twice: the app opening and the page just touched both want it.
    @ObservationIgnored private var nightsRead: Task<Void, Never>?
    private let wellness: any WellnessServing
    /// When the server last gave a day whole.
    @ObservationIgnored private var answeredAt: [String: Date] = [:]
    @ObservationIgnored private var beside: Task<Void, Never>?
    private let tokenProvider: () async throws -> String

    init(
        today: any TodayServing,
        signals: any SleepServing & RecoveryServing & EffortServing,
        nutrition: any NutritionServing,
        status: any ActivityStatusServing,
        wellness: any WellnessServing,
        pulse: (any DayHeartServing)? = nil,
        tokenProvider: @escaping () async throws -> String,
        modelContext: ModelContext?
    ) {
        self.pulse = signals as? any DayHeartServing ?? pulse
        self.today = TodayStore(client: today, proposals: today as? any MorningProposalServing ?? SharpitClient(), tokenProvider: tokenProvider, modelContext: modelContext)
        self.nutrition = NutritionTodayStore(client: nutrition, tokenProvider: tokenProvider, modelContext: modelContext)
        self.status = ActivityStatusStore(client: status, tokenProvider: tokenProvider)
        self.signals = signals
        nightly = signals as? any SleepNightsServing
        meals = nutrition
        heart = signals as? any SteelHeartReading ?? SteelHealthHeart()
        self.wellness = wellness
        self.tokenProvider = tokenProvider
    }

    func load(force: Bool = false) async {
        let day = today.dayId
        async let kept: Void = recallNights()
        // Never back to loading: a second read asked for as the first one lands (the app coming back)
        // would find the day fresh, read nothing, and leave the page waiting.
        async let fold: Void = today.load(resetToLoading: false, force: force)
        async let food: Void = feed(day, force: force)
        async let mode: Void = force ? status.load() : status.loadIfNeeded()
        async let body: Void = read(day, ifStale: !force)
        async let morning: Void = readFeeling()
        _ = await (kept, fold, food, mode, body, morning)
        // Ahead of a swipe: nothing on screen waits for them.
        beside?.cancel()
        beside = Task {
            await readNights(around: day)
            try? await Task.sleep(for: .seconds(1.5))
            if !Task.isCancelled { await readBeside(day) }
        }
    }

    private func feed(_ day: String, force: Bool) async {
        if force { await nutrition.load(trainingDayId: day) } else { await nutrition.loadIfNeeded(trainingDayId: day) }
        if day == today.dayId { fedDay = day }
    }

    func select(day: Date) async {
        // What the day left had eaten stays with it.
        reads[today.dayId, default: Read()].food = food(on: today.dayId)
        await today.select(day: day)
        await load(force: true)
        // Turned once, a day is often turned again: the next ones are read at once.
        beside?.cancel()
        await readBeside(today.dayId)
    }

    /// The night, the recovery and the effort of a day: as last known at once, then as the server has them.
    /// `ifStale`: a return to the page, which asks nothing of a day the server answered a moment ago.
    func read(_ day: String, ifStale: Bool = false) async {
        if ifStale, let last = answeredAt[day], Date.now.timeIntervalSince(last) < LoadGate.tabStaleAfter { return }
        var known = reads[day] ?? Read()
        known.sleep = known.sleep ?? DayReadCache.shared.lastKnown(V1SleepResponse.self, day: day)
        known.recovery = known.recovery ?? DayReadCache.shared.lastKnown(V1RecoveryResponse.self, day: day)
        known.effort = known.effort ?? DayReadCache.shared.lastKnown(V1EffortResponse.self, day: day)
        reads[day] = known
        if known.beats.isEmpty, let kept = await SharpitLastAnswer.recalled({ [pulse] in try await pulse?.dayHeart(day, token: "") }), let kept, reads[day]?.beats.isEmpty == true {
            reads[day]?.beats = SteelBeat.read(kept)
            reads[day]?.battery = SteelBattery(kept)
        }
        // Beside, and never waited for: Apple Health may not answer, and what follows the day's read stood still with it.
        Task { await readPhone(day) }
        await readServer(day)
    }

    // MARK: - The nights

    /// A night as it is best known. Today's comes by its own read, which also says tonight; until that one holds
    /// the months behind, they are lent by the month's.
    func night(_ day: String) -> V1SleepResponse? {
        guard day >= TrainingDayId.today() else { return nights[day] ?? reads[day]?.sleep }
        guard var live = reads[day]?.sleep else { return nil }
        live.reading = live.reading ?? nights[day]?.reading
        return live
    }

    /// Ten minutes, or the next thing written: a sync may have brought a night the watch was late with.
    private static let nightsStaleAfter: TimeInterval = 600
    /// Asked for again this many nights before the last one known: a finger never reaches the end.
    private static let nightsAhead = 7

    /// What the iPhone kept of them, without a word to the server.
    private func recallNights() async {
        guard let nightly, nights.isEmpty, let kept = await SharpitLastAnswer.recalled({ try await nightly.sleepNights(until: nil, token: "") }), nights.isEmpty else { return }
        keep(kept)
    }

    /// The month behind `day`: at most one call, none while it is known.
    func readNights(around day: String, force: Bool = false) async {
        guard let nightly else { return }
        await recallNights()
        if force || nightsAt.map({ $0 < DayReadCache.shared.expiredAt || Date.now.timeIntervalSince($0) > Self.nightsStaleAfter }) ?? true {
            if nightsRead == nil { nightsRead = Task { await readMonth(nightly) } }
            await nightsRead?.value
        }
        guard !nights.isEmpty, let edge = Self.day(day, moved: -Self.nightsAhead), nights[edge] == nil, let until = Self.day(day, moved: Self.nightsAhead),
              let token = try? await tokenProvider(), !Task.isCancelled, let older = try? await nightly.sleepNights(until: min(until, TrainingDayId.today()), token: token) else { return }
        keep(older)
    }

    private func readMonth(_ nightly: any SleepNightsServing) async {
        defer { nightsRead = nil }
        let asked = Date.now
        guard let token = try? await tokenProvider(), let read = try? await SharpitLastAnswer.keeping({ try await nightly.sleepNights(until: nil, token: token) }) else { return }
        nightsAt = asked
        keep(read)
    }

    private func keep(_ read: [V1SleepResponse]) {
        nights.merge(read.map { ($0.trainingDayId, $0) }) { $1 }
    }

    static func day(_ day: String, moved days: Int) -> String? {
        TrainingDayId.date(day).flatMap { Calendar.current.date(byAdding: .day, value: days, to: $0) }.map { TrainingDayId.today(now: $0) }
    }

    private func readPhone(_ day: String) async {
        guard let date = TrainingDayId.date(day) else { return }
        async let beaten = heart.beats(on: date)
        async let moved = heart.moves(on: date)
        let (beats, moves) = await (beaten, moved)
        if !beats.isEmpty { reads[day, default: Read()].beats = SteelBeat.merged(reads[day]?.beats ?? [], beats) }
        if !moves.isEmpty { reads[day, default: Read()].moves = moves }
    }

    /// Garmin reaches Apple Health late and little: its day comes by the server, which it tells at once.
    private func readHeart(_ day: String, token: String) async {
        guard let watched = try? await SharpitLastAnswer.keeping({ [pulse] in try await pulse?.dayHeart(day, token: token) }) else { return }
        reads[day, default: Read()].beats = SteelBeat.merged(SteelBeat.read(watched), reads[day]?.beats ?? [])
        reads[day, default: Read()].battery = SteelBattery(watched)
    }

    private func readServer(_ day: String) async {
        guard let token = try? await tokenProvider() else { return }
        async let beaten: Void = readHeart(day, token: token)
        async let night = try? signals.sleep(trainingDayId: day, token: token)
        async let body = try? signals.recovery(trainingDayId: day, token: token)
        async let strain = try? signals.effort(trainingDayId: day, token: token)
        let (readNight, readBody, readStrain) = await (night, body, strain)
        if readNight != nil, readBody != nil, readStrain != nil { answeredAt[day] = .now }
        // One that fails leaves what was known.
        if let readNight { reads[day, default: Read()].sleep = readNight }
        if let readBody { reads[day, default: Read()].recovery = readBody }
        if let readStrain { reads[day, default: Read()].effort = readStrain }
        reads[day, default: Read()].isAsked = true
        await beaten
    }

    /// The days on either side, read ahead: a swipe brings in a page already filled.
    func readBeside(_ day: String) async {
        for beside in Self.beside(day) where reads[beside] == nil {
            async let body: Void = read(beside)
            async let food = readMeals(beside)
            let (_, eaten) = await (body, food)
            reads[beside, default: Read()].food = eaten
        }
    }

    static func beside(_ day: String) -> [String] {
        guard let shown = TrainingDayId.date(day) else { return [] }
        return [DaySwipe.Step.previous, .next].compactMap { DaySwipe.day(after: $0, from: shown) }.map { TrainingDayId.today(now: $0) }
    }

    private func readMeals(_ day: String) async -> V1NutritionDay? {
        guard let token = try? await tokenProvider() else { return nil }
        return try? await meals.nutrition(trainingDayId: day, token: token).day
    }

    private func readFeeling() async {
        guard let token = try? await tokenProvider(), let read = try? await wellness.wellnessCheckinStatus(token: token) else { return }
        hasFeeling = read.completed
    }

    /// Which days hold something, for a calendar; nil where the server's client does not say.
    func marker(_ domain: V1DataDaysDomain) -> DataDaysMarker? {
        if let known = markers[domain] { return known }
        guard let client = signals as? any DataDaysServing else { return nil }
        let marker = DataDaysMarker(tokenProvider: tokenProvider) { from, to, token in
            try await client.dataDays(domain: domain, from: from, to: to, token: token)
        }
        markers[domain] = marker
        return marker
    }

    /// The morning was said whole, on its own page.
    func said() { hasFeeling = true }

    /// Sends the one-word morning answer behind the page, as the shipped sheet does.
    func answer(_ feeling: SessionFeeling, onVerdict: @escaping () -> Void) {
        guard let athlete = UserDefaults.standard.string(forKey: LocalAccountData.ownerKey) else { return }
        let checkIn = RessentiDuJourStore(client: wellness, tokenProvider: tokenProvider, athleteId: athlete)
        checkIn.feeling = feeling
        hasFeeling = true
        checkIn.submitOptimistic(onConfirmed: { _ in onVerdict() }, onFailed: { [weak self] in
            self?.hasFeeling = false
            SharpitWriteFailures.shared.report(RessentiDuJourStore.saveFailureMessage)
        })
    }

    // MARK: - Today's proposal

    /// The proposal waiting for today, whatever day Jour was left on.
    var offer: V1TodayMorningProposal? { fold(on: TrainingDayId.today())?.morningProposal }

    /// The one answered today.
    var decided: V1TodayMorningProposal? { fold(on: TrainingDayId.today())?.morningAnswer }

    /// One the athlete has not had on screen in the coach yet.
    var isOfferNew: Bool { offer.map { $0.decisionId != seenOffer } ?? false }

    func offerSeen() {
        guard isOfferNew, let offer else { return }
        seenOffer = offer.decisionId
        UserDefaults.standard.set(offer.decisionId, forKey: Self.seenOfferKey)
    }

    /// Answers it, from Jour as from the coach. Returns whether the server took the answer.
    func settle(_ answer: MorningAnswer) async -> Bool {
        // The store of the day answers for the day it shows.
        if !today.isToday { await select(day: .now) }
        hasJustDecided = answer != .undo
        let isTaken = await today.answerMorningProposal(answer)
        if !isTaken { hasJustDecided = false }
        return isTaken
    }

    // MARK: - Read

    var fold: TodayFold? { fold(on: today.dayId) }

    func fold(on day: String) -> TodayFold? {
        if case .loaded(let fold) = today.phase, fold.trainingDayId == day { return fold }
        return TrainingDayId.date(day).flatMap(today.knownFold(on:))
    }

    private func food(on day: String) -> V1NutritionDay? {
        guard day == today.dayId, day == fedDay else { return reads[day]?.food }
        if case .loaded(let eaten) = nutrition.phase { return eaten }
        return nil
    }

    var isWaitingForData: Bool { isWaiting(on: today.dayId) }

    private func isWaiting(on day: String) -> Bool {
        if day == today.dayId, case .empty = today.phase { true } else { false }
    }

    /// `day` is the one shown, or one beside it while it is turned.
    func facts(sessions: [SteelSession], on day: String? = nil) -> SteelDayFacts {
        let day = day ?? today.dayId, sleep = reads[day]?.sleep, fold = fold(on: day)
        return SteelDayFacts(
            sessions: sessions,
            status: day == TrainingDayId.today() ? status.current : .active,
            race: fold?.race.flatMap { $0.result == nil ? $0.title : nil },
            proposal: fold?.morningProposal,
            decided: fold?.morningAnswer,
            hasJustDecided: hasJustDecided,
            recovery: reads[day]?.recovery?.readinessScore.map { Int($0.rounded()) },
            instruction: fold?.plate.safeInstruction,
            stance: SteelDayStance(fold?.plate.stateCode),
            cause: fold?.plate.limiterSignals.lazy.compactMap { $0.label(isExpert: false) }.first,
            caloriesLeft: food(on: day)?.goals?.calories.remaining.flatMap { $0.isFinite ? Int($0.rounded()) : nil },
            bedtime: (sleep?.tonight?.bedtimeMin ?? sleep?.recommendedBedtimeMin).map { minutes in
                // Minutes after midnight: a bedtime at 00:30 belongs to the evening before.
                minutes / 60 + (minutes < 720 ? 24 : 0)
            },
            wake: sleep?.wakeMin.map { $0 / 60 },
            isWaitingForData: isWaiting(on: day),
            isPast: day < TrainingDayId.today(),
            strain: reads[day]?.effort?.strain.score,
            eaten: food(on: day).flatMap { $0.calories > 0 ? Int($0.calories.rounded()) : nil }
        )
    }

    func gauges(on day: String) -> [SteelGauge] {
        let read = reads[day], eaten = food(on: day)
        return [
            .sleep(minutes: read?.sleep?.durationMin, target: read?.sleep?.targetMin),
            .recovery(score: read?.recovery?.readinessScore),
            .fuel(eaten: eaten?.calories, goal: eaten?.goals?.calories.goal),
            .effort(score: read?.effort?.strain.score, low: read?.effort?.targetBand?.low, high: read?.effort?.targetBand?.high),
        ]
    }

    var gauges: [SteelGauge] { gauges(on: today.dayId) }
}
