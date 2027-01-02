import Foundation
import SwiftData
import Testing
import SwiftUI
@testable import Sharpit

// MARK: - /api/v1/nutrition

private let nutritionJSON = """
{
  "apiVersion": 1,
  "trainingDayId": "2026-09-27",
  "connected": true,
  "empty": null,
  "day": {
    "calories": 2140.5, "protein": 128, "carbohydrates": 260, "fat": 71.2,
    "fiber": 31, "sugar": null, "complete": false,
    "goals": {
      "calories": { "consumed": 2140.5, "goal": 2400, "remaining": 259.5, "pct": 89 },
      "protein": { "consumed": 128, "goal": 140, "remaining": 12, "pct": 91 },
      "carbohydrates": { "consumed": 260, "goal": 300, "remaining": 40, "pct": 87 },
      "fat": { "consumed": 71.2, "goal": 80, "remaining": 8.8, "pct": 89 },
      "exerciseCalories": 450, "calorieBudget": 2850
    },
    "fuelDensity": { "proteinGPerKg": 1.8, "carbohydratesGPerKg": 3.7, "referenceWeightKg": 70.5 },
    "meals": [
      { "name": "breakfast", "label": "Petit-déjeuner", "calories": 520, "protein": 25, "carbs": 70, "fat": 14,
        "entries": [{ "name": "Flocons d’avoine", "calories": 300, "protein": 10, "carbs": 54, "fat": 6 }] }
    ]
  },
  "coachReading": {
    "state": "ready", "status": "PROVISIONAL", "refreshing": false, "generatedAt": "2026-09-27T12:00:00.000Z",
    "verdict": { "headline": "Carburant juste pour la séance de ce soir", "tone": "watch" },
    "findings": [{ "job": "fuel", "text": "Glucides sous l’objectif avant l’intensité." }],
    "action": { "text": "Ajoute une collation glucidique vers 17 h." },
    "flaggedEntries": [{ "meal": "breakfast", "entry": "Flocons d’avoine", "reason": "ultra_processed" }]
  },
  "diet": ["Végétarien"],
  "history": [
    { "date": "2026-09-26", "calories": null, "goalCalories": null },
    { "date": "2026-09-27", "calories": 2140.5, "goalCalories": 2400 }
  ]
}
"""

@Test func theNutritionDayDecodesWithItsReading() throws {
    let nutrition = try JSONDecoder().decode(V1NutritionResponse.self, from: Data(nutritionJSON.utf8))

    let day = try #require(nutrition.day)
    #expect(day.goals?.calories.remaining == 259.5)
    #expect(day.meals.first?.entries.first?.name == "Flocons d’avoine")
    #expect(nutrition.diet == ["Végétarien"])
    guard case .ready(let ready) = nutrition.coachReading else {
        Issue.record("expected a ready reading")
        return
    }
    #expect(ready.status == "PROVISIONAL")
    #expect(ready.verdict.tone == .watch)
}

@Test func anUnknownReadingShapeDoesNotCostTheDay() throws {
    let json = nutritionJSON.replacingOccurrences(of: "\"verdict\": {", with: "\"verdictV2\": {")
    let nutrition = try JSONDecoder().decode(V1NutritionResponse.self, from: Data(json.utf8))

    #expect(nutrition.day != nil)
    #expect(nutrition.coachReading == nil)
}

@Test func belowProTheReadingIsAnnouncedNotSent() throws {
    let json = """
    { "apiVersion": 1, "trainingDayId": "2026-09-27", "connected": true, "empty": null,
      "day": { "calories": 1200, "protein": 60, "carbohydrates": 150, "fat": 40, "fiber": null, "sugar": null,
               "complete": false, "goals": null, "fuelDensity": null, "meals": [] },
      "coachReading": { "state": "pro_required" }, "diet": [], "history": [] }
    """
    let nutrition = try JSONDecoder().decode(V1NutritionResponse.self, from: Data(json.utf8))
    #expect(nutrition.coachReading == V1NutritionCoachReading.proRequired)
    #expect(nutrition.day?.calories == 1200)
}

@Test func aPendingReadingDecodesByItsState() throws {
    let json = """
    { "apiVersion": 1, "trainingDayId": "2026-09-27", "connected": true, "empty": null, "day": null,
      "coachReading": { "state": "awaiting_day_end" }, "diet": [], "history": [] }
    """
    let nutrition = try JSONDecoder().decode(V1NutritionResponse.self, from: Data(json.utf8))
    #expect(nutrition.coachReading == .awaitingDayEnd)
}

// MARK: - Readout

@Test func findingsUseTheWebsLabels() {
    #expect(NutritionReadout.jobLabel("quality") == "Produits")
    #expect(NutritionReadout.jobLabel("weight") == "Objectif de poids")
    #expect(NutritionReadout.flagLabel("diet_conflict") == "Hors régime")
}

// MARK: - Résumé card

private struct StubNutrition: NutritionServing {
    let result: Result<V1NutritionResponse, SharpitAPIError>

    func nutrition(trainingDayId: String, token: String) async throws -> V1NutritionResponse {
        try result.get()
    }
}

@MainActor
@Test func theCardReflectsTheLogState() async throws {
    let decoded = try JSONDecoder().decode(V1NutritionResponse.self, from: Data(nutritionJSON.utf8))
    let loaded = NutritionTodayStore(client: StubNutrition(result: .success(decoded)), tokenProvider: { "t" })
    await loaded.load(trainingDayId: "2026-09-27")
    #expect(loaded.phase == .loaded(try #require(decoded.day)))

    // The food log lives in SHARPIT: an empty day invites to log a meal, never to link a provider.
    #expect(NutritionTodayStore.phase(for: V1NutritionResponse(trainingDayId: "2026-09-27", connected: false, day: nil)) == .empty)
    #expect(NutritionTodayStore.phase(for: V1NutritionResponse(trainingDayId: "2026-09-27", day: nil)) == .empty)
}

@MainActor
@Test func aFailedFirstReadSaysSo() async {
    let store = NutritionTodayStore(client: StubNutrition(result: .failure(.transport)), tokenProvider: { "t" })
    await store.load(trainingDayId: "2026-09-27")
    #expect(store.phase == .failed)
}

@MainActor
@Test func theCardPaintsTheLastAnswerWhileTheServerAnswers() async throws {
    let context = ModelContext(try SharpitPersistence.makeContainer(inMemory: true))
    let decoded = try JSONDecoder().decode(V1NutritionResponse.self, from: Data(nutritionJSON.utf8))
    let first = NutritionTodayStore(
        client: StubNutrition(result: .success(decoded)),
        tokenProvider: { "t" },
        modelContext: context
    )
    await first.load(trainingDayId: "2026-09-27")

    // Next launch, offline: the card shows the day it last read instead of a redacted card.
    let next = NutritionTodayStore(
        client: StubNutrition(result: .failure(.transport)),
        tokenProvider: { "t" },
        modelContext: context
    )
    await next.load(trainingDayId: "2026-09-27")
    #expect(next.phase == .loaded(try #require(decoded.day)))
}

@MainActor
@Test func theFoldDoesNotReadADayResumeAlreadyRead() async {
    let counter = CountingNutrition()
    let store = NutritionTodayStore(client: CountingNutritionClient(counter: counter), tokenProvider: { "t" })
    await store.load(trainingDayId: "2026-09-27")
    await store.loadIfNeeded(trainingDayId: "2026-09-27")
    #expect(await counter.reads == ["2026-09-27"])
    await store.loadIfNeeded(trainingDayId: "2026-09-28")
    #expect(await counter.reads == ["2026-09-27", "2026-09-28"])
}

// MARK: - Day store

private actor CountingNutrition {
    private(set) var reads: [String] = []
    func read(_ dayId: String) -> V1NutritionResponse {
        reads.append(dayId)
        return V1NutritionResponse(
            trainingDayId: dayId,
            day: nil,
            history: [V1NutritionHistoryDay(date: dayId, calories: 1500, goalCalories: nil)]
        )
    }
}

private struct CountingNutritionClient: NutritionServing {
    let counter: CountingNutrition

    func nutrition(trainingDayId: String, token: String) async throws -> V1NutritionResponse {
        await counter.read(trainingDayId)
    }
}

@Test func aConnectedDayWithoutALogStillLoadsItsPage() {
    let nutrition = V1NutritionResponse(
        trainingDayId: "2026-09-27",
        empty: V1DayEmpty(title: "Aucune donnée ce jour-là", message: nil),
        day: nil
    )
    // The page draws its own empty day with the week and the sync; the scaffold's generic
    // empty screen is never used for nutrition.
    #expect(nutrition.empty == nil)
    #expect(nutrition.emptyState?.title == "Aucune donnée ce jour-là")
}

@Test func theRegularityDecodesEachDaysAdherence() throws {
    let json = """
    { "apiVersion": 1, "trainingDayId": "2026-09-27", "connected": true, "empty": null, "day": null,
      "coachReading": null, "diet": ["Végétarien"],
      "history": [
        { "date": "2026-09-26", "calories": 3100, "goalCalories": 2400, "adherence": "over" },
        { "date": "2026-09-27", "calories": null, "goalCalories": null, "adherence": "none" }
      ],
      "regularity": { "days": 14, "logged": 9, "onTarget": 6 } }
    """
    let nutrition = try JSONDecoder().decode(V1NutritionResponse.self, from: Data(json.utf8))
    #expect(nutrition.history.map(\.adherence) == [.over, .none])
    #expect(nutrition.regularity == V1NutritionRegularity(days: 14, logged: 9, onTarget: 6))
    #expect(nutrition.diet == ["Végétarien"])
}

@Test func theNutritionSheetWordsItsRingItsFrameAndItsMeals() {
    #expect(NutritionReadout.mealLine(["Flocons d'avoine", "Banane", "Boisson soja"]) == "Flocons d'avoine, banane, boisson soja")
    #expect(NutritionReadout.mealLine([]) == "")
}
