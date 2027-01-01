import Foundation
import Testing
import UIKit
@testable import Sharpit

struct SteelFoodTests {
    private func entry(_ id: String, group: String? = nil, kcal: Double = 100) -> V1FoodLogEntry {
        V1FoodLogEntry(id: id, meal: .lunch, name: id, grams: 100, kcal: kcal, protein: 10, carbs: 20, fat: 5, groupId: group, groupLabel: group.map { "Plat \($0)" })
    }

    @Test func aMealIsTheSumOfItsFoods() {
        let macros = SteelMacros([entry("a"), entry("b", kcal: 50)])
        #expect(macros == SteelMacros(kcal: 150, carbs: 40, protein: 20, fat: 10))
    }

    @Test func theFoodsOfADishStandTogetherWhereTheFirstOneIs() {
        let groups = SteelMealPage.groups([entry("a"), entry("b", group: "1"), entry("c"), entry("d", group: "1"), entry("e")])
        #expect(groups.map { $0.entries.map(\.id) } == [["a"], ["b", "d"], ["c", "e"]])
        #expect(groups.map(\.label) == [nil, "Plat 1", nil])
    }

    @Test func aFoodIsReadInItsName() {
        #expect(SteelFoodWords.sign("Pavé de saumon") == "🐟")
        #expect(SteelFoodWords.sign("Pommes de terre, cuites") == "🥔")
        #expect(SteelFoodWords.sign("Pomme") == "🍎")
        #expect(SteelFoodWords.sign("Salade de lentilles") == "🥗")
        #expect(SteelFoodWords.sign("Pain") == "🥖")
        // The first word misleads.
        #expect(SteelFoodWords.sign("Pâté de campagne") == "🥓")
        #expect(SteelFoodWords.sign("Beurre de cacahuète") == "🥜")
        #expect(SteelFoodWords.sign("Œuf mayonnaise") == "🥚")
        #expect(SteelFoodWords.sign("Pâtes au beurre") == "🍝")
        // Half a word is not a word: « riz » is not in « horizon ».
        #expect(SteelFoodWords.sign("Horizon") == "🍽️")
    }

    @Test @MainActor func thePictureReadWithTheMealComesBeforeTheWords() throws {
        let defaults = try #require(UserDefaults(suiteName: "steel.signs.\(UUID().uuidString)"))
        let signs = SteelFoodSigns(defaults: defaults, isAllowed: { false }, pick: { _ in nil })
        signs.learn("🥯", for: "Sandwich bagel au poulet")
        signs.learn("quiche", for: "Quiche lorraine")
        signs.learn(SteelFoodWords.plate, for: "Pomme")
        signs.learn(nil, for: "Riz")
        #expect(signs.sign("sandwich bagel au poulet") == "🥯")
        #expect(["Quiche lorraine", "Pomme", "Riz"].map(signs.sign) == ["🥧", "🍎", "🍚"])
        signs.choose("🥪", for: "Sandwich bagel au poulet")
        #expect(signs.sign("Sandwich bagel au poulet") == "🥪")
    }

    private func dish(_ foods: (String, Double)...) -> V1DescribedDish {
        V1DescribedDish(name: "Repas", items: foods.map { V1DescribedFood(name: $0.0, grams: 100, kcal: $0.1, protein: 5, carbs: 5, fat: 5, per100g: .init(kcal: $0.1, protein: 5, carbs: 5, fat: 5)) })
    }

    @Test func aMenuCorrectsOnlyTheFoodsLeftAsTheyWere() {
        let estimate = [DescribedDish(from: dish(("Bagel", 220), ("Cookie", 480), ("Citronnade", 40)))]
        let final = [DescribedDish(from: dish(("Bagel Crispy", 300), ("Cookie choco", 500), ("Citronnade", 40)))]
        var shown = estimate
        shown[0].lines[1].gramsText = "30"
        let corrected = DescribedDish.corrected(shown, estimate: estimate, by: final)
        #expect(corrected[0].lines.map(\.name) == ["Bagel Crispy", "Cookie", "Citronnade"])
        #expect(corrected[0].lines[1].gramsText == "30")
        // Nothing new said of it: the same line, so its row does not move.
        #expect(corrected[0].lines[2].id == estimate[0].lines[2].id)
        // Taken away by the athlete, it does not come back.
        shown[0].lines.removeFirst()
        #expect(DescribedDish.corrected(shown, estimate: estimate, by: final)[0].lines.map(\.name) == ["Cookie", "Citronnade"])
    }

    /// Read while it was written, the meal is there at the tap: no second read, no wait.
    @Test @MainActor func aMealReadAheadIsThereAtOnce() async throws {
        let store = SteelBodyDemo.store()
        let read = SteelMealRead(words: "de la dorade", photo: nil, ahead: true, log: store.food.log)
        _ = try await read.lastMeal()
        let asked = ContinuousClock.now
        #expect(try await read.firstMeal().asDishes.count == 3)
        #expect(asked.duration(to: .now) < .milliseconds(100))
        #expect(!read.hasFailed)
        #expect(read.found.count == 4)
    }

    @Test @MainActor func aReadWrittenPastEndsAndSaysSo() async {
        let store = SteelBodyDemo.store()
        let read = SteelMealRead(words: "de la dorade", photo: nil, ahead: true, log: store.food.log)
        read.cancel()
        await #expect(throws: (any Error).self) { try await read.firstMeal() }
        #expect(read.hasFailed)
    }

    @Test func aReadAheadSaysSo() throws {
        func sent(_ ahead: Bool) throws -> Bool? { (try JSONSerialization.jsonObject(with: FoodLogClient.describeBody("du riz", photo: nil, country: nil, ahead: ahead)) as? [String: Any])?["ahead"] as? Bool }
        #expect(try sent(true) == true)
        #expect(try sent(false) == nil)
    }

    @Test func theReadIsToldInEvents() throws {
        func content(_ json: String) throws -> V1MealReadEvent.Content { try JSONDecoder().decode(V1MealReadEvent.self, from: Data(json.utf8)).content }
        #expect(try content(#"{"type":"partial","value":{"dishes":[{"name":"A","items":[{"name":"Riz","emoji":"🍚","grams":150}]},{"name":"B","items":[{"name":"Thé","emoji":null,"grams":200}]}]}}"#)
            == .progress(.foods([V1ReadFood(name: "Riz", emoji: "🍚", grams: 150), V1ReadFood(name: "Thé", emoji: nil, grams: 200)])))
        #expect(try content(#"{"type":"error","message":"Pas de repas.","status":422}"#) == .failure(message: "Pas de repas.", status: 422))
        #expect(try content(#"{"type":"later"}"#) == .unknown)
        guard case .progress(.meal(let meal)) = try content(#"{"type":"result","value":{"dishes":[],"items":[]}}"#) else { Issue.record("no meal"); return }
        #expect(meal.items.isEmpty)
    }

    @Test func anotherEnergyKeepsTheSameParts() {
        let scaled = SteelFoodGoalPage.scaled(carbs: 300, protein: 150, fat: 67, to: 2_000)
        let kcal = scaled.0 * 4 + scaled.1 * 4 + scaled.2 * 9
        #expect(abs(kcal - 2_000) < 12)
        #expect(scaled.0 == scaled.1 * 2)
        #expect(SteelFoodGoalPage.scaled(carbs: 0, protein: 0, fat: 0, to: 2_000) == (0, 0, 0))
    }

    @Test func aLabelThatCannotBeIsSaid() {
        #expect(SteelOwnFoodPage.problem("Granola", [450, 60, 10, 18]) == nil)
        #expect(SteelOwnFoodPage.problem("Granola", [450, 60, 30, 18]) != nil)
        #expect(SteelOwnFoodPage.problem("Granola", [450, nil, 10, 18]) != nil)
        // Nothing is said of what is not written yet.
        #expect(SteelOwnFoodPage.problem("", [nil, 0, 0, 0]) == nil)
    }

    @Test @MainActor func oneTouchPutsAFoodInItsMeal() async throws {
        let store = SteelBodyDemo.store()
        await store.food.load()
        let before = store.food.eaten.kcal
        await store.food.log.add(FoodLogDraft(trainingDayId: store.food.dayId, meal: .snacks, grams: 120, source: .product(SteelFoodDemo.bream)))
        #expect(store.food.log.section(.snacks).entries.map(\.name) == ["Dorade rose, crue"])
        #expect(abs(store.food.eaten.kcal - before - 122.4) < 0.2)
    }

    /// « Rien de noté » was said of meals nobody had read yet.
    @Test @MainActor func mealsNotReadAreNotSaidEmpty() async {
        let store = SteelBodyDemo.store()
        #expect(store.food.lacksMeals && store.food.lacksDay)
        await store.food.load()
        #expect(!store.food.lacksMeals && !store.food.lacksDay)
    }

    @Test @MainActor func theGoalCountsTheTraining() async {
        let store = SteelBodyDemo.store()
        await store.food.load()
        #expect(store.food.goal == 2_610)
        #expect(store.food.trained == 210)
        #expect(store.factor(.fuel, isLong: true) != nil)
    }

    @Test func aFoundFoodSaysWhatItIsAndTheDietItBreaks() {
        var gouda = V1FoodProduct(id: "g", source: "OFF", name: "Gouda", brand: "", kcalPer100g: 350, proteinPer100g: 25, carbsPer100g: 0, fatPer100g: 27)
        #expect(SteelFoodWords.detail(of: gouda, grams: 30) == "30 g, 105 kcal")
        #expect(SteelFoodWords.conflict(gouda.health) == nil)
        gouda.health = V1FoodHealth(
            score: 40, scoreVersion: 2, grade: .poor, coverage: .full, nutriScore: nil, nova: nil, nutrientFlags: .init(sugars: .low, salt: .high, saturatedFat: .high), additives: [],
            dietFit: [.init(diet: "dairy_free", label: "Sans lactose", status: .incompatible, reason: "Contient du lait"), .init(diet: "vegan", label: "Végan", status: .uncertain, reason: "")]
        )
        #expect(SteelFoodWords.detail(of: gouda, grams: 30, times: 3) == "30 g, 105 kcal, 3 fois, à limiter, Hors régime : Sans lactose")
    }

    @Test @MainActor func aReasonIsSaidOnceForAllItsFoods() {
        func flag(_ entry: String, _ label: String) -> NutritionEntryFlag { NutritionEntryFlag(meal: "lunch", entry: entry, label: label) }
        #expect(SteelFoodStore.flagLine([]) == nil)
        #expect(SteelFoodStore.flagLine([flag("Gouda", "Hors régime"), flag("Soda", "Ultra-transformé"), flag("Tiramisu", "Hors régime")]) == "Hors régime : Gouda, Tiramisu. Ultra-transformé : Soda")
    }

    @Test @MainActor func theCoachMarksTheMealItSpeaksOf() async {
        let food = SteelBodyDemo.store().food
        await food.load()
        #expect(food.flags(in: .lunch).map(\.entry) == ["Gouda"])
        #expect(food.flags(in: .dinner).isEmpty)
        // A day noted here is never shown as one that came from elsewhere.
        #expect(food.imported.isEmpty)
    }

    // MARK: - The plate

    /// Whatever was eaten, each food keeps its own place inside the plate.
    @Test(arguments: [[68.0], [68, 122, 188, 104, 104, 224, 123, 154, 156, 300, 38], [1_610, 760], Array(repeating: 40.0, count: 30), [0, 900], [1_200, 1_100, 900, 800]])
    func foodsLieInsideThePlateAndApart(kcals: [Double]) {
        let spots = SteelServing.laid(kcals, goal: 2_400)
        #expect(spots.count == kcals.count)
        for (index, spot) in spots.enumerated() {
            #expect(spot.radius > 0 && hypot(spot.centre.x, spot.centre.y) + spot.radius <= 1.001)
            for other in spots.dropFirst(index + 1) { #expect(hypot(spot.centre.x - other.centre.x, spot.centre.y - other.centre.y) >= (spot.radius + other.radius) * 0.96) }
        }
        #expect(spots == SteelServing.laid(kcals, goal: 2_400))
    }

    @Test func aFoodIsAsLargeAsItsEnergy() {
        let spots = SteelServing.laid([400, 100], goal: 2_400)
        #expect(abs(spots[0].radius / spots[1].radius - 2) < 0.01)
        // Half the goal takes half the room a full day takes.
        #expect(abs(SteelServing.laid([1_200], goal: 2_400)[0].radius - (0.33 as CGFloat).squareRoot()) < 0.001)
    }

    @Test func aFoodTakesTheColourOfWhatItHoldsMost() {
        #expect(SteelServing.Food(id: "a", name: "", macros: SteelMacros(kcal: 104, carbs: 0, protein: 7, fat: 8)).kind == .fat)
        #expect(SteelServing.Food(id: "b", name: "", macros: SteelMacros(kcal: 122, carbs: 0, protein: 25, fat: 2)).kind == .protein)
        #expect(SteelServing.Food(id: "c", name: "", macros: SteelMacros(kcal: 156, carbs: 30, protein: 5, fat: 1)).kind == .carbs)
    }

    @Test func aFoodIsNamedInTwoWords() {
        let names = ["Pain de mie american sandwich complet sans sucres ajoutés 600g", "Oeuf, au plat, sans matière grasse", "Collagène Marin en poudre goût Neutre", "Filet de Poulet - Rôti", "Comté", "Steaks Hachés Auchan Pur Bœuf 15% de matière grasse"]
        #expect(names.map(SteelFoodWords.brief) == ["Pain de mie", "Oeuf", "Collagène Marin", "Filet de Poulet", "Comté", "Steaks Hachés"])
    }

    @Test func thePlateNeverSaysWhatIsMissing() {
        func said(_ eaten: Double, _ goal: Double?, _ trained: Double = 0) -> String { SteelFoodWords.room(eaten: eaten, goal: goal, trained: trained).replacing(/\s/, with: " ") }
        #expect(said(810, 2_400) == "Chaque aliment prend sa place dans tes 2 400 du jour. Il en reste 1 590.")
        #expect(said(2_700, 2_610, 210) == "Ton assiette dépasse tes 2 610 du jour, dont 210 pour l’entraînement, de 90.")
        #expect(said(810, nil) == "Chaque aliment prend sa place dans ton assiette.")
    }

    @Test func aDayFromAnOlderServerHasNoUsualFoodNorWeeks() throws {
        let day = try JSONDecoder().decode(V1FoodLogDay.self, from: Data(#"{"trainingDayId":"2027-01-01","entries":[]}"#.utf8))
        #expect(day.usual.isEmpty)
        let read = try JSONDecoder().decode(V1NutritionResponse.self, from: Data(#"{"apiVersion":1,"trainingDayId":"2027-01-01","connected":true,"weeks":[{"date":"2026-12-31","calories":null},{"date":"2027-01-01","calories":1581}],"fullDays":{"days":12,"calories":2356}}"#.utf8))
        #expect(read.weeks.map(\.calories) == [nil, 1_581] && read.fullDays?.calories == 2_356)
    }

    // MARK: - Journal

    @Test func anAmountIsSaidInItsOwnUnit() {
        #expect(SteelJournalWords.litres(1_500) == "1,5 l")
        #expect(SteelJournalWords.litres(750) == "75 cl")
        #expect(SteelRuleScale(range: 0...120, unit: .fiftyMillilitres).words(30) == "1,5 l")
        #expect(SteelRuleScale(range: 0...64, unit: .quarterHours).words(5) == "1 h 15")
        #expect(SteelJournalWords.caffeine(0) == "aucun café")
    }

    @Test @MainActor func everySignalHasItsOwnSign() {
        let unknown = SteelSignals.mark("nothing").mark
        #expect(JournalCatalogue.all.filter { SteelSignals.mark($0.id).mark == unknown }.map(\.id).isEmpty)
        for item in JournalCatalogue.all {
            if case .symbol(let name) = SteelSignals.mark(item.id).mark { #expect(UIImage(systemName: name) != nil, "\(name)") }
        }
    }

    @Test @MainActor func notAnsweredIsNotNo() async {
        let journal = SteelBodyDemo.store().journal
        await journal.load()
        #expect(journal.entry.state(of: "alcohol") == .unset)
        #expect(journal.entry.state(of: "late_meal") == .no)
    }

    @Test @MainActor func anUnknownFoodIsReadOnceAndItsPictureKept() async throws {
        let defaults = try #require(UserDefaults(suiteName: "steel.signs.\(UUID().uuidString)"))
        let signs = SteelFoodSigns(defaults: defaults, isAllowed: { true }, pick: { $0 == "ratatouille" ? "🍆" : nil })
        #expect(signs.sign("Ratatouille") == SteelFoodWords.plate)
        for name in ["Ratatouille", "Horizon", "Pomme"] { signs.ask(name) }
        await signs.settle()
        #expect(signs.sign("Ratatouille") == "🍆")
        #expect(signs.sign("Horizon") == SteelFoodWords.plate)
        // The words come first: the model is never asked about what they know.
        #expect(signs.sign("Pomme") == "🍎")
        #expect(defaults.dictionary(forKey: SteelFoodSigns.storageKey)?.count == 1)
        signs.erase()
        #expect(signs.sign("Ratatouille") == SteelFoodWords.plate)
        #expect(defaults.dictionary(forKey: SteelFoodSigns.storageKey) == nil)
    }

    @Test @MainActor func withoutTheAthletesYesNoNameIsRead() async throws {
        let defaults = try #require(UserDefaults(suiteName: "steel.signs.\(UUID().uuidString)"))
        let signs = SteelFoodSigns(defaults: defaults, isAllowed: { false }, pick: { _ in "🍆" })
        signs.ask("Ratatouille")
        await signs.settle()
        #expect(signs.sign("Ratatouille") == SteelFoodWords.plate)
    }

    @Test func everyPictureTheModelMayNameIsItsOwn() {
        let pictures = SteelFoodSignModel.pictures
        #expect(Set(pictures.map(\.name)).count == pictures.count)
        #expect(Set(pictures.map(\.sign)).count == pictures.count)
        #expect(SteelFoodSignModel.sign(for: "salad") == "🥗")
        #expect(SteelFoodSignModel.sign(for: "nothing listed") == nil)
    }

    @Test @MainActor func theAthletesPictureStandsBeforeAnyOther() async throws {
        let defaults = try #require(UserDefaults(suiteName: "steel.signs.\(UUID().uuidString)"))
        let signs = SteelFoodSigns(defaults: defaults, isAllowed: { true }, pick: { _ in "🍆" })
        signs.choose("🍏", for: "Pomme")
        signs.choose("🥘", for: "Ratatouille")
        signs.ask("Ratatouille")
        await signs.settle()
        #expect(signs.sign("pomme ") == "🍏")
        #expect(signs.sign("Ratatouille") == "🥘")
        // Read again after a relaunch.
        #expect(SteelFoodSigns(defaults: defaults, isAllowed: { false }, pick: { _ in nil }).sign("Pomme") == "🍏")
        signs.choose(nil, for: "Pomme")
        #expect(signs.sign("Pomme") == "🍎")
        #expect(!signs.isOwn("Pomme"))
        signs.erase()
        #expect(signs.sign("Ratatouille") == SteelFoodWords.plate)
    }

    @Test func onlyAnEmojiIsAPicture() {
        #expect(SteelFoodSigns.emoji(in: "a🍏") == "🍏")
        #expect(SteelFoodSigns.emoji(in: "🍏🌶️") == "🌶️")
        #expect(SteelFoodSigns.emoji(in: "👩‍🍳") == "👩‍🍳")
        #expect(SteelFoodSigns.emoji(in: "12 g") == nil)
        #expect(Set(SteelFoodSigns.offered).count == SteelFoodSigns.offered.count)
        #expect(SteelFoodSigns.offered.allSatisfy { SteelFoodSigns.emoji(in: $0) == $0 })
    }
}

/// The read as the server tells it, over the wire (server ADR-236).
@Suite(.serialized)
struct MealReadStreamTests {
    private static let meal = #"{"dishes":[{"name":"Riz","items":[{"name":"Riz","emoji":"🍚","grams":150,"kcal":200,"protein":4,"carbs":44,"fat":1,"per100g":{"kcal":133,"protein":3,"carbs":29,"fat":0.4}}]}],"items":[]}"#
    private static let partial = #"{"type":"partial","value":{"dishes":[{"name":"Riz","items":[{"name":"Riz","emoji":"🍚","grams":150}]}]}}"#

    @MainActor private func follow(_ status: Int, _ type: String, _ body: String) async throws -> (V1DescribedFoodList, [MealReadProgress]) {
        MealReadStubURLProtocol.answer = (status, type, Data(body.utf8))
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [MealReadStubURLProtocol.self]
        let client = FoodLogClient(session: URLSession(configuration: configuration), baseURL: try #require(URL(string: "https://stub.test")))
        var told: [MealReadProgress] = []
        let meal = try await client.followMeal("du riz", photo: nil, ahead: false, token: "t") { told.append($0) }
        return (meal, told)
    }

    @Test @MainActor func foodsThenTheMealAreTold() async throws {
        let (meal, told) = try await follow(200, "text/event-stream; charset=utf-8", "data: \(Self.partial)\n\ndata: {\"type\":\"result\",\"value\":\(Self.meal)}\n\n")
        #expect(meal.asDishes.first?.items.first?.emoji == "🍚")
        #expect(told == [.foods([V1ReadFood(name: "Riz", emoji: "🍚", grams: 150)]), .meal(meal)])
    }

    @Test @MainActor func aServerThatAnswersInOnePieceIsRead() async throws {
        let (meal, told) = try await follow(200, "application/json", Self.meal)
        #expect(meal.asDishes.map(\.name) == ["Riz"])
        #expect(told.isEmpty)
    }

    @Test @MainActor func refusalsKeepTheirWordsBeforeAndDuringTheRead() async {
        await #expect(throws: FoodDescribeRefusal(message: "Pas de repas.")) {
            try await follow(200, "text/event-stream", #"data: {"type":"error","message":"Pas de repas.","status":422}"# + "\n\n")
        }
        await #expect(throws: SharpitAPIError.proRequired) { try await follow(403, "application/json", #"{"error":"Pro","code":"pro_required"}"#) }
    }

    /// Never `transport`: that one is sent again, and the meal paid for twice.
    @Test @MainActor func aReadCutShortIsAFailure() async {
        await #expect(throws: SharpitAPIError.server) { try await follow(200, "text/event-stream", "data: \(Self.partial)\n\n") }
    }
}

private nonisolated final class MealReadStubURLProtocol: URLProtocol, @unchecked Sendable {
    nonisolated(unsafe) static var answer: (status: Int, type: String, body: Data) = (200, "", Data())

    override class func canInit(with _: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        guard let url = request.url, let response = HTTPURLResponse(url: url, statusCode: Self.answer.status, httpVersion: nil, headerFields: ["Content-Type": Self.answer.type]) else { return }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Self.answer.body)
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}

struct SteelMealGlimpseTests {
    /// The athlete's own sentence (2026-12-27): its pictures came late, and butter for caramel.
    @Test func theFoodsAreReadAsTheyAreWritten() {
        let words = "Noix de Saint-Jacques avec des poireaux et de la salade. En dessert du nougat et du caramel."
        let names = SteelMealGlimpse.names(in: words)
        #expect(names == ["Noix de Saint-Jacques", "poireaux", "salade", "nougat", "caramel"])
        #expect(names.map(SteelFoodWords.sign) == ["🦪", "🥬", "🥗", "🍬", "🍮"])
    }

    @Test func whatIsSaidAroundAFoodIsLeftOut() {
        #expect(SteelMealGlimpse.names(in: "J’ai mangé 120 g de riz, deux tranches de jambon + un verre d’eau") == ["riz", "jambon", "eau"])
        #expect(SteelMealGlimpse.names(in: "des pâtes au beurre\nune pomme, une pomme") == ["pâtes au beurre", "pomme"])
        #expect(SteelMealGlimpse.names(in: "I had some chicken with rice") == ["chicken", "rice"])
        #expect(SteelMealGlimpse.names(in: "du  et de la, ") == [])
    }

    /// Two hundred letters are read again at each of them.
    @Test func aLongMealIsReadInNoTime() {
        let words = String(repeating: "120 g de riz avec du poulet et des haricots verts, ", count: 12)
        let took = ContinuousClock().measure { for _ in 0..<50 { _ = SteelMealGlimpse.names(in: words).map(SteelFoodWords.sign) } }
        #expect(took < .seconds(1))
    }

    @Test func aPlainNameKeepsItsPictureWhateverAModelRead() throws {
        let defaults = try #require(UserDefaults(suiteName: "glimpse-\(UUID().uuidString)"))
        let signs = SteelFoodSigns(defaults: defaults, isAllowed: { false }, pick: { _ in nil })
        signs.learn("🫛", for: "Poireau, bouilli/cuit à l'eau")
        signs.learn("🥧", for: "Tarte aux poireaux")
        #expect(signs.sign("Poireau, bouilli/cuit à l'eau") == "🥬")
        #expect(signs.sign("Laitue") == "🥬")
        #expect(signs.sign("Tarte aux poireaux") == "🥧")
        #expect(["Poire", "Endives braisées", "Soupe de poireaux", "Omelette aux poireaux"].map(SteelFoodWords.sign) == ["🍐", "🥬", "🍲", "🥚"])
    }
}
