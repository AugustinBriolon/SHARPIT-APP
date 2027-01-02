import Foundation
import Testing
@testable import Sharpit

let recoveryJSON = """
{
  "apiVersion": 1, "trainingDayId": "2026-09-21", "empty": null,
  "readinessScore": 71, "signal": { "label": "Bonne", "tone": "good" },
  "isCalibrating": false, "limiter": "Qualité du sommeil", "estimatedRecoveryDays": 1,
  "intensity": "Modérée", "rationale": ["VFC dans ta norme", "Sommeil sous la cible"],
  "dimensions": [
    { "key": "autonomic", "score": 78, "status": "NORMAL" },
    { "key": "sleep", "score": 52.5, "status": "INSUFFICIENT" },
    { "key": "loadContext", "score": 70, "status": "OPTIMAL" }
  ],
  "pillars": [
    { "key": "autonomic", "label": "Équilibre normal", "tone": "good" },
    { "key": "wellness", "label": "Bien-être faible", "tone": "caution" },
    { "key": "load", "label": "Charge optimale", "tone": "strong" }
  ],
  "dissonanceDetected": false,
  "today": { "hrv": 58, "restingHr": 49, "bodyBattery": 72, "hrvBaselineLow": 55, "hrvBaselineHigh": 70 },
  "history": [
    { "date": "2026-09-19", "hrv": 64, "restingHr": 47 },
    { "date": "2026-09-20", "hrv": 61, "restingHr": 48 },
    { "date": "2026-09-21", "hrv": 58, "restingHr": 49 }
  ],
  "alerts": [{ "key": "overreaching", "label": "Risque modéré", "tone": "caution" }],
  "keyEvidence": ["Sommeil sous la cible deux nuits de suite"],
  "confidencePct": 68, "completenessLabel": "Partielles"
}
"""

private func decodedRecovery(_ json: String = recoveryJSON) throws -> V1RecoveryResponse {
    try JSONDecoder().decode(V1RecoveryResponse.self, from: Data(json.utf8))
}

@Test func recoveryDecodesTheV1Contract() throws {
    let recovery = try decodedRecovery()
    #expect(recovery.readinessScore == 71)
    #expect(recovery.signal.tone == .good)
    #expect(recovery.dimensions.map(\.key) == ["autonomic", "sleep", "loadContext"])
    #expect(recovery.alerts.first?.tone == .caution)
}

@Test func anUnknownSignalToneReadsAsNeutral() throws {
    let recovery = try decodedRecovery(recoveryJSON.replacingOccurrences(
        of: "\"label\": \"Bonne\", \"tone\": \"good\"",
        with: "\"label\": \"Bonne\", \"tone\": \"glow\""
    ))
    #expect(recovery.signal.tone == .neutral)
}

