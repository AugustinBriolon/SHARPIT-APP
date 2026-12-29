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
    /// This morning's answer, nil until it is known whether there is one.
    private(set) var hasFeeling: Bool?
    /// What became of today's proposal.
    private(set) var offerAnswer = SteelOfferAnswer.kept(on: TrainingDayId.today())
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
        meals = nutrition
        heart = signals as? any SteelHeartReading ?? SteelHealthHeart()
        self.wellness = wellness
        self.tokenProvider = tokenProvider
    }

    func load(force: Bool = false) async {
        let day = today.dayId
        // Never back to loading: a second read asked for as the first one lands (the app coming back)
        // would find the day fresh, read nothing, and leave the page waiting.
        async let fold: Void = today.load(resetToLoading: false, force: force)
        async let food: Void = feed(day, force: force)
        async let mode: Void = force ? status.load() : status.loadIfNeeded()
        async let body: Void = read(day, ifStale: !force)
        async let morning: Void = readFeeling()
        _ = await (fold, food, mode, body, morning)
        // Ahead of a swipe: nothing on screen waits for them.
        beside?.cancel()
        beside = Task {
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
        // Side by side: one after the other, the rings waited for Apple Health, then for the heart.
        async let own: Void = readPhone(day)
        async let served: Void = readServer(day)
        _ = await (own, served)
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
    var offer: V1TodayMorningProposal? {
        let waiting = fold(on: TrainingDayId.today())?.morningProposal
        return waiting?.decisionId == offerAnswer?.decisionId ? nil : waiting
    }

    /// One the athlete has not had on screen yet.
    var isOfferNew: Bool { offer.map { $0.decisionId != seenOffer } ?? false }

    func offerSeen() {
        guard isOfferNew, let offer else { return }
        seenOffer = offer.decisionId
        UserDefaults.standard.set(offer.decisionId, forKey: Self.seenOfferKey)
    }

    /// Answers it, from Jour as from the coach. Returns whether the plan changed.
    func answerOffer(accept: Bool, name: String) async -> Bool {
        guard let offer else { return false }
        // The store of the day answers for the day it shows.
        if !today.isToday { await select(day: .now) }
        offerAnswer = SteelOfferAnswer(
            day: TrainingDayId.today(), decisionId: offer.decisionId, sessionId: offer.sessionId, name: name,
            isAccepted: accept, isEasier: offer.direction == .down, minutes: offer.to.durationMin
        )
        let hasChanged = await today.respondToMorningProposal(accept: accept)
        // Not taken by the server: it is asked again.
        if hasChanged != accept || fold(on: TrainingDayId.today())?.morningProposal?.decisionId == offer.decisionId { offerAnswer = nil } else { offerAnswer?.keep() }
        return hasChanged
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
            proposal: fold?.morningProposal.flatMap { $0.decisionId == offerAnswer?.decisionId ? nil : $0 }.map {
                .init(isEasier: $0.direction == .down, minutes: $0.to.durationMin, why: $0.why)
            },
            instruction: fold?.plate.safeInstruction,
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
