import Foundation
import Testing
@testable import Sharpit

private let proposal = V1TodayMorningProposal(
    decisionId: "d1",
    sessionId: "s1",
    direction: .down,
    changeSummary: "Seuil 40 min → Endurance 35 min",
    why: "Nuit courte et VFC sous ta plage",
    from: .init(intensityLabel: "Seuil", durationMin: 40, description: "3×10 min au seuil"),
    to: .init(intensityLabel: "Endurance", durationMin: 35, description: nil)
)

/// Serves the fixture day, with the proposal until the athlete answered it.
@MainActor
private final class ProposalDay: TodayServing, MorningProposalServing {
    private var pending = true
    private(set) var answers: [(decisionId: String, accept: Bool)] = []
    let refusal: SharpitAPIError?

    init(refusal: SharpitAPIError? = nil) { self.refusal = refusal }

    func today(trainingDayId: String, token: String) async throws -> V1TodayResponse {
        var day = try await FixtureTodayClient().today(trainingDayId: trainingDayId, token: token)
        day.morningProposal = pending ? proposal : nil
        return day
    }

    func respondToMorningProposal(decisionId: String, accept: Bool, token _: String) async throws {
        if let refusal { throw refusal }
        answers.append((decisionId, accept))
        pending = false
    }

    func answerCount() -> Int { answers.count }
    func lastAnswer() -> (decisionId: String, accept: Bool)? { answers.last }
}

@MainActor
private func loadedProposal(_ store: TodayStore) -> V1TodayMorningProposal? {
    guard case .loaded(let fold) = store.phase else { return nil }
    return fold.morningProposal
}

@Test func theProposalDecodesFromTheTodayContract() throws {
    let json = """
    { "decisionId": "d1", "sessionId": "s1", "direction": "DOWN",
      "changeSummary": "Seuil → Endurance", "why": "Nuit courte",
      "from": { "intensityLabel": "Seuil", "durationMin": 40, "description": null },
      "to": { "intensityLabel": "Endurance", "durationMin": 35, "description": "Footing" } }
    """
    let decoded = try JSONDecoder().decode(V1TodayMorningProposal.self, from: Data(json.utf8))
    #expect(decoded.direction == .down)
    #expect(decoded.to.durationMin == 35)
}

@MainActor
@Test func acceptingTheProposalSendsItAndReadsTheDayAgain() async {
    let day = ProposalDay()
    let store = TodayStore(client: day, proposals: day, tokenProvider: { "t" })
    await store.load(resetToLoading: true)
    #expect(loadedProposal(store) == proposal)

    let changed = await store.respondToMorningProposal(accept: true)

    #expect(changed)
    #expect(day.lastAnswer()?.decisionId == "d1")
    #expect(day.lastAnswer()?.accept == true)
    #expect(loadedProposal(store) == nil)
}

@MainActor
@Test func keepingThePlanChangesNothing() async {
    let day = ProposalDay()
    let store = TodayStore(client: day, proposals: day, tokenProvider: { "t" })
    await store.load(resetToLoading: true)

    let changed = await store.respondToMorningProposal(accept: false)

    #expect(!changed)
    #expect(day.lastAnswer()?.accept == false)
    #expect(loadedProposal(store) == nil)
}

@MainActor
@Test func aRefusedAnswerPutsTheProposalBackAndSaysWhy() async {
    let day = ProposalDay(refusal: .message("Cette proposition n’est plus en attente"))
    let store = TodayStore(client: day, proposals: day, tokenProvider: { "t" })
    await store.load(resetToLoading: true)

    let changed = await store.respondToMorningProposal(accept: true)

    #expect(!changed)
    #expect(loadedProposal(store) == proposal)
    #expect(SharpitWriteFailures.shared.latest?.message == "Cette proposition n’est plus en attente")
}

@Test func aProposalReadFromTheNightAloneSaysTheCheckInIsToDo() throws {
    let json = """
    { "checkInDone": false, "decisionId": "d1", "sessionId": "s1", "direction": "DOWN",
      "changeSummary": "Endurance → Récupération", "why": "RECOVER",
      "from": { "intensityLabel": "Endurance", "durationMin": 60, "description": null },
      "to": { "intensityLabel": "Récupération", "durationMin": 45, "description": null } }
    """
    let decoded = try JSONDecoder().decode(V1TodayMorningProposal.self, from: Data(json.utf8))
    #expect(decoded.checkInDone == false)
    #expect(proposal.checkInDone == nil)
}

@Test @MainActor func thePlanHorizonCardSaysHowManySessionsAndFromWhen() {
    #expect(PlanHorizonReadout.title(V1TodayPlanHorizon(startDate: "2026-10-27", sessionCount: 4)).hasPrefix("4 séances dès mardi 27"))
    #expect(PlanHorizonReadout.title(V1TodayPlanHorizon(startDate: "bad", sessionCount: 1)) == "1 séance")
}

private func step(_ minutes: Double, _ cost: Double, _ isWork: Bool = false) -> V1SessionShapes.Step {
    .init(seconds: minutes * 60, cost: cost, isWork: isWork)
}

@Test func theFiguresOutOfRangeComeFirstAndAreCounted() {
    let signal = { (label: String, status: V1BodySignal.Status) in V1BodySignal(label: label, value: "", reference: "", status: status) }
    let signals = [signal("a", .good), signal("b", .low), signal("c", .good)]
    #expect(BodySignalReadout.ordered(signals).map(\.label) == ["b", "a", "c"])
    #expect(BodySignalReadout.summary(signals) == "1 sur 3 hors de tes repères.")
    #expect(BodySignalReadout.summary([signals[0]]) == "Tout est dans tes repères.")
}

@Test func anOpenRangeIsShadedToTheFurthestMeasure() {
    var sleep = V1BodySignal(label: "Sommeil", value: "", reference: "", status: .good, key: "SLEEP")
    #expect(BodySignalReadout.band(sleep) == nil)
    sleep.days = [.init(day: "2026-12-16", value: 420), .init(day: "2026-12-17", value: 480)]
    sleep.low = 360
    #expect(BodySignalReadout.band(sleep) == 360...480)
    sleep.low = nil
    sleep.high = 400
    #expect(BodySignalReadout.band(sleep) == 400...400)
    #expect(BodySignalReadout.points(sleep)?.count == 2)
}

@Test func aProposalCarriesItsDrawingAndItsNights() throws {
    let decoded = try JSONDecoder().decode(V1TodayMorningProposal.self, from: Data("""
    { "decisionId": "d1", "sessionId": "s1", "sessionType": "BIKE", "direction": "UP",
      "changeSummary": "3 × 8 min tempo · charge 45 → 53", "why": "w", "from": {}, "to": {},
      "shapes": { "from": [{ "seconds": 4500, "cost": 0.42, "isWork": false }],
                  "to": [{ "seconds": 480, "cost": 0.69, "isWork": true }] },
      "evidence": [{ "key": "SLEEP", "label": "Sommeil", "value": "7 h 00", "reference": "6 h au moins",
                     "status": "GOOD", "days": [{ "day": "2026-12-17", "value": 420 }], "low": 360 }] }
    """.utf8))
    #expect(decoded.shapes?.to.first?.isWork == true)
    #expect(decoded.evidence?.first?.days?.first?.value == 420)
    #expect(decoded.evidence?.first?.high == nil)
}

#if DEBUG
/// The coach and Jour answer the same proposal: once answered from one, it waits in neither.
@Test @MainActor func aProposalAnsweredIsKeptForTheDayAndAskedNoMore() async {
    let store = SteelDemo.dayStore(.proposal)
    await store.load()
    let decision = store.offer?.decisionId
    #expect(decision != nil)
    #expect(store.isOfferNew)
    store.offerSeen()
    #expect(!store.isOfferNew)
    _ = await store.answerOffer(accept: true, name: "Tempo")
    #expect(store.offer == nil)
    #expect(store.offerAnswer?.decisionId == decision)
    #expect(store.offerAnswer?.isAccepted == true)
    #expect(SteelOfferAnswer.kept(on: TrainingDayId.today())?.decisionId == decision)
    #expect(SteelOfferAnswer.kept(on: "2000-01-01") == nil)
    UserDefaults.standard.removeObject(forKey: SteelOfferAnswer.key)
}
#endif

/// What waits for an answer is what the coach opens on; answered, it says what was decided.
@Test @MainActor func theCoachOpensOnTheProposal() {
    var facts = SteelCoachFacts(hour: 8, session: .init(id: "s", name: "Tempo", hour: 18), instruction: "Reste facile.")
    #expect(SteelCoachReading.opening(facts).why == "Reste facile.")
    facts.offer = .init(isEasier: true, why: "Ta nuit a été courte.")
    #expect(SteelCoachReading.opening(facts).why == "Ta nuit a été courte.")
    #expect(SteelCoachReading.opening(facts).question == nil)
    facts.offer = nil
    let answer = SteelOfferAnswer(day: "2026-12-29", decisionId: "d", sessionId: "s", name: "Tempo", isAccepted: true, isEasier: true, minutes: 30)
    facts.answer = answer
    #expect(SteelCoachReading.opening(facts).context?.target == .plannedSession(sessionId: "s"))
    var refused = answer
    refused.isAccepted = false
    #expect(SteelOfferSettled.said(answer) != SteelOfferSettled.said(refused))
}
