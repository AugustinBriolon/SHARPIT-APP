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
