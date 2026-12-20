import Foundation
import Testing
@testable import Sharpit

/// Three meal photos a week are free (`docs/adr/0080`): the allowance known before sending, the
/// refusals read from the body, and what Pro adds to a read — sources for everyone, confidence
/// and alternatives with Pro.
@MainActor
@Suite struct MealPhotoAllowanceTests {
    private let paris: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Paris")!
        return calendar
    }()
    private let french = Locale(identifier: "fr_FR")
    /// Sunday 20 December 2026, 13:00 in Paris.
    private let now = APIDate.instant("2026-12-20T12:00:00.000Z")!

    private func quota(_ tier: String, remaining: Int, nextAt: String? = nil) -> V1MealPhotoQuota {
        V1MealPhotoQuota(
            tier: tier, limit: tier == "free" ? 3 : 20, remaining: remaining,
            window: tier == "free" ? "week" : "day", nextAt: nextAt.flatMap(APIDate.instant)
        )
    }

    private func line(_ quota: V1MealPhotoQuota) -> String? {
        MealPhotoAllowanceReadout.remainingLine(quota, now: now, calendar: paris, locale: french)
    }

    // MARK: Wire

    @Test func theQuotaDecodesWithAndWithoutTheNextInstant() throws {
        let open = try JSONDecoder().decode(V1MealPhotoQuota.self, from: Data(#"{"tier":"free","limit":3,"remaining":2,"window":"week","nextAt":null}"#.utf8))
        #expect(open == quota("free", remaining: 2))
        let spent = try JSONDecoder().decode(V1MealPhotoQuota.self, from: Data(#"{"tier":"pro","limit":20,"remaining":0,"window":"day","nextAt":"2026-12-21T07:30:00.000Z"}"#.utf8))
        #expect(spent.nextAt == APIDate.instant("2026-12-21T07:30:00.000Z"))
        #expect(!spent.isFree)
    }

    @Test func anAnswerFromAnOlderServerStillDecodes() throws {
        let json = #"{"items":[{"name":"Riz","grams":150,"kcal":195,"protein":4,"carbs":42,"fat":0,"per100g":{"kcal":130,"protein":2.7,"carbs":28,"fat":0.3},"product":null,"match":null}]}"#
        let answer = try JSONDecoder().decode(V1DescribedFoodList.self, from: Data(json.utf8))
        #expect(answer.photoQuota == nil)
        #expect(answer.reading == nil)
        #expect(answer.items.first?.source == nil)
        // No source told: the food reads as before, an estimate no table knows.
        let food = DescribedFoodLine(from: try #require(answer.items.first))
        #expect(food.matchCaption == "Estimation (sans note)")
        #expect(food.needsCheck)
    }

    @Test func anAnswerCarriesTheAllowanceTheReadingAndEachFoodsSource() throws {
        let json = """
        {"dishes":[{"name":"Riz","items":[{"name":"Riz","grams":150,"kcal":195,"protein":4,"carbs":42,"fat":0,
          "per100g":{"kcal":130,"protein":2.7,"carbs":28,"fat":0.3},"source":"ciqual","confidence":"low",
          "alternatives":[{"name":"Riz complet","per100g":{"kcal":123,"protein":2.9,"carbs":25,"fat":1},"source":"ciqual"}]}]}],
         "items":[],"photoQuota":{"tier":"pro","limit":20,"remaining":19,"window":"day","nextAt":null},
         "reading":{"sentences":["Ce repas couvre 12 % de ton énergie du jour."]}}
        """
        let answer = try JSONDecoder().decode(V1DescribedFoodList.self, from: Data(json.utf8))
        #expect(answer.photoQuota?.remaining == 19)
        #expect(answer.reading?.sentences == ["Ce repas couvre 12 % de ton énergie du jour."])
        let food = try #require(answer.asDishes.first?.items.first)
        #expect(food.source == "ciqual")
        #expect(food.confidence == "low")
        #expect(food.alternatives?.map(\.name) == ["Riz complet"])
    }

    @Test func aSpentAllowanceAndWordsBelowProAreReadFromTheBody() {
        let cap = Data(#"{"error":"Tu as utilisé tes 3 photos de la semaine.","code":"photo_cap","photoQuota":{"tier":"free","limit":3,"remaining":0,"window":"week","nextAt":"2026-12-24T09:00:00.000Z"}}"#.utf8)
        let refusal = FoodLogClient.describeRefusal(status: 429, body: cap) as? FoodDescribeRefusal
        #expect(refusal?.message == "Tu as utilisé tes 3 photos de la semaine.")
        #expect(refusal?.photoQuota == quota("free", remaining: 0, nextAt: "2026-12-24T09:00:00.000Z"))

        let words = Data(#"{"error":"Décrire un repas est réservé à SharpIt Pro.","code":"pro_required"}"#.utf8)
        #expect(FoodLogClient.describeRefusal(status: 403, body: words) as? SharpitAPIError == .proRequired)
        #expect(FoodLogClient.describeRefusal(status: 403, body: Data(#"{"error":"pro_required"}"#.utf8)) as? SharpitAPIError == .proRequired)
        // Any other 403 (the AI-processing consent) keeps its sentence.
        let consent = Data(#"{"error":"Active le traitement par l'IA."}"#.utf8)
        #expect(FoodLogClient.describeRefusal(status: 403, body: consent) as? SharpitAPIError == .message("Active le traitement par l'IA."))
    }

    // MARK: The count, before sending

    @Test func aFreeAthleteReadsWhatIsLeftOfTheWeek() {
        #expect(line(quota("free", remaining: 3)) == "3 photos restantes cette semaine")
        #expect(line(quota("free", remaining: 2)) == "2 photos restantes cette semaine")
        #expect(line(quota("free", remaining: 1)) == "1 photo restante cette semaine")
    }

    @Test func aProAthleteReadsNothingUntilThreeRemainToday() {
        #expect(line(quota("pro", remaining: 20)) == nil)
        #expect(line(quota("pro", remaining: 4)) == nil)
        #expect(line(quota("pro", remaining: 3)) == "3 photos restantes aujourd'hui")
        #expect(line(quota("pro", remaining: 1)) == "1 photo restante aujourd'hui")
    }

    @Test func theNextPhotoIsNamedByItsDayInTheAthletesCalendar() {
        func day(_ instant: String) -> String {
            MealPhotoAllowanceReadout.nextDay(APIDate.instant(instant)!, now: now, calendar: paris, locale: french)
        }
        #expect(day("2026-12-20T17:30:00.000Z") == "aujourd'hui à 18:30")
        // 23:30 UTC on Sunday is already Monday in Paris.
        #expect(day("2026-12-20T23:30:00.000Z") == "demain")
        #expect(day("2026-12-24T09:00:00.000Z") == "jeudi")
        #expect(line(quota("free", remaining: 0, nextAt: "2026-12-24T09:00:00.000Z")) == "Prochaine photo jeudi")
    }

    @Test func aSpentWeekNamesTheDayAndNeverAFigureItWasNotGiven() {
        let message = MealPhotoAllowanceReadout.capMessage(
            quota("free", remaining: 0, nextAt: "2026-12-24T09:00:00.000Z"), now: now, calendar: paris, locale: french
        )
        #expect(message.hasPrefix("Tu as utilisé tes 3 photos de la semaine, la prochaine s'ouvre jeudi."))
        #expect(!message.contains("20"))
        #expect(MealPhotoAllowanceReadout.capMessage(quota("free", remaining: 0)).hasPrefix("Tu as utilisé tes 3 photos de la semaine."))
    }

    // MARK: The store


    @Test func theAllowanceIsSpentOnlyUntilTheNextPhotoOpens() {
        let allowance = MealPhotoAllowance(client: FoodLogClient(), tokenProvider: { "t" })
        // Not read yet: the camera opens and the server decides.
        #expect(!allowance.isSpent(now: now))
        allowance.update(quota("free", remaining: 0, nextAt: "2026-12-24T09:00:00.000Z"))
        #expect(allowance.isSpent(now: now))
        #expect(!allowance.isSpent(now: APIDate.instant("2026-12-24T09:00:01.000Z")!))
        // A failed read answers no allowance: the count stays as it was.
        allowance.update(nil)
        #expect(allowance.quota?.remaining == 0)
        allowance.update(quota("free", remaining: 2))
        #expect(!allowance.isSpent(now: now))
    }

    @Test func aTierChangeForgetsTheOtherTiersCount() async {
        // No session: the read fails before any request leaves.
        let allowance = MealPhotoAllowance(
            client: FoodLogClient(), tokenProvider: { throw SharpitAPIError.transport },
            quota: quota("free", remaining: 0, nextAt: "2026-12-24T09:00:00.000Z")
        )
        #expect(allowance.isSpent(now: now))
        // Unread, the Free week's spent count is not kept: the camera opens, the server decides.
        await allowance.reload()
        #expect(allowance.quota == nil)
        #expect(!allowance.isSpent(now: now))
    }

    // MARK: The describe page's decisions

    @Test func aFreePhotoGoesWithoutTheWordsThePageWasOpenedOn() throws {
        let sent = FoodDescribeFlow.sentWords("salade, poulet", isPro: false)
        let data = try FoodLogClient.describeBody(sent, photo: Data([1, 2, 3]), country: "FR")
        let body = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        #expect(body["description"] == nil)
        #expect(body["photo"] != nil)
        #expect(FoodDescribeFlow.sentWords("salade, poulet", isPro: true) == "salade, poulet")
    }

    @Test func aFailedPhotoNeverOffersWordsBelowPro() {
        #expect(FoodDescribeFlow.failedPhotoStep(isPro: false, refused: false) == .retry)
        #expect(FoodDescribeFlow.failedPhotoStep(isPro: false, refused: true) == .anotherPhoto)
        #expect(FoodDescribeFlow.failedPhotoStep(isPro: true, refused: false) == .retry)
        #expect(FoodDescribeFlow.failedPhotoStep(isPro: true, refused: true) == .words)
    }

    @Test func refiningNeverTradesAReadForARefusal() {
        // A re-read counts as a photo: not offered once the allowance is spent; words always are.
        #expect(!FoodDescribeFlow.offersRefine(hasPhoto: true, photoSpent: true))
        #expect(FoodDescribeFlow.offersRefine(hasPhoto: true, photoSpent: false))
        #expect(FoodDescribeFlow.offersRefine(hasPhoto: false, photoSpent: true))
        // A re-read that fails returns to the read kept.
        #expect(FoodDescribeFlow.keepsReview(hasPhoto: true, hasRead: true))
        #expect(!FoodDescribeFlow.keepsReview(hasPhoto: true, hasRead: false))
        #expect(!FoodDescribeFlow.keepsReview(hasPhoto: false, hasRead: true))
    }

    // MARK: Sources, confidence, alternatives

    private func food(source: String?, confidence: String? = nil, alternatives: [V1DescribedFoodAlternative]? = nil) -> V1DescribedFood {
        V1DescribedFood(
            name: "Riz blanc", grams: 150, kcal: 195, protein: 4, carbs: 42, fat: 0,
            per100g: .init(kcal: 130, protein: 2.7, carbs: 28, fat: 0.3),
            source: source, confidence: confidence, alternatives: alternatives
        )
    }

    @Test func everyFoodNamesItsSourceInPlainWords() {
        let words = ["ciqual": "Table Ciqual", "product": "Open Food Facts", "eaten": "Déjà mangé", "own": "Ton aliment", "menu": "Donnée de l’enseigne", "estimate": "Estimation"]
        for (source, label) in words {
            #expect(DescribedFoodLine(from: food(source: source)).matchCaption == label)
        }
        // What `match` already says is kept: the catalogue's name, a chain's country.
        func matched(_ match: String, confidence: String? = nil) -> String? {
            DescribedFoodLine(from: V1DescribedFood(
                name: "Yaourt nature", grams: 125, kcal: 80, protein: 5, carbs: 6, fat: 4,
                per100g: .init(kcal: 64, protein: 4, carbs: 4.8, fat: 3.2), match: match, source: match, confidence: confidence
            )).matchCaption
        }
        #expect(matched("product", confidence: "medium") == "Open Food Facts · à vérifier")
        #expect(matched("own") == "Tes aliments")
        // A source this version does not know reads as none told.
        #expect(DescribedFoodLine(from: food(source: "lab")).source == nil)
    }

    @Test func onlyAnUnsureReadOrAnEstimateIsToCheck() {
        #expect(!DescribedFoodLine(from: food(source: "ciqual")).needsCheck)
        #expect(!DescribedFoodLine(from: food(source: "ciqual", confidence: "high")).needsCheck)
        #expect(DescribedFoodLine(from: food(source: "estimate")).needsCheck)
        let unsure = DescribedFoodLine(from: food(source: "ciqual", confidence: "medium"))
        #expect(unsure.needsCheck)
        #expect(unsure.matchCaption == "Table Ciqual · à vérifier")
    }

    @Test func alternativesAreOfferedOnlyWhenUnsureAndTwoAtMost() {
        let others = ["Riz complet", "Semoule", "Quinoa"].map {
            V1DescribedFoodAlternative(name: $0, per100g: .init(kcal: 123, protein: 2.9, carbs: 25, fat: 1), source: "ciqual")
        }
        #expect(DescribedFoodLine(from: food(source: "ciqual", confidence: "high", alternatives: others)).alternatives.isEmpty)
        #expect(DescribedFoodLine(from: food(source: "ciqual", confidence: "low", alternatives: others)).alternatives.map(\.name) == ["Riz complet", "Semoule"])
    }

    @Test func choosingAnAlternativeSwapsTheValuesKeepsTheGramsAndCanBeUndone() throws {
        let other = V1DescribedFoodAlternative(name: "Riz complet", per100g: .init(kcal: 123, protein: 2.9, carbs: 25, fat: 1), source: "ciqual")
        var line = DescribedFoodLine(from: food(source: "estimate", confidence: "low", alternatives: [other]), isPhotoEstimate: true)
        line.choose(try #require(line.alternatives.first))
        #expect(line.name == "Riz complet")
        #expect(line.per100g.kcal == 123)
        #expect(line.gramsText == "150")
        #expect(line.source == .ciqual)
        // The athlete's choice is the check.
        #expect(!line.needsCheck)
        #expect(line.alternatives.map(\.name) == ["Riz blanc"])
        #expect(DescribedFoodLine.alternativeCaption(line.alternatives[0]) == "Estimation · 130 kcal/100 g")

        line.choose(try #require(line.alternatives.first))
        #expect(line.name == "Riz blanc")
        #expect(line.per100g.kcal == 130)
        #expect(line.source == .estimate)
    }

    @Test func theCoachReadingHoldsOnlyForAMealEatenTodayNearNow() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Paris")!
        let now = calendar.date(from: DateComponents(year: 2026, month: 12, day: 20, hour: 12, minute: 30))!
        let today = TrainingDayId.today(in: calendar, now: now)
        let yesterday = TrainingDayId.today(in: calendar, now: now.addingTimeInterval(-86_400))
        #expect(MealPhotoReadingRule.applies(trainingDayId: today, eatenMinute: nil, now: now, calendar: calendar))
        #expect(MealPhotoReadingRule.applies(trainingDayId: today, eatenMinute: 12 * 60, now: now, calendar: calendar))
        #expect(MealPhotoReadingRule.applies(trainingDayId: today, eatenMinute: 14 * 60, now: now, calendar: calendar))
        #expect(!MealPhotoReadingRule.applies(trainingDayId: today, eatenMinute: 8 * 60, now: now, calendar: calendar))
        #expect(!MealPhotoReadingRule.applies(trainingDayId: yesterday, eatenMinute: nil, now: now, calendar: calendar))
    }
}

