import Foundation
import Testing
@testable import Sharpit

/// A meal photographed into the coach (SHARPIT-WEBAPP ADR-219), and the two faults the
/// athlete's recording of 2026-12-20 showed.
@MainActor
@Suite struct CoachMealCardTests {
    private func json(_ text: String) throws -> JSONValue {
        try JSONDecoder().decode(JSONValue.self, from: Data(text.utf8))
    }

    private let mealPart = """
    {"type":"data-meal","id":"meal","data":{"dishes":[{"name":"Lentilles aux carottes","items":[
      {"name":"Lentilles vertes cuites","grams":203,"kcal":235,"protein":18.3,"carbs":35,"fat":1,
       "per100g":{"kcal":116,"protein":9,"carbs":17.3,"fat":0.5},"product":null,"match":null,"source":"ciqual","confidence":"high"},
      {"name":"Huile d'olive","grams":10,"kcal":90,"protein":0,"carbs":0,"fat":10,
       "per100g":{"kcal":900,"protein":0,"carbs":0,"fat":100},"product":null,"match":null,"source":"estimate","confidence":"low"}
    ]}],"items":[],"reading":{"sentences":["Bonne base de glucides avant ta séance."]}}}
    """

    @Test func theMealCardReadsTheServersDescribeAnswer() throws {
        let meal = try #require(CoachMeal(part: try json(mealPart)))
        #expect(meal.title == "Lentilles aux carottes")
        #expect(meal.lines.count == 2)
        // Weights are a photo's guess: to 5 g, as the food log's review reads them.
        #expect(meal.lines.map(\.gramsText) == ["205", "10"])
        #expect(meal.lines.map(\.needsCheck) == [false, true])
        #expect(Int(meal.total.kcal.rounded()) == 328)
        #expect(Int(meal.total.fat.rounded()) == 11)
    }

    @Test func theCardOpensTheAnswerBeforeTheCoachsWords() throws {
        let parts = [try json(mealPart), try json(#"{"type":"text","text":"Bonne idée avant ta séance."}"#)]
        let message = CoachMessage(role: .assistant, text: "", parts: parts)
        let segments = CoachSegment.segments(of: message)
        guard case .meal = segments.first else { Issue.record("no meal card first"); return }
        #expect(segments.count == 2)
    }

    @Test func aMealPartWithoutFoodsDrawsNothing() throws {
        #expect(CoachMeal(part: try json(#"{"type":"data-meal","data":{"dishes":[],"items":[]}}"#)) == nil)
        #expect(CoachMeal(part: try json(#"{"type":"data-photo","data":{}}"#)) == nil)
    }

    @Test func aCallTheAthleteWasNeverAskedDrawsNoFailedCard() throws {
        // The recorded turn: `updatePlannedSession` refused as a tool the turn did not offer.
        let refused = try json(#"{"type":"tool-updatePlannedSession","toolCallId":"c1","state":"output-error","input":{},"errorText":"no such tool"}"#)
        #expect(CoachProposal(part: refused) == nil)
        // One the athlete approved and that failed still says so.
        let failed = try json(#"{"type":"tool-updatePlannedSession","toolCallId":"c2","state":"output-error","input":{},"approval":{"id":"a2","approved":true},"errorText":"Séance introuvable"}"#)
        #expect(CoachProposal(part: failed) != nil)
    }

    @Test func aSuggestionNeverReplacesWhatTheAthleteIsWriting() {
        let store = CoachStore(client: StubCoachClient(deltas: ["Oui"]), tokenProvider: nil)
        #expect(store.acceptsSuggestion)
        store.draft = "Et ça ?"
        #expect(!store.acceptsSuggestion)
        store.draft = ""
        store.pendingPhoto = Data([0xFF, 0xD8])
        #expect(!store.acceptsSuggestion)
    }

    @Test func aQuestionWithAPhotoSaysThePhotoIsRead() {
        #expect(CoachActivity.current(parts: [], afterPhoto: true) == .readingPhoto)
        #expect(CoachActivity.current(parts: []) == .gathering)
        #expect(CoachActivity.readingPhoto.label == "Lecture de ta photo")
    }
}
