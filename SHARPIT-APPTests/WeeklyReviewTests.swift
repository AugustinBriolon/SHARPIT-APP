import Foundation
import Testing
@testable import Sharpit

private actor StubReviewClient: WeeklyReviewServing {
    var latest: V1WeeklyReview?
    var error: Error?
    private(set) var writes = 0

    init(latest: V1WeeklyReview? = nil, error: Error? = nil) {
        self.latest = latest
        self.error = error
    }

    func latestReview(token _: String) async throws -> V1WeeklyReview? {
        if let error { throw error }
        return latest
    }

    func generateReview(token _: String) async throws -> V1WeeklyReview {
        writes += 1
        if let error { throw error }
        return V1WeeklyReview(id: "r2", weekStart: "2026-09-28", content: "## Bilan")
    }
}

@Test func theReviewEnvelopeDecodes() throws {
    let json = Data(#"""
    { "review": {
        "id": "r1", "athleteId": "a", "weekStart": "2026-09-21T00:00:00.000Z",
        "content": "## Bilan\nBonne semaine.", "generatedAt": "2026-09-27T20:12:44.120Z",
        "stats": { "sessionsDone": 4, "sessionsPlanned": 5, "totalLoad": 312.4, "prevTotalLoad": 280,
                   "totalDurationMin": 290, "sleep": { "avgDurationMin": 431, "avgScore": null },
                   "recovery": { "avgReadiness": 68, "avgHrv": 55 }, "byType": [] }
    } }
    """#.utf8)

    struct Envelope: Decodable { let review: V1WeeklyReview? }
    let review = try #require(try JSONDecoder().decode(Envelope.self, from: json).review)

    #expect(review.weekStart == "2026-09-21")
    #expect(review.stats?.sessionsDone == 4)
    #expect(review.stats?.sleep?.avgDurationMin == 431)
    #expect(review.generatedAt != nil)
    #expect(review.computedReason == nil)
}

@Test func aFreeWeekDecodesAsFiguresWithoutText() throws {
    let json = Data(#"""
    { "review": {
        "id": "computed-2026-12-14", "weekStart": "2026-12-14", "content": "", "generatedAt": null,
        "computedReason": "pro",
        "stats": { "sessionsDone": 2, "sessionsPlanned": 3, "sessionsCompleted": 2, "totalLoad": 140,
                   "totalDurationMin": 95, "byType": [] }
    } }
    """#.utf8)

    struct Envelope: Decodable { let review: V1WeeklyReview? }
    let review = try #require(try JSONDecoder().decode(Envelope.self, from: json).review)

    #expect(review.computedReason == .pro)
    #expect(review.content.isEmpty)
    #expect(review.generatedAt == nil)
    #expect(review.stats?.sessionsCompleted == 2)
}

@MainActor
@Test func noReviewYetOffersToWriteOne() async {
    let store = WeeklyReviewStore(client: StubReviewClient(), tokenProvider: { "t" })

    await store.load()
    #expect(store.phase == .empty)

    await store.write()
    #expect(store.phase == .loaded(V1WeeklyReview(id: "r2", weekStart: "2026-09-28", content: "## Bilan")))
}

@MainActor
@Test func belowProTheReviewIsATeaser() async {
    let store = WeeklyReviewStore(client: StubReviewClient(error: WeeklyReviewError.proRequired), tokenProvider: { "t" })

    await store.load()

    #expect(store.phase == .proRequired)
}

@MainActor
@Test func aRateLimitedWriteKeepsTheReviewOnScreen() async {
    let existing = V1WeeklyReview(id: "r1", weekStart: "2026-09-21", content: "## Bilan")
    let client = StubReviewClient(latest: existing)
    let store = WeeklyReviewStore(client: client, tokenProvider: { "t" })
    await store.load()

    await client.fail(with: SharpitAPIError.rateLimited)
    await store.write()

    #expect(store.phase == .loaded(existing))
    #expect(store.writeError == "Tu as demandé plusieurs bilans d'affilée. Réessaie dans une heure.")
}

private extension StubReviewClient {
    func fail(with error: Error) { self.error = error }
}

@Test func onlyASubscriptionThatBillsAgainWarnsBeforeDeletion() {
    #expect(ProStore.renews(V1ProSubscription(status: "active", source: "apple", willRenew: true)))
    #expect(ProStore.renews(V1ProSubscription(status: "billing_retry", source: "apple", willRenew: true)))
    #expect(!ProStore.renews(V1ProSubscription(status: "active", source: "apple", willRenew: false)))
    #expect(!ProStore.renews(V1ProSubscription(status: "expired", source: "apple", willRenew: true)))
    #expect(!ProStore.renews(nil))
}

@Test func theReviewSplitsIntoWhatWentWellWhatToWatchAndNextWeek() {
    let sections = WeeklyReviewSections(markdown: """
    ## Bilan d'entraînement
    Tu as fait **4 séances** sur 5.

    ## Ce qui a bien marché
    - Seuil de jeudi tenu à **4:05/km**
    - Régularité : 4 séances

    ## À surveiller
    - Sommeil court mercredi

    ## Plan pour la semaine prochaine
    - Une sortie longue de 1 h 30
    """)

    #expect(sections.wins == ["Seuil de jeudi tenu à 4:05/km", "Régularité : 4 séances"])
    #expect(sections.watch == ["Sommeil court mercredi"])
    #expect(sections.nextWeek == ["Une sortie longue de 1 h 30"])
    #expect(sections.narrative.first?.title == "Bilan d'entraînement")
}

@Test func anOlderReviewKeepsItsCombinedList() {
    let sections = WeeklyReviewSections(markdown: """
    ## Points forts & points d'attention
    - Bonne régularité
    - Fatigue en fin de semaine
    """)

    #expect(sections.mixed.count == 2)
    #expect(sections.wins.isEmpty)
}

@Test func weeklyFiguresReadAsColours() {
    #expect(WeeklyReviewTone.ratio(0.8) == SharpitColor.foreground)
    #expect(WeeklyReviewTone.ratio(0.4) == SharpitColor.signalRisk)
    #expect(WeeklyReviewTone.sleep(minutes: 380) == SharpitColor.signalCaution)
}

@Test func theStripReadsSessionsVolumeAndLoadAndTheWeekIsNamedByItsDays() {
    var stats = V1WeeklyStats()
    stats.sessionsDone = 5
    stats.sessionsPlanned = 6
    stats.totalLoad = 411.6
    stats.totalDurationMin = 550
    #expect(WeeklyReviewReadout.strip(stats) == [
        ReviewHeroFigure(caption: "Séances", value: "5", unit: "/ 6"),
        ReviewHeroFigure(caption: "Volume", value: "9 h 10", unit: nil),
        ReviewHeroFigure(caption: "Charge", value: "412", unit: nil),
    ])
    #expect(WeeklyReviewReadout.standing(stats)?.text == "Semaine presque pleine")
    stats.sessionsDone = 6
    #expect(WeeklyReviewReadout.standing(stats)?.status == .good)
    stats.sessionsDone = 2
    #expect(WeeklyReviewReadout.standing(stats)?.text == "Semaine légère")
    #expect(WeeklyReviewReadout.standing(nil) == nil)
}

@MainActor @Test func theReviewIsTitledByItsWeek() {
    let french = Locale(identifier: "fr_FR")
    #expect(WeeklyReviewReadout.title(weekStart: "2026-11-02", locale: french) == "Bilan du 2 au 8 novembre")
    #expect(WeeklyReviewReadout.title(weekStart: "2026-09-28", locale: french) == "Bilan du 28 septembre au 4 octobre")
}

@Test func theFocusParagraphAndTheActionReadAsTheWeekAhead() {
    let sections = WeeklyReviewSections(markdown: """
    ## Bilan d'entraînement
    Semaine légère.

    ## Écarts à surveiller
    - Volume faible

    ## Focus semaine prochaine
    La priorité sera la **reprise du volume aérobie**.

    ## Une action
    * Réalise ta séance de vélo jeudi midi.
    """)

    #expect(sections.watch == ["Volume faible"])
    #expect(sections.nextWeek == ["La priorité sera la reprise du volume aérobie."])
    #expect(sections.actions == ["Réalise ta séance de vélo jeudi midi."])
    #expect(sections.mixed.isEmpty)
    #expect(sections.narrative.map(\.title) == ["Bilan d'entraînement"])
}

@Test func theSessionsCountThePlanWhenTheServerSendsIt() {
    // A session done the day before still counts for the plan: 2 activities, 4 of 4 planned done.
    let stats = V1WeeklyStats(sessionsDone: 2, sessionsPlanned: 4, sessionsCompleted: 4)
    #expect(WeeklyReviewReadout.sessions(stats)! == (4, 4))
    #expect(WeeklyReviewReadout.isFull(stats))
    #expect(WeeklyReviewReadout.strip(stats).first == ReviewHeroFigure(caption: "Séances", value: "4", unit: "/ 4"))
}

@Test func aSportShareIsReadByKeyOrByItsFrenchName() {
    #expect(WeeklyReviewReadout.sport("BIKE") == .bike)
    #expect(WeeklyReviewReadout.sport("Renfo") == .strength)
    #expect(WeeklyReviewReadout.sport("Natation") == .swim)
    #expect(WeeklyReviewReadout.sport("Yoga") == nil)
    #expect(WeeklyReviewReadout.duration(minutes: 52) == "52 min")
    #expect(WeeklyReviewReadout.duration(minutes: 77) == "1 h 17")
}

@Test func theRegularityStripCountsItsDaysByAdherence() {
    func day(_ adherence: V1CalorieAdherence) -> V1NutritionHistoryDay {
        V1NutritionHistoryDay(date: "2026-11-20", calories: 2000, goalCalories: 2000, adherence: adherence)
    }
    let tally = NutritionRegularityReadout.tally([day(.onTarget), day(.under), day(.under), day(.over), day(.none)])
    #expect(tally == .init(onTarget: 1, under: 2, over: 1))
    #expect(NutritionRegularityReadout.days(0) == "0 jour")
    #expect(NutritionRegularityReadout.days(3) == "3 jours")
    #expect(NutritionRegularityReadout.span(logged: 10, days: 14) == "10 jours notés sur 14")
}

@Test func theCoachsReadingBreathesTwoSentencesAParagraph() {
    let text = "Tu as tenu 4:41/km. Le bloc n'a pas dérivé. Ta nuit t'a aidé. Garde ce rythme."
    #expect(ActivityNarrativeReadout.paragraphs(text) == ["Tu as tenu 4:41/km. Le bloc n'a pas dérivé.", "Ta nuit t'a aidé. Garde ce rythme."])
    #expect(ActivityNarrativeReadout.paragraphs("Une phrase") == ["Une phrase"])
}

@Test func aPoolSwimReadsAsSetsSplitByItsRests() {
    func length(_ seconds: Double, _ strokes: Int?, _ stroke: String? = "freestyle", active: Bool = true) -> V1SwimLength {
        V1SwimLength(startSec: 0, durationSec: seconds, distanceM: active ? 25 : 0, active: active, strokes: strokes, stroke: stroke)
    }
    let lengths = [length(25, 15), length(27, 16), length(20, nil, nil, active: false),
                   length(30, 18, "drill"), length(32, 18, "drill"), length(30, 17)]
    let sets = SwimReadout.intervals(lengths)
    #expect(sets.count == 2)
    #expect(sets[0].distanceM == 50 && sets[0].durationSec == 52 && sets[0].restSec == 20)
    #expect(sets[0].paceSecPer100m == 104)
    #expect(sets[0].swolf == 42) // (52 s + 31 strokes) / 2 lengths
    #expect(sets[1].stroke == "drill" && sets[1].restSec == 0)
    #expect(SwimReadout.headline(lengths: lengths, intervals: sets) == "5 longueurs · 2 séries")
    #expect(SwimReadout.clock(45) == "45 s" && SwimReadout.clock(104) == "1:44")
}

@Test func aSwimLeavesTheWatchsMisfiresOutOfItsSets() {
    func length(_ seconds: Double, _ strokes: Int?, active: Bool = true) -> V1SwimLength {
        V1SwimLength(startSec: 0, durationSec: seconds, distanceM: active ? 50 : 0, active: active, strokes: strokes, stroke: active ? "freestyle" : nil)
    }
    // A 50 m set, a 1.4 s misfire off the wall, then a set with one length cut too fast to be true.
    let lengths = [length(49, 11), length(4, nil, active: false), length(1.4, 0), length(3, nil, active: false),
                   length(52, 24), length(12, 6), length(50, 22), length(20, nil, active: false)]
    let sets = SwimReadout.intervals(lengths)
    #expect(sets.count == 2)
    #expect(sets[0].restSec == 8.4) // its rest, the misfire and the rest after it
    #expect(sets[1].distanceM == 150) // the mis-cut length still counts in the distance
    #expect(sets[1].swolf == 74) // (52 + 24 + 50 + 22) / 2: the 12 s length is out
}

@Test func aSwimsLengthsLieOverItsRecordingAsPaceAndSwolf() {
    let lengths = [
        V1SwimLength(startSec: 0, durationSec: 50, distanceM: 50, active: true, strokes: 20, stroke: "freestyle"),
        V1SwimLength(startSec: 50, durationSec: 30, distanceM: 0, active: false, strokes: nil, stroke: nil),
        V1SwimLength(startSec: 80, durationSec: 12, distanceM: 50, active: true, strokes: 6, stroke: "freestyle"),
    ]
    let recording = [10.0, 60, 85].map { V1ActivityStreamSample(t: $0, d: 0, alt: nil, hr: 130, watts: nil, cadence: nil, speed: nil) }
    let laid = SwimReadout.samples(recording, lengths: lengths)
    #expect(laid.map(\.hr) == [130, 130, 130])
    #expect(ActivityChartMetric.swimPace.value(for: laid[0]) == 100) // 50 m in 50 s
    #expect(laid[0].swolf == 70)
    #expect(laid[1].speed == nil && laid[1].swolf == nil) // at the wall
    #expect(laid[2].speed == nil) // a mis-cut length is no pace
    #expect(ActivityChartMetric.available(in: laid, sport: .swim) == [.heartRate, .swimPace, .swolf])
    #expect(SwimReadout.samples([], lengths: lengths).count == 19) // every 5 s over 92 s
}
