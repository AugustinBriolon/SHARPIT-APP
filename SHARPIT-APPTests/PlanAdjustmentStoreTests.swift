import Foundation
import Testing
@testable import Sharpit

@MainActor
private final class AdjustmentClient: PlanAdjustmentServing {
    var result = V1AdaptPlanResult(summary: "Semaine allégée", changes: [
        V1AdaptChange(action: .modify, sessionId: "s1", title: "Seuil", reason: "Fatigue."),
        V1AdaptChange(action: .remove, sessionId: "s2", title: "VMA", reason: "Trop tôt."),
    ])
    var fails = false
    var proOnly = false
    var applyFails = false
    private(set) var applied: [[V1AdaptChange]] = []
    private(set) var focus: String?
    private(set) var answers: [[V1AdaptAnswer]] = []
    /// Asked first when set; the server never asks once answers come back.
    var questions: [CoachQuestions.Item]?

    func adaptPlan(days _: Int, focus: String?, answers: [V1AdaptAnswer], token _: String, onReasoning _: @escaping @Sendable (String) -> Void) async throws -> V1AdaptPlanResult {
        self.focus = focus
        self.answers.append(answers)
        if let questions, answers.isEmpty {
            return V1AdaptPlanResult(summary: "Il me faut ton temps.", changes: [], questions: questions)
        }
        if proOnly { throw SharpitAPIError.proRequired }
        if fails { throw CoachPlanError.custom("Le coach n'a pas pu terminer.") }
        return result
    }

    func applyAdjustments(_ changes: [V1AdaptChange], token _: String) async throws {
        if applyFails { throw SharpitAPIError.server }
        applied.append(changes)
    }
}

@MainActor
@Test func theCoachProposesAndEveryChangeStartsKept() async {
    let client = AdjustmentClient()
    let store = PlanAdjustmentStore(client: client, tokenProvider: { "t" })
    store.focus = "  grosse fatigue  "

    await store.start()

    #expect(client.focus == "grosse fatigue")
    #expect(store.phase == .ready(client.result, selected: [0, 1]))
}

@MainActor
@Test func onlyTheKeptChangesAreApplied() async {
    let client = AdjustmentClient()
    let store = PlanAdjustmentStore(client: client, tokenProvider: { "t" })
    await store.start()

    store.toggle(1)
    let applied = await store.apply()

    #expect(applied == 1)
    #expect(client.applied.first?.map(\.sessionId) == ["s1"])
    #expect(store.phase == .idle)
}

@MainActor
@Test func aFailedApplyKeepsTheChangesOnScreen() async {
    let client = AdjustmentClient()
    client.applyFails = true
    let store = PlanAdjustmentStore(client: client, tokenProvider: { "t" })
    await store.start()

    #expect(await store.apply() == nil)
    #expect(store.applyError != nil)
    guard case .ready = store.phase else {
        Issue.record("The changes should stay on screen")
        return
    }
}

@MainActor
@Test func aFailedAnalysisSaysWhy() async {
    let client = AdjustmentClient()
    client.fails = true
    let store = PlanAdjustmentStore(client: client, tokenProvider: { "t" })

    await store.start()

    #expect(store.phase == .failed("Le coach n'a pas pu terminer."))
}

/// A change goes back as the server sent it, so the coach's steps are applied with it.
@Test func aChangeIsAppliedWithTheStepsTheCoachWrote() throws {
    let json = Data(#"""
    { "action": "ADD", "sessionId": null, "date": "2026-10-01", "type": "RUN", "intensity": "RECOVERY",
      "title": "Footing", "description": null, "durationMin": 30, "load": 20, "reason": "Relancer.",
      "decisionId": "d1",
      "endurancePrescription": { "blocks": [ { "steps": [ { "kind": "interval", "minutes": 30 } ] } ] } }
    """#.utf8)

    let change = try JSONDecoder().decode(V1AdaptChange.self, from: json)

    #expect(change.applyBody["endurancePrescription"]?["blocks"] != nil)
    #expect(change.applyBody["decisionId"]?.string == "d1")
}

/// SHARPIT ADR-097: the coach's re-plan is Pro, so a refusal is the teaser, not an error line.
@MainActor
@Test func aFreeAthleteIsOfferedProInsteadOfAnError() async {
    let client = AdjustmentClient()
    client.proOnly = true
    let store = PlanAdjustmentStore(client: client, tokenProvider: { "t" })

    await store.start()

    #expect(store.needsPro)
    #expect(store.phase == .idle)
}

/// « Je suis fatigué » that failed used to leave the week on a sentence with nothing to touch.
@MainActor
@Test func aFailedWeekOfferCanBeAskedAgainOrLeft() async throws {
    let client = AdjustmentClient()
    client.fails = true
    let offer = SteelWeekOffer(adjustment: PlanAdjustmentStore(client: client, tokenProvider: { "t" }))

    offer.ask(.tired)
    #expect(offer.isReading || offer.adjustment.phase == .idle)
    try await settled(offer) { offer.isStuck }
    #expect(offer.ask == .again)
    #expect(offer.word != nil)

    client.fails = false
    offer.askAgain()
    try await settled(offer) { offer.isWaiting }
    #expect(client.answers.count == 2)
    #expect(client.focus == SteelWeekOffer.Reason.tired.focus)
    #expect(offer.ask == nil)

    client.fails = true
    offer.askAgain()
    try await settled(offer) { offer.isStuck }
    offer.cancel()
    #expect(offer.lead == nil, "the week asks its own question again")
}

@MainActor
@Test func aWeekOfferRefusedForProLeadsToProThenAnswers() async throws {
    let client = AdjustmentClient()
    client.proOnly = true
    let offer = SteelWeekOffer(adjustment: PlanAdjustmentStore(client: client, tokenProvider: { "t" }))

    offer.ask(.short)
    try await settled(offer) { offer.isStuck }
    #expect(offer.ask == .pro)

    client.proOnly = false
    offer.askAgain()
    try await settled(offer) { offer.isWaiting }
    #expect(!offer.isStuck, "Pro taken since is not refused from memory")
}

@MainActor
private func settled(_: SteelWeekOffer, until isDone: () -> Bool) async throws {
    for _ in 0..<500 where !isDone() { try await Task.sleep(for: .milliseconds(10)) }
    try #require(isDone())
}

private let timeQuestion = CoachQuestions.Item(question: "Combien de temps as-tu cette semaine ?", choices: ["Moins de 4 h", "4 à 6 h"])
private let dayQuestion = CoachQuestions.Item(question: "Un jour est-il pris ?", choices: ["Aucun", "Jeudi"])

/// The coach asks first; once both answers are picked it is asked again with them, and proposes.
@MainActor
@Test func theCoachsQuestionsAreAnsweredThenItProposes() async {
    let client = AdjustmentClient()
    client.questions = [timeQuestion, dayQuestion]
    let store = PlanAdjustmentStore(client: client, tokenProvider: { "t" })

    await store.start()
    guard case .asking(let asked) = store.phase else {
        Issue.record("expected the questions, got \(store.phase)")
        return
    }
    #expect(asked.questions == [timeQuestion, dayQuestion])

    await store.answer([0: "Moins de 4 h"])
    #expect(client.answers.count == 1, "one answer of two asks nothing yet")

    await store.answer([0: "Moins de 4 h", 1: "Jeudi"])
    #expect(client.answers.last == [
        V1AdaptAnswer(question: timeQuestion.question, answer: "Moins de 4 h"),
        V1AdaptAnswer(question: dayQuestion.question, answer: "Jeudi"),
    ])
    #expect(store.phase == .ready(client.result, selected: [0, 1]))
}

@MainActor
@Test func skippingTheQuestionsStillGetsAProposal() async {
    let client = AdjustmentClient()
    client.questions = [timeQuestion]
    let store = PlanAdjustmentStore(client: client, tokenProvider: { "t" })

    await store.start()
    await store.skipQuestions()

    #expect(client.answers.last?.map(\.answer) == ["Je préfère ne pas répondre"])
    #expect(store.phase == .ready(client.result, selected: [0, 1]))
}

@MainActor
@Test func startingOverForgetsTheAnswers() async {
    let client = AdjustmentClient()
    client.questions = [timeQuestion]
    let store = PlanAdjustmentStore(client: client, tokenProvider: { "t" })
    await store.start()
    await store.answer([0: "4 à 6 h"])

    store.reset()
    await store.start()

    #expect(client.answers.last == [])
    if case .asking = store.phase {} else { Issue.record("expected the questions again") }
}

@Test func anAdjustmentWithQuestionsDecodes() throws {
    let json = #"{"summary":"Il me faut ton temps.","changes":[],"gate":{"sessions":[],"planLevelFindings":[]},"questions":[{"question":"Combien de temps ?","choices":["Peu","Beaucoup"]}]}"#
    let result = try JSONDecoder().decode(V1AdaptPlanResult.self, from: Data(json.utf8))
    #expect(result.questions?.first?.choices == ["Peu", "Beaucoup"])
    let without = try JSONDecoder().decode(V1AdaptPlanResult.self, from: Data(#"{"summary":"Ok","changes":[]}"#.utf8))
    #expect(without.questions == nil)
}
