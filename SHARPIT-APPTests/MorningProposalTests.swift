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

@Test func eachSideReadsAsIntensityAndDuration() {
    #expect(MorningProposalReadout.headline(proposal.from) == "Seuil · 40 min")
    #expect(MorningProposalReadout.headline(.init(intensityLabel: nil, durationMin: nil, description: nil)) == "Séance")
}

@Test func aNarrowColumnBreaksTheHeadlineBetweenIntensityAndDuration() {
    #expect(MorningProposalReadout.headlineParts(proposal.from) == ["Seuil", "40 min"])
    #expect(MorningProposalReadout.headlineParts(.init(intensityLabel: nil, durationMin: 30, description: nil)) == ["30 min"])
    #expect(MorningProposalReadout.headlineParts(.init(intensityLabel: nil, durationMin: nil, description: nil)) == ["Séance"])
    #expect(MorningProposalReadout.change(
        from: .init(intensityLabel: "Endurance", durationMin: 75, description: nil),
        to: .init(intensityLabel: "Récupération", durationMin: 55, description: nil)
    ) == "Endurance 75 min → Récupération 55 min")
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
    let subtitle = PlanHorizonReadout.subtitle(V1TodayPlanHorizon(startDate: "2026-10-27", sessionCount: 4))
    #expect(subtitle.hasPrefix("4 séances dès mardi 27"))
    #expect(subtitle.hasSuffix("Garde celles qui te vont"))
    #expect(PlanHorizonReadout.subtitle(V1TodayPlanHorizon(startDate: "bad", sessionCount: 1)) == "1 séance. Garde celles qui te vont")
}


@Test func theProposalNamesTheBlocksAndCarriesItsProof() throws {
    let json = """
    { "decisionId": "d1", "sessionId": "s1", "direction": "UP",
      "changeSummary": "3 × 8 min tempo · charge 45 → 53", "why": "Dans ta plage",
      "from": { "intensityLabel": "Endurance", "durationMin": 75, "description": null },
      "to": { "intensityLabel": "Tempo", "durationMin": 75, "description": null },
      "changes": [{ "label": "Blocs", "from": "Aucun", "to": "3 × 8 min tempo" }],
      "evidence": [{ "key": "HRV_TREND", "label": "VFC sur 7 jours", "value": "70 ms",
                     "reference": "67 à 73 ms", "status": "GOOD" }] }
    """
    let decoded = try JSONDecoder().decode(V1TodayMorningProposal.self, from: Data(json.utf8))
    #expect(MorningProposalReadout.title(decoded) == "3 × 8 min tempo")
    #expect(decoded.evidence?.first?.status == .good)
    #expect(MorningProposalReadout.title(proposal) == "Seuil 40 min → Endurance 35 min")
}

@Test func anAcceptedChangeReadsTheServersRowsElseItsOwnFigures() throws {
    let side = #"{ "intensity": "ENDURANCE", "durationMin": 75, "load": 45, "description": null }"#
    let base = #""at": "2026-12-14T07:40:00.000Z", "direction": "UP", "summary": "s", "why": "w", "from": \#(side), "to": \#(side)"#
    let old = try JSONDecoder().decode(V1PlannedSessionChange.self, from: Data("{ \(base) }".utf8))
    let new = try JSONDecoder().decode(
        V1PlannedSessionChange.self,
        from: Data("{ \(base), \"changes\": [{ \"label\": \"Blocs\", \"from\": \"Aucun\", \"to\": \"3 × 8 min\" }] }".utf8)
    )
    #expect(SessionChangeReadout.rows(old).count == 3)
    #expect(SessionChangeReadout.rows(new) == [V1SessionChangeRow(label: "Blocs", from: "Aucun", to: "3 × 8 min")])
}
