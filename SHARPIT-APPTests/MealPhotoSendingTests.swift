import Foundation
import Testing
import UIKit
@testable import Sharpit

/// A meal photo sent to be read (`docs/adr/0079`): what leaves, how its guesses are shown, the
/// notice before the first photo, and a coach question that keeps its photo when refused.
@MainActor
@Suite struct MealPhotoSendingTests {
    private func food(_ name: String = "Riz", grams: Double) -> V1DescribedFood {
        V1DescribedFood(
            name: name, grams: grams, kcal: 0, protein: 0, carbs: 0, fat: 0,
            per100g: .init(kcal: 250, protein: 5, carbs: 50, fat: 2)
        )
    }

    // MARK: Estimates

    @Test func aWeightReadOffAPhotoIsRoundedToFiveGrams() {
        #expect(DescribedFoodLine.photoGrams(52) == 50)
        #expect(DescribedFoodLine.photoGrams(53) == 55)
        #expect(DescribedFoodLine.photoGrams(147.4) == 145)
        #expect(DescribedFoodLine.photoGrams(2) == 5)
        #expect(DescribedFoodLine.photoGrams(0) == 5)
        #expect(DescribedFoodLine.photoGrams(.nan) == 5)
    }

    @Test func aPhotoWeightReadsAsAGuessUntilTheAthleteSetsIt() {
        var line = DescribedFoodLine(from: food(grams: 152), isPhotoEstimate: true)
        #expect(line.gramsText == "150")
        #expect(line.isPhotoEstimate)
        #expect(line.portionCaption == "≈ 150 g · 375 kcal")

        line.gramsText = "180"
        #expect(!line.isPhotoEstimate)
        #expect(line.portionCaption == "180 g · 450 kcal")
    }

    @Test func aMealToldInWordsKeepsItsWeightsAsGiven() {
        let line = DescribedFoodLine(from: food(grams: 152))
        #expect(line.gramsText == "152")
        #expect(!line.isPhotoEstimate)
        #expect(!line.portionCaption.contains("≈"))
    }

    @Test func aPhotographedDishMarksEveryFoodAndTakesANameWhenTheServerGivesNone() {
        let dish = DescribedDish(
            from: V1DescribedDish(name: "", items: [food(grams: 152), food("Poulet", grams: 118)]),
            fallbackName: DescribedMealTotal.photoMealName,
            isPhotoEstimate: true
        )
        #expect(dish.name == "Repas photographié")
        #expect(dish.lines.map(\.gramsText) == ["150", "120"])
        let everyWeightIsAGuess = dish.lines.allSatisfy(\.isPhotoEstimate)
        #expect(everyWeightIsAGuess)
    }

    // MARK: What is sent

    private func body(_ description: String, photo: Data?) throws -> [String: Any] {
        let data = try FoodLogClient.describeBody(description, photo: photo, country: "FR")
        return try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    @Test func aPhotoGoesAsADataURLWithTheNoteWhenThereIsOne() throws {
        let alone = try body("", photo: Data([1, 2, 3]))
        #expect(alone["photo"] as? String == "data:image/jpeg;base64,AQID")
        #expect(alone["description"] == nil)
        #expect(alone["country"] as? String == "FR")

        let noted = try body("sans la sauce", photo: Data([1, 2, 3]))
        #expect(noted["description"] as? String == "sans la sauce")
        #expect(noted["photo"] != nil)

        let words = try body("un kebab frites", photo: nil)
        #expect(words["description"] as? String == "un kebab frites")
        #expect(words["photo"] == nil)
    }

    @Test func aMealPhotoIsSentSmallerAndUnderTheServersLimit() throws {
        #expect(CoachPhoto.sentSize(for: CGSize(width: 4_032, height: 3_024), longEdge: CoachPhoto.mealLongEdge) == CGSize(width: 768, height: 576))
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let picture = UIGraphicsImageRenderer(size: CGSize(width: 2_000, height: 1_500), format: format).image { context in
            for y in stride(from: 0, to: 1_500, by: 10) {
                for x in stride(from: 0, to: 2_000, by: 10) {
                    UIColor(hue: .random(in: 0...1), saturation: 1, brightness: .random(in: 0...1), alpha: 1).setFill()
                    context.fill(CGRect(x: x, y: y, width: 10, height: 10))
                }
            }
        }
        let jpeg = try #require(CoachPhoto.prepared(picture, longEdge: CoachPhoto.mealLongEdge))
        let sent = try #require(UIImage(data: jpeg))
        #expect(max(sent.size.width, sent.size.height) == 768)
        let url = try #require(try body("", photo: jpeg)["photo"] as? String)
        #expect(url.count <= 600_000)
    }

    @Test func theServersSentenceIsReadForABudgetAnEmptyPhotoAndTheCap() {
        #expect(FoodLogClient.describeRefusals.isSuperset(of: [400, 402, 422, 429]))
        let cap = Data(#"{"error":"Tu as atteint la limite de photos pour aujourd'hui. Décris ton repas en quelques mots."}"#.utf8)
        #expect(FoodLogClient.refusal(in: cap) == "Tu as atteint la limite de photos pour aujourd'hui. Décris ton repas en quelques mots.")
    }

    @Test func onlyARefusalTheSamePhotoWouldMeetAgainIsFinal() {
        let body = Data(#"{"error":"Non."}"#.utf8)
        for status in [422, 429] {
            #expect(FoodLogClient.describeRefusal(status: status, body: body) as? FoodDescribeRefusal == FoodDescribeRefusal(message: "Non."))
        }
        for status in [400, 402, 403, 503] {
            #expect(FoodLogClient.describeRefusal(status: status, body: body) as? SharpitAPIError == .message("Non."))
        }
        #expect(FoodLogClient.describeRefusal(status: 200, body: body) == nil)
        // No sentence to show: the status is read as any other request's.
        #expect(FoodLogClient.describeRefusal(status: 429, body: Data()) == nil)
        #expect(FoodDescribeRefusal(message: "Non.").errorDescription == "Non.")
    }

    @Test func aPhotoBeingPreparedBecomesReadyOrIsDropped() {
        #expect(MealPhotoArrival.preparing.arrived(Data([1])) == .ready(Data([1])))
        #expect(MealPhotoArrival.preparing.arrived(nil) == MealPhotoArrival.none)
        // The athlete left the page meanwhile: nothing is waited for, nothing arrives.
        #expect(MealPhotoArrival.none.arrived(Data([1])) == MealPhotoArrival.none)
    }

    // MARK: Pro and the notice

    @Test func onlyAnAthleteKnownToBeProReachesTheCamera() {
        #expect(MealPhotoEntry.opensCamera(isPro: true))
        #expect(!MealPhotoEntry.opensCamera(isPro: false))
        #expect(!MealPhotoEntry.opensCamera(isPro: nil))
    }

    @Test func theNoticeIsAcceptedOnceAndForgottenWithTheAccount() throws {
        let defaults = try #require(UserDefaults(suiteName: "PhotoSending-\(UUID().uuidString)"))
        #expect(!PhotoSendingPreference.isAccepted(defaults: defaults))

        PhotoSendingPreference.accept(defaults: defaults)
        #expect(PhotoSendingPreference.isAccepted(defaults: defaults))

        let disk = ActivityDiskCache(directory: FileManager.default.temporaryDirectory.appending(path: UUID().uuidString))
        LocalAccountData.eraseWithoutSwiftData(defaults: defaults, disk: disk, dayReads: DayReadCache(today: { "2026-12-19" }))
        #expect(!PhotoSendingPreference.isAccepted(defaults: defaults))
    }

    // MARK: Coach

    private func coach(_ failure: any Error, deltas: [String] = []) -> CoachStore {
        var client = StubCoachClient(deltas: deltas)
        client.failure = failure
        return CoachStore(client: client, tokenProvider: { "token" })
    }

    @Test func aPhotoQuestionRefusedGoesBackInTheComposer() async {
        let cap = "Tu as atteint la limite de photos pour aujourd'hui. Pose ta question sans photo."
        for status in [402, 413, 429] {
            let store = coach(CoachChatError.refused(status: status, message: cap))
            store.draft = "C'est bon pour ce soir ?"
            store.pendingPhoto = Data([1, 2, 3])

            await store.send()

            #expect(store.messages.isEmpty)
            #expect(store.pendingPhoto == Data([1, 2, 3]))
            #expect(store.draft == "C'est bon pour ce soir ?")
            #expect(store.failure == cap)
        }
    }

    @Test func aPhotoQuestionThatNeverLeftGoesBackToo() async {
        let store = coach(URLError(.notConnectedToInternet))
        store.pendingPhoto = Data([4])

        await store.send()

        #expect(store.messages.isEmpty)
        #expect(store.pendingPhoto == Data([4]))
        // Sent alone, the photo asked the stock question: the field comes back empty.
        #expect(store.draft.isEmpty)
        #expect(store.failure != nil)
    }

    @Test func aQuestionWithoutAPhotoStaysInTheThread() async {
        let store = coach(CoachChatError.refused(status: 429, message: nil))
        store.draft = "Je pousse demain ?"

        await store.send()

        #expect(store.messages.map(\.text) == ["Je pousse demain ?"])
        #expect(store.draft.isEmpty)
    }

    @Test func aPhotoQuestionTheCoachStartedToAnswerStaysInTheThread() async {
        let store = CoachStore(client: StartedThenDroppedClient(), tokenProvider: { "token" })
        store.draft = "Mon repas"
        store.pendingPhoto = Data([1])

        await store.send()

        #expect(store.messages.first?.photo == Data([1]))
        #expect(store.pendingPhoto == nil)
    }
}

/// Words arrive, then the connection drops: the coach had started to answer.
private struct StartedThenDroppedClient: CoachChatServing {
    func reply(to request: CoachChatRequest, token: String) -> AsyncThrowingStream<JSONValue, Error> {
        AsyncThrowingStream { continuation in
            StubCoachClient.textChunks(["Oui, "]).forEach { continuation.yield($0) }
            continuation.finish(throwing: URLError(.networkConnectionLost))
        }
    }
}
