import Foundation
import Testing
@testable import Sharpit

/// `projectV1Adaptation`'s output for a loaded day, as `adaptation.test.ts` builds it.
let adaptationJSON = """
{
  "apiVersion": 1, "trainingDayId": "2026-10-04", "empty": null,
  "index": 64, "status": { "label": "Consolidation", "tone": "good" },
  "trendLabel": "En progression",
  "verdict": { "key": "CONSOLIDATE", "label": "Consolider", "tone": "good" },
  "loadMultiplier": 1,
  "rationale": ["La VFC suit la charge"],
  "keyEvidence": ["Allure en hausse à FC égale"],
  "limitingFactor": "Qualité de récupération",
  "plateauRisk": false, "overreachingWithoutAdaptation": true,
  "dimensions": [
    { "key": "loadProgression", "label": "Progression de charge", "description": "La charge évolue-t-elle ?", "available": true, "score": 70, "isLimiting": false },
    { "key": "recoveryQuality", "label": "Qualité de récupération", "description": "La récupération soutient-elle ?", "available": true, "score": 41, "isLimiting": true },
    { "key": "neuromuscularEfficiency", "label": "Efficacité neuromusculaire", "description": "Dérive FC", "available": false, "score": null, "isLimiting": false }
  ],
  "historyLength": 42, "confidencePct": 61
}
"""

private func decodedAdaptation(_ json: String = adaptationJSON) throws -> V1AdaptationResponse {
    try JSONDecoder().decode(V1AdaptationResponse.self, from: Data(json.utf8))
}

@Test func adaptationDecodesTheV1Contract() throws {
    let adaptation = try decodedAdaptation()
    #expect(adaptation.index == 64)
    #expect(adaptation.status.tone == .good)
    #expect(adaptation.verdict.key == "CONSOLIDATE")
    #expect(adaptation.overreachingWithoutAdaptation)
    #expect(adaptation.dimensions.first { $0.isLimiting }?.key == "recoveryQuality")
    #expect(adaptation.dimensions[2].score == nil)
    #expect(adaptation.historyLength == 42)
}

private struct StubAdaptation: AdaptationServing {
    let payload: V1AdaptationResponse
    func adaptation(trainingDayId: String, token: String) async throws -> V1AdaptationResponse { payload }
}
