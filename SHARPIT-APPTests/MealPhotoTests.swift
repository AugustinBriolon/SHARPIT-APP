import Foundation
import Testing
@testable import Sharpit

@Test func visualIntelligenceOffersAMealOnlyForAPlate() {
    #expect(MealPhotoLabels.dishes(in: ["Food", "Pizza", "Salad"]) == ["Pizza", "Salad"])
    #expect(MealPhotoLabels.dishes(in: ["pizza", "Pizza ", "dish"]) == ["pizza"])
    // A car, a dog, a screenshot: no « Décrire ce repas » under the results.
    #expect(MealPhotoLabels.dishes(in: ["Car", "Vehicle", "Road"]).isEmpty)
    #expect(MealPhotoLabels.dishes(in: []).isEmpty)
    // Only generic food words: nothing precise enough to seed the description.
    #expect(MealPhotoLabels.dishes(in: ["Food", "Dish"]).isEmpty)
}

@Test func aPhotographedMealOpensDescribeOnWhatWasSeen() {
    let link = MealPhotoLabels.describeLink(["Pizza", "Salade verte"])
    #expect(link.path == "/nutrition/describe")
    #expect(IncomingLink.parse(link) == .today(.foodDescribe("Pizza, Salade verte")))
    #expect(IncomingLink.parse(URL(string: "https://sharpit.app/nutrition/describe")!) == .today(.foodDescribe("")))
    let entity = MealPhotoEntity(id: MealPhotoLabels.seed(["Pizza", "Salade verte"]))
    #expect(entity.dishes == ["Pizza", "Salade verte"])
}

@Test func theAddSheetOpensOnTheStartItWasAskedFor() {
    #expect(FoodAddStart.search.path.isEmpty)
    #expect(FoodAddStart.describe("pizza").path == [.describe])
    #expect(FoodAddStart.describe("pizza").describeSeed == "pizza")
    #expect(FoodAddStart.scan.describeSeed.isEmpty)
}
