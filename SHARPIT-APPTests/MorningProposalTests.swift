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
    private(set) var answers: [(decisionId: String, answer: MorningAnswer)] = []
    let refusal: SharpitAPIError?

    init(refusal: SharpitAPIError? = nil) { self.refusal = refusal }

    func today(trainingDayId: String, token: String) async throws -> V1TodayResponse {
        var day = try await FixtureTodayClient().today(trainingDayId: trainingDayId, token: token)
        day.morningProposal = pending ? proposal : nil
        day.morningAnswer = pending ? nil : answers.last.map { proposal.answered($0.answer) }
        return day
    }

    func answerMorningProposal(_ decisionId: String, _ answer: MorningAnswer, token _: String) async throws {
        if let refusal { throw refusal }
        answers.append((decisionId, answer))
        pending = answer == .undo
    }

    func answerCount() -> Int { answers.count }
    func lastAnswer() -> (decisionId: String, answer: MorningAnswer)? { answers.last }
}

@MainActor
private func loadedProposal(_ store: TodayStore) -> V1TodayMorningProposal? {
    guard case .loaded(let fold) = store.phase else { return nil }
    return fold.morningProposal
}

@MainActor
private func loadedFold(_ store: TodayStore) -> TodayFold? { if case .loaded(let fold) = store.phase { fold } else { nil } }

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

    let isTaken = await store.answerMorningProposal(.accept(minutes: nil))

    #expect(isTaken)
    #expect(day.lastAnswer()?.decisionId == "d1")
    #expect(day.lastAnswer()?.answer == .accept(minutes: nil))
    #expect(loadedProposal(store) == nil)
}

@MainActor
@Test func keepingThePlanChangesNothing() async {
    let day = ProposalDay()
    let store = TodayStore(client: day, proposals: day, tokenProvider: { "t" })
    await store.load(resetToLoading: true)

    let isTaken = await store.answerMorningProposal(.keep)

    #expect(isTaken)
    #expect(!loadedFold(store)!.morningAnswer!.isAccepted!)
    #expect(day.lastAnswer()?.answer == .keep)
    #expect(loadedProposal(store) == nil)
}

@MainActor
@Test func aRefusedAnswerPutsTheProposalBackAndSaysWhy() async {
    let day = ProposalDay(refusal: .message("Cette proposition n’est plus en attente"))
    let store = TodayStore(client: day, proposals: day, tokenProvider: { "t" })
    await store.load(resetToLoading: true)

    let isTaken = await store.answerMorningProposal(.accept(minutes: nil))

    #expect(!isTaken)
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

private let measured: V1TodayMorningProposal = {
    var measured = proposal
    measured.from.strain = 14
    measured.shapes = .init(from: [step(10, 0.3), step(22, 1, true), step(8, 0.3)], to: [step(10, 0.3), step(12, 1, true), step(8, 0.3)])
    measured.lengths = [30, 20, 25, 35].map { .init(durationMin: $0, strain: Double($0) / 3, steps: [step(Double($0), 0.4)]) }
    measured.advisedMin = 30
    measured.to.durationMin = 30
    return measured
}()

@Test func theFingerFindsTheClosestLengthAndThePlanIsTheLast() throws {
    let choice = try #require(SteelMorningChoice(measured))
    #expect(choice.options.map(\.minutes) == [20, 25, 30, 35, 40])
    #expect(choice.advised == 30)
    #expect(choice.option(near: 0).minutes == 20)
    #expect(choice.option(near: 32).minutes == 30)
    #expect(choice.option(near: 90).minutes == 40)
    #expect(choice.option(near: 40).strain == 14)
    #expect(choice.next(to: 40, isLonger: true) == 40)
    #expect(choice.next(to: 30, isLonger: false) == 25)
    // Nothing to drag: an older server, a strength session.
    #expect(SteelMorningChoice(proposal) == nil)
}

@Test func theEffortIsSaidAgainstTheZone() {
    #expect(SteelMorningChoice.word(for: 12, in: 11...15) == String(localized: "dans ta zone"))
    #expect(SteelMorningChoice.word(for: 16, in: 11...15) == String(localized: "au-dessus de ta zone"))
    #expect(SteelMorningChoice.word(for: 8, in: 11...15) == String(localized: "sous ta zone"))
}

@Test func anotherLengthIsDrawnAtOnceAndTakenBackWhole() {
    let shorter = measured.answered(.accept(minutes: 20))
    #expect(shorter.isAccepted == true)
    #expect(shorter.to.durationMin == 20)
    #expect(shorter.shapes?.to.count == 1)
    let back = shorter.answered(.undo)
    #expect(back.isAccepted == nil)
    #expect(back.to.durationMin == 30)
    #expect(measured.answered(.keep).isAccepted == false)
}

@MainActor
@Test func anAnswerIsGivenAgainOnWhatWasDecided() async {
    let day = ProposalDay()
    let store = TodayStore(client: day, proposals: day, tokenProvider: { "t" })
    await store.load(resetToLoading: true)
    await store.answerMorningProposal(.accept(minutes: nil))
    #expect(loadedFold(store)?.morningAnswer?.isAccepted == true)

    #expect(await store.answerMorningProposal(.undo))

    #expect(day.lastAnswer()?.answer == .undo)
    #expect(loadedProposal(store) != nil)
    #expect(loadedFold(store)?.morningAnswer == nil)
}

@Test func theCoachSetsTheCardWithItsLastAnswer() {
    func said(_ part: String) -> CoachMessage {
        CoachMessage(role: .assistant, text: "", parts: [try! JSONDecoder().decode(JSONValue.self, from: Data(part.utf8))])
    }
    let set = said(#"{"type":"tool-setMorningLength","state":"output-available","output":{"ok":true,"durationMin":35}}"#)
    #expect(SteelMorningChoice.suggested(in: [set]) == 35)
    #expect(SteelMorningChoice.suggested(in: [set, CoachMessage(role: .user, text: "Et demain ?")]) == nil)
    #expect(SteelMorningChoice.suggested(in: [said(#"{"type":"tool-setMorningLength","state":"output-available","output":{"ok":false,"error":"x"}}"#)]) == nil)
}

/// Jour asks once, only of the session it is about, and no more once its hour has come.
@Test func jourAsksUntilTheHourOfTheSession() {
    var session = SteelSession(id: "planned-s1", plannedId: "s1", sport: .run, name: "Tempo", minutes: 40, day: 0, hour: 18.5, state: .ahead, effort: 0.8)
    var facts = SteelDayFacts(sessions: [session], proposal: measured)
    #expect(SteelDayReading.sentence(for: facts, at: 8).action == .answerProposal)
    #expect(SteelDayReading.sentence(for: facts, at: 8).isAsked)
    #expect(SteelDayReading.sentence(for: facts, at: 18.6).action == .openSession("planned-s1"))

    (facts.proposal, facts.decided) = (nil, measured.answered(.accept(minutes: 25)))
    #expect(!SteelDayReading.sentence(for: facts, at: 8).canUndo)
    facts.hasJustDecided = true
    let said = SteelDayReading.sentence(for: facts, at: 8)
    #expect(said.canUndo)
    #expect(said.word == SteelWords.longDuration(25) + ".")

    // Answered, a cautious morning does not ask again: what was decided is said.
    (facts.hasJustDecided, facts.stance, facts.instruction) = (false, .easy, "Reste en endurance facile.")
    #expect(SteelDayReading.sentence(for: facts, at: 8).action == .openSession("planned-s1"))
    #expect(SteelDayReading.sentence(for: facts, at: 8).why == "Allégée avec ton coach")

    session.plannedId = "other"
    facts = SteelDayFacts(sessions: [session], proposal: measured)
    #expect(SteelDayReading.sentence(for: facts, at: 8).action != .answerProposal)
}

@Test func theLockScreenButtonsAnswerTheDecisionOfThePush() {
    #expect(MorningProposalNotification.answer(forAction: MorningProposalNotification.follow) == .accept(minutes: nil))
    #expect(MorningProposalNotification.answer(forAction: MorningProposalNotification.keep) == .keep)
    #expect(MorningProposalNotification.answer(forAction: "com.apple.UNNotificationDefaultActionIdentifier") == nil)
    let push: [AnyHashable: Any] = ["aps": ["category": "MORNING_PROPOSAL", "thread-id": "morning-verdict"], "decisionId": "d1", "openCoachBrief": true, "trainingDayId": "2026-12-29"]
    #expect(PushNotificationManager.destination(for: push) == .today(.decision))
    #expect(MorningProposalNotification.decision(from: push) == "d1")
    #expect(PushNotificationManager.destination(for: ["openCoachBrief": true, "trainingDayId": "2026-12-29"]) == .morningBrief(day: "2026-12-29"))
}

@MainActor
@Test func aLockScreenAnswerThatFailsIsSaid() async {
    let refused = ProposalDay(refusal: .server), taken = ProposalDay()
    #expect(await MorningProposalNotification.followUp(.keep, to: "d1", client: refused, token: { "t" }) != nil)
    #expect(await MorningProposalNotification.followUp(.keep, to: "d1", client: taken, token: { "t" }) == nil)
    #expect(taken.lastAnswer()?.decisionId == "d1")
}

#if DEBUG
/// The coach and Jour answer the same proposal: once answered from one, it waits in neither.
@Test @MainActor func aProposalAnsweredIsAskedNoMoreAndCanBeTakenBack() async {
    let store = SteelDemo.dayStore(.proposal)
    await store.load()
    let decision = store.offer?.decisionId
    #expect(decision != nil)
    #expect(store.isOfferNew)
    store.offerSeen()
    #expect(!store.isOfferNew)
    #expect(await store.settle(.accept(minutes: 25)))
    #expect(store.offer == nil)
    #expect(store.decided?.to.durationMin == 25)
    #expect(store.hasJustDecided)
    #expect(await store.settle(.undo))
    #expect(store.offer?.decisionId == decision)
    #expect(store.decided == nil)
    #expect(!store.hasJustDecided)
    UserDefaults.standard.removeObject(forKey: SteelDayStore.seenOfferKey)
}
#endif

/// Once the change is settled, the coach goes on to the session: a short night is not brought up again.
@Test @MainActor func theCoachMovesOnOnceItIsDecided() {
    var facts = SteelCoachFacts(hour: 8, nightMinutes: 380, nightTarget: 480, session: .init(id: "s", name: "Tempo", hour: 18), instruction: "Reste facile.")
    #expect(SteelCoachReading.opening(facts).why != "Reste facile.")
    facts.isDecided = true
    #expect(SteelCoachReading.opening(facts).why == "Reste facile.")
    var offer = SteelDayOffer(proposal: measured.answered(.accept(minutes: 25)), name: "Tempo")
    let accepted = offer.said
    offer.proposal = measured.answered(.keep)
    #expect(accepted != offer.said)
}

/// Why, before what: the day's recovery when that is what decided, with the one figure out of its range.
@Test func theReasonIsTheOneThatDecided() {
    var asked = measured
    asked.why = "Un signal est en retrait. La séance garde son intensité."
    asked.evidence = [
        V1BodySignal(label: "VFC", value: "63 ms", reference: "", status: .good, key: "HRV_NIGHT", low: 61),
        V1BodySignal(label: "FC au repos", value: "51 bpm", reference: "", status: .high, key: "RESTING_HR", high: 50),
    ]
    let cause = SteelMorningCause(asked, recovery: 64)
    #expect(cause.kind == .recovery)
    #expect(cause.title.contains("64"))
    #expect(cause.proof?.contains("51 bpm") == true && cause.proof?.contains("50 bpm") == true && cause.proof?.contains("63") == false)
    #expect(cause.answer == "La séance garde son intensité.")
    #expect(SteelMorningCause(asked, recovery: nil).title == String(localized: "Tu n’as pas tout récupéré."))

    asked.evidence = [V1BodySignal(label: "Sommeil", value: "5 h 10", reference: "", status: .low, key: "SLEEP")]
    #expect(SteelMorningCause(asked, recovery: 64).kind == .night)

    asked.why = "Déjà 26 min de course dans la journée. La sortie reste."
    #expect(SteelMorningCause(asked, recovery: 64).title == "Déjà 26 min de course dans la journée.")
}

@Test func whatALengthChangesIsReadFromTheServersSummary() {
    let work = SteelMorningChoice.Work(summary: "2 × 10 min tempo → 2 × 6 min tempo · 55 → 47 min · charge 43 → 34")
    #expect(work?.from == "2 × 10 min tempo" && work?.to == "2 × 6 min tempo")
    #expect(SteelMorningChoice.Work(summary: "3 × 8 min tempo · charge 45 → 53") == nil)
    #expect(SteelMorningChoice.Work(summary: nil) == nil)
}
