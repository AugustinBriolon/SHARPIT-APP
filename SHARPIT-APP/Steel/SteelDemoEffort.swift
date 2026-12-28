#if DEBUG
import Foundation

enum SteelDemoEffort {
    /// A building day inside its advised zone, the week's bars behind it.
    static let effort: V1EffortResponse? = try? JSONDecoder().decode(V1EffortResponse.self, from: Data(#"""
    { "apiVersion": 1, "trainingDayId": "2026-11-13", "empty": null,
      "strain": { "score": 14.2, "label": "Charge soutenue", "subtitle": "Une journée qui construit. Le dernier bloc de tempo t'a coûté plus que prévu.", "tone": "good" },
      "verdict": { "key": "MAINTAIN", "label": "Maintenir", "tone": "good" },
      "fatigueTypeLabel": null, "trainingCapacity": "FULL", "rationale": ["Charge aiguë proche de ta charge de fond."],
      "keyEvidence": [], "consecutiveDays": 2, "estimatedDaysToFresh": 1,
      "load": { "daily": 96, "weekly": 438, "acwr": 1.09, "chronicWeeklyAvg": 402, "tsb": -6, "avgWeeklyTss": 390 },
      "dimensions": [], "dominantDimension": null, "limitingFactor": null, "overreaching": null,
      "composition": { "available": false, "dominantKey": null, "contributors": [], "signals": { "steps": 9200, "stress": 28, "bodyBattery": 61 } },
      "pmc": [], "weeklyTss": [], "confidencePct": 82, "completenessLabel": "\#(String(localized: "Complètes"))",
      "targetBand": { "algorithmVersion": "demo", "low": 11, "high": 15, "status": "within" },
      "strainPerformance": { "withinCount": 3, "dayCount": 4, "withinPct": 75, "history": [
        { "date": "2026-11-09", "strain": 6.1, "low": 5, "high": 9, "status": "within" },
        { "date": "2026-11-10", "strain": 13.4, "low": 11, "high": 15, "status": "within" },
        { "date": "2026-11-11", "strain": 0.8, "low": 0, "high": 4, "status": "within" },
        { "date": "2026-11-12", "strain": 10.5, "low": 5, "high": 9, "status": "above" },
        { "date": "2026-11-13", "strain": null, "low": 8, "high": 12, "status": null },
        { "date": "2026-11-14", "strain": null, "low": 12, "high": 16, "status": null },
        { "date": "2026-11-15", "strain": null, "low": 7, "high": 11, "status": null } ] } }
    """#.utf8))}
#endif
