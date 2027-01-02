#if DEBUG
import Foundation

/// One athlete's worth of sample answers, for looking at a screen in the simulator without an
/// account or a server (`-SharpitScreenDemo …`). Debug builds only. The payloads are the ones the
/// unit tests decode, extended where a page needs more rows; every write is accepted and dropped.
nonisolated enum DemoDataset {
    static let bloodTests = #"""
    { "bloodTests": [
      { "id": "t4", "sampledAt": "2026-11-12T08:00:00.000Z", "results": [
        { "markerKey": "ferritin", "value": 28, "unit": "µg/L", "refLow": 30, "refHigh": 300, "status": "low" },
        { "markerKey": "vitamin_d", "value": 18, "unit": "ng/mL", "refLow": 30, "refHigh": 60, "status": "low" },
        { "markerKey": "hemoglobin", "value": 14.8, "unit": "g/dL", "refLow": 13, "refHigh": 17, "status": "normal" },
        { "markerKey": "crp", "value": 0.6, "unit": "mg/L", "refLow": null, "refHigh": 5, "status": "normal" },
        { "markerKey": "tsh", "value": 2.1, "unit": "mUI/L", "refLow": 0.4, "refHigh": 4, "status": "normal" } ] },
      { "id": "t3", "sampledAt": "2026-06-03T08:00:00.000Z", "results": [
        { "markerKey": "ferritin", "value": 41, "unit": "µg/L", "refLow": 30, "refHigh": 300, "status": "normal" },
        { "markerKey": "vitamin_d", "value": 34, "unit": "ng/mL", "refLow": 30, "refHigh": 60, "status": "normal" },
        { "markerKey": "hemoglobin", "value": 15.1, "unit": "g/dL", "refLow": 13, "refHigh": 17, "status": "normal" } ] },
      { "id": "t2", "sampledAt": "2026-01-14T08:00:00.000Z", "results": [
        { "markerKey": "ferritin", "value": 54, "unit": "µg/L", "refLow": 30, "refHigh": 300, "status": "normal" },
        { "markerKey": "vitamin_d", "value": 22, "unit": "ng/mL", "refLow": 30, "refHigh": 60, "status": "low" } ] },
      { "id": "t1", "sampledAt": "2025-09-02T08:00:00.000Z", "results": [
        { "markerKey": "ferritin", "value": 62, "unit": "µg/L", "refLow": 30, "refHigh": 300, "status": "normal" } ] } ] }
    """#

    /// The web's `nutrition-day.json`: a card the server laid itself, as a `data-card` part.
    static let coachNutritionDay = #"""
{"type": "data-card", "id": "card", "data": {"schemaVersion": 1, "card": {"kind": "nutritionDay", "trainingDayId": "2026-12-20", "calories": {"consumed": 1480, "goal": 2350}, "protein": {"consumed": 92, "goal": 140}, "carbohydrates": {"consumed": 160, "goal": 290}, "fat": {"consumed": 48, "goal": null}}, "markdown": "## Nutrition du 2026-12-20"}}
"""#

    /// The web's `training-load.json`: a card the server laid itself, as a `data-card` part.
    static let coachTrainingLoad = #"""
{"type": "data-card", "id": "card", "data": {"schemaVersion": 1, "card": {"kind": "trainingLoad", "trainingDayId": "2026-12-20", "fitness": 62, "fatigue": 71, "form": -9, "formSeries": [4, 2, -1, -5, -8, -3, 1, 5, 7, 3, -2, -6, -9], "calibrating": false}, "markdown": "## Charge au 2026-12-20"}}
"""#

    /// The web's `week-ahead.json`: a card the server laid itself, as a `data-card` part.
    static let coachWeekAhead = #"""
{"type": "data-card", "id": "card", "data": {"schemaVersion": 1, "card": {"kind": "weekAhead", "days": [{"trainingDayId": "2026-12-20", "sessions": [{"title": "Footing endurance", "type": "RUN", "durationMin": 45, "intensity": "ENDURANCE", "completed": true}]}, {"trainingDayId": "2026-12-21", "sessions": [{"title": "Vélo tempo 3 × 10 min", "type": "BIKE", "durationMin": 75, "intensity": "TEMPO", "completed": false}, {"title": "Renfort & mobilité", "type": "STRENGTH", "durationMin": 30, "intensity": null, "completed": false}]}, {"trainingDayId": "2026-12-22", "sessions": []}, {"trainingDayId": "2026-12-23", "sessions": [{"title": "Natation technique", "type": "SWIM", "durationMin": 50, "intensity": "ENDURANCE", "completed": false}]}, {"trainingDayId": "2026-12-24", "sessions": []}, {"trainingDayId": "2026-12-25", "sessions": []}, {"trainingDayId": "2026-12-26", "sessions": [{"title": "Sortie longue", "type": "RUN", "durationMin": null, "intensity": "ENDURANCE", "completed": false}]}]}, "markdown": "## Les 7 prochains jours"}}
"""#

    static let coachDayScores = #"""
{
  "type": "tool-explainDayScores",
  "state": "output-available",
  "input": {},
  "output": {
    "ok": true,
    "markdown": "## Scores du 2026-10-27",
    "schemaVersion": 1,
    "card": {
      "kind": "dayScores",
      "trainingDayId": "2026-10-27",
      "energyBank": { "value": 71, "typicalBaseline": 64 },
      "stress": 38,
      "targetBand": { "low": 8, "high": 12, "status": "within" },
      "readiness": 66
    }
  }
}
"""#

    static let coachSleepVsReadiness = #"""
{
  "type": "tool-compareSleepVsReadiness",
  "state": "output-available",
  "input": { "windowDays": 7 },
  "output": {
    "ok": true,
    "markdown": "## Sommeil vs forme (7 j)",
    "schemaVersion": 1,
    "card": {
      "kind": "sleepVsReadiness",
      "windowDays": 7,
      "points": [
        { "trainingDayId": "2026-10-26", "sleepMinutes": 410, "readiness": 62 },
        { "trainingDayId": "2026-10-27", "sleepMinutes": null, "readiness": 55 }
      ]
    }
  }
}
"""#
}

struct DemoBloodTests: BloodTestServing {
    private struct Body: Decodable { let bloodTests: [V1BloodTest] }

    func bloodTests(token: String) async throws -> [V1BloodTest] {
        try JSONDecoder().decode(Body.self, from: Data(DemoDataset.bloodTests.utf8)).bloodTests
    }

    func deleteBloodTest(id: String, token: String) async throws {}
}

#endif
