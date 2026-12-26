import Foundation

/// Why a food-log call failed beyond the shared `SharpitAPIError` causes.
nonisolated enum FoodLogError: Error, Equatable, LocalizedError {
    /// The entry or the food is gone (deleted elsewhere, or never this athlete's).
    case notFound
    /// Open Food Facts did not answer the server.
    case openFoodFactsUnavailable
    var errorDescription: String? {
        switch self {
        case .notFound: String(localized: "Cet aliment n'existe plus.")
        case .openFoodFactsUnavailable: String(localized: "Open Food Facts ne répond pas. Réessaie dans un instant.")
        }
    }
}

/// The in-app food log: the day's entries, the foods to pick from and the athlete's targets.
nonisolated protocol FoodLogServing: Sendable {
    func day(trainingDayId: String, token: String) async throws -> V1FoodLogDay
    func add(_ draft: FoodLogDraft, token: String) async throws -> V1FoodLogEntry
    /// Several entries in one transaction (a described meal validated whole): all stored or none,
    /// answered in the drafts' order.
    /// `groupLabel` logs the foods as one named meal (SHARPIT ADR-134).
    func add(_ drafts: [FoodLogDraft], groupLabel: String?, token: String) async throws -> [V1FoodLogEntry]
    func deleteGroup(id: String, token: String) async throws
    func update(entryId: String, _ change: FoodLogEntryChange, token: String) async throws -> V1FoodLogEntry
    func delete(entryId: String, token: String) async throws
    func search(_ query: String, token: String) async throws -> V1FoodSearchResults
    /// Nil when Open Food Facts does not know the code.
    func product(barcode: String, token: String) async throws -> V1FoodProduct?
    func createCustomFood(_ draft: FoodCustomDraft, token: String) async throws -> V1FoodProduct
    /// The athlete's own foods, to pick, edit or delete.
    func ownFoods(token: String) async throws -> [V1FoodProduct]
    /// Entries already logged keep the nutrients they were logged with.
    func updateCustomFood(id: String, _ draft: FoodCustomDraft, token: String) async throws -> V1FoodProduct
    func deleteCustomFood(id: String, token: String) async throws
    func setTargets(_ targets: V1NutritionTargets, trainingDayId: String, token: String) async throws -> V1NutritionTargets
    /// Marks a meal skipped on purpose, or clears the mark (SHARPIT ADR-113); answers the day's skipped meals.
    func setSkipped(_ meal: FoodLogMeal, skipped: Bool, trainingDayId: String, token: String) async throws -> [FoodLogMeal]
    /// A meal (or, without `meal`, a whole day) logged again into another day (SHARPIT ADR-071).
    /// Answers the entries written — none when the source was empty.
    func copy(from fromDayId: String, meal: FoodLogMeal?, to toDayId: String, token: String) async throws -> [V1FoodLogEntry]
    func savedMeals(token: String) async throws -> [V1SavedMeal]
    /// Keeps a logged meal under a name.
    /// `groupId` keeps only the foods of one named meal (SHARPIT ADR-134).
    func saveMeal(name: String, trainingDayId: String, meal: FoodLogMeal, groupId: String?, token: String) async throws -> V1SavedMeal
    func deleteSavedMeal(id: String, token: String) async throws
    func logSavedMeal(id: String, trainingDayId: String, meal: FoodLogMeal, token: String) async throws -> [V1FoodLogEntry]
    /// Creates a recipe, or replaces one's ingredients when `id` is given; entries keep their values.
    func saveRecipe(id: String?, _ draft: FoodRecipeDraft, token: String) async throws -> V1FoodProduct
    /// Pro: a meal told in words, photographed (a JPEG from `CoachPhoto.prepared`), or both →
    /// estimated foods (name, grams, per-100 g macros). The photo is read and never stored.
    /// Below Pro a photo alone is read within the week's allowance; words stay Pro. The answer
    /// carries the allowance left and, with Pro, the coach's reading (`docs/adr/0080`).
    func describeMeal(_ description: String, photo: Data?, token: String) async throws -> V1DescribedFoodList
    /// The same read, told as it goes; answers the last word on the meal. `ahead`: begun while the
    /// athlete writes, which the server counts apart.
    func followMeal(_ description: String, photo: Data?, ahead: Bool, token: String, onProgress: @MainActor @Sendable (MealReadProgress) -> Void) async throws -> V1DescribedFoodList
    /// The meal photos left in the athlete's window. Reading it spends nothing.
    func photoQuota(token: String) async throws -> V1MealPhotoQuota
}

extension FoodLogServing {
    func followMeal(_ description: String, photo: Data?, ahead _: Bool, token: String, onProgress _: @MainActor @Sendable (MealReadProgress) -> Void) async throws -> V1DescribedFoodList {
        try await describeMeal(description, photo: photo, token: token)
    }
}

/// A describe refusal that sending the same meal again cannot change: no meal seen on the photo
/// (422), the photo allowance spent (429, `photo_cap`, with the allowance as it stands). The page
/// offers words — or, below Pro, the day the next photo opens — instead of « Réessayer ».
nonisolated struct FoodDescribeRefusal: LocalizedError, Equatable {
    let message: String
    var photoQuota: V1MealPhotoQuota?
    var errorDescription: String? { message }
}

actor FoodLogClient: FoodLogServing {
    private nonisolated static let path = "/api/v1/food-log"

    private let session: URLSession
    private let baseURL: URL

    init(session: URLSession = .shared, baseURL: URL = APIConfiguration.baseURL) {
        self.session = session
        self.baseURL = baseURL
    }

    func day(trainingDayId: String, token: String) async throws -> V1FoodLogDay {
        let request = try request(
            Self.path, method: "GET", query: [URLQueryItem(name: "trainingDayId", value: trainingDayId)], token: token
        )
        return try decode(V1FoodLogDay.self, from: try await send(request))
    }

    func add(_ draft: FoodLogDraft, token: String) async throws -> V1FoodLogEntry {
        var request = try request(Self.path, method: "POST", token: token)
        request.httpBody = try Self.body(for: draft)
        return try decode(V1FoodLogEntryEnvelope.self, from: try await send(request)).entry
    }

    func add(_ drafts: [FoodLogDraft], groupLabel: String?, token: String) async throws -> [V1FoodLogEntry] {
        var request = try request("\(Self.path)/entries/batch", method: "POST", token: token)
        request.httpBody = try JSONSerialization.data(withJSONObject: Self.batchPayload(drafts, groupLabel: groupLabel))
        return try decode(V1FoodLogEntryList.self, from: try await send(request)).entries
    }

    /// The batch's body: its entries, and the meal's name when they are logged as one.
    static func batchPayload(_ drafts: [FoodLogDraft], groupLabel: String?) -> [String: Any] {
        var body: [String: Any] = ["entries": drafts.map(payload(for:))]
        if let groupLabel {
            var group = ["label": groupLabel]
            if let id = drafts.first?.groupId { group["id"] = id }
            body["group"] = group
        }
        return body
    }

    func deleteGroup(id: String, token: String) async throws {
        _ = try await send(try request("\(Self.path)/groups/\(id)", method: "DELETE", token: token))
    }

    func update(entryId: String, _ change: FoodLogEntryChange, token: String) async throws -> V1FoodLogEntry {
        var request = try request("\(Self.path)/\(entryId)", method: "PATCH", token: token)
        request.httpBody = try Self.body(for: change)
        return try decode(V1FoodLogEntryEnvelope.self, from: try await send(request)).entry
    }

    func delete(entryId: String, token: String) async throws {
        _ = try await send(try request("\(Self.path)/\(entryId)", method: "DELETE", token: token))
    }

    func search(_ query: String, token: String) async throws -> V1FoodSearchResults {
        let request = try request(
            "\(Self.path)/foods", method: "GET", query: [URLQueryItem(name: "q", value: query)], token: token
        )
        return try decode(V1FoodSearchResults.self, from: try await send(request))
    }

    func product(barcode: String, token: String) async throws -> V1FoodProduct? {
        let request = try request("\(Self.path)/foods/barcode/\(barcode)", method: "GET", token: token)
        do {
            return try decode(V1FoodProductEnvelope.self, from: try await send(request)).product
        } catch FoodLogError.notFound {
            return nil
        }
    }

    func createCustomFood(_ draft: FoodCustomDraft, token: String) async throws -> V1FoodProduct {
        var request = try request("\(Self.path)/foods", method: "POST", token: token)
        request.httpBody = try Self.body(for: draft)
        return try decode(V1FoodProductEnvelope.self, from: try await send(request)).product
    }

    func ownFoods(token: String) async throws -> [V1FoodProduct] {
        let request = try request("\(Self.path)/foods/mine", method: "GET", token: token)
        return try decode(V1FoodProductList.self, from: try await send(request)).foods
    }

    func updateCustomFood(id: String, _ draft: FoodCustomDraft, token: String) async throws -> V1FoodProduct {
        var request = try request("\(Self.path)/foods/\(id)", method: "PATCH", token: token)
        request.httpBody = try Self.body(for: draft)
        return try decode(V1FoodProductEnvelope.self, from: try await send(request)).product
    }

    func deleteCustomFood(id: String, token: String) async throws {
        _ = try await send(try request("\(Self.path)/foods/\(id)", method: "DELETE", token: token))
    }

    func setTargets(_ targets: V1NutritionTargets, trainingDayId: String, token: String) async throws -> V1NutritionTargets {
        var request = try request(
            "\(Self.path)/targets", method: "PUT", query: [URLQueryItem(name: "trainingDayId", value: trainingDayId)], token: token
        )
        request.httpBody = try Self.body(for: targets)
        return try decode(V1NutritionTargetsEnvelope.self, from: try await send(request)).targets
    }

    func setSkipped(_ meal: FoodLogMeal, skipped: Bool, trainingDayId: String, token: String) async throws -> [FoodLogMeal] {
        var request = try request("\(Self.path)/skipped", method: "PUT", token: token)
        request.httpBody = try JSONSerialization.data(withJSONObject: [
            "trainingDayId": trainingDayId, "meal": meal.rawValue, "skipped": skipped,
        ])
        return try decode(V1FoodLogSkippedMeals.self, from: try await send(request)).skippedMeals
    }

    // MARK: Saved meals and recipes

    func copy(from fromDayId: String, meal: FoodLogMeal?, to toDayId: String, token: String) async throws -> [V1FoodLogEntry] {
        var payload: [String: Any] = ["fromTrainingDayId": fromDayId, "toTrainingDayId": toDayId]
        if let meal { payload["fromMeal"] = meal.rawValue }
        var request = try request("\(Self.path)/copy", method: "POST", token: token)
        request.httpBody = try JSONSerialization.data(withJSONObject: payload)
        return try decode(V1FoodLogEntryList.self, from: try await send(request)).entries
    }

    func savedMeals(token: String) async throws -> [V1SavedMeal] {
        let request = try request("\(Self.path)/meals", method: "GET", token: token)
        return try decode(V1SavedMealList.self, from: try await send(request)).meals
    }

    /// The server refuses an empty meal with its own words (`Ce repas est vide`).
    func saveMeal(name: String, trainingDayId: String, meal: FoodLogMeal, groupId: String?, token: String) async throws -> V1SavedMeal {
        var request = try request("\(Self.path)/meals", method: "POST", token: token)
        var body = ["name": name, "trainingDayId": trainingDayId, "meal": meal.rawValue]
        if let groupId { body["groupId"] = groupId }
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        return try decode(V1SavedMealEnvelope.self, from: try await send(request)).meal
    }

    func deleteSavedMeal(id: String, token: String) async throws {
        _ = try await send(try request("\(Self.path)/meals/\(id)", method: "DELETE", token: token))
    }

    func logSavedMeal(id: String, trainingDayId: String, meal: FoodLogMeal, token: String) async throws -> [V1FoodLogEntry] {
        var request = try request("\(Self.path)/meals/\(id)/log", method: "POST", token: token)
        request.httpBody = try JSONSerialization.data(withJSONObject: [
            "trainingDayId": trainingDayId, "meal": meal.rawValue,
        ])
        return try decode(V1FoodLogEntryList.self, from: try await send(request)).entries
    }

    func saveRecipe(id: String?, _ draft: FoodRecipeDraft, token: String) async throws -> V1FoodProduct {
        var request = try request(
            id.map { "\(Self.path)/recipes/\($0)" } ?? "\(Self.path)/recipes",
            method: id == nil ? "POST" : "PUT",
            token: token
        )
        request.httpBody = try Self.body(for: draft)
        return try decode(V1FoodProductEnvelope.self, from: try await send(request, readsRefusal: true)).product
    }

    func describeMeal(_ description: String, photo: Data?, token: String) async throws -> V1DescribedFoodList {
        var request = try request("\(Self.path)/describe", method: "POST", token: token)
        // The region tells the server which country's menu a chain's food is read on (ADR-179).
        request.httpBody = try Self.describeBody(description, photo: photo, country: Locale.current.region?.identifier)
        return try decode(V1DescribedFoodList.self, from: try await sendDescribe(request))
    }

    func followMeal(_ description: String, photo: Data?, ahead: Bool, token: String, onProgress: @MainActor @Sendable (MealReadProgress) -> Void) async throws -> V1DescribedFoodList {
        var request = try request("\(Self.path)/describe", method: "POST", token: token)
        request.setValue("text/event-stream, application/json", forHTTPHeaderField: "Accept")
        request.httpBody = try Self.describeBody(description, photo: photo, country: Locale.current.region?.identifier, ahead: ahead)
        let (bytes, response): (URLSession.AsyncBytes, URLResponse)
        do {
            (bytes, response) = try await session.bytes(for: request)
        } catch is URLError {
            try Task.checkCancellation()
            throw SharpitAPIError.transport
        }
        let http = response as? HTTPURLResponse, status = http?.statusCode ?? 0
        // A refusal before the read, or a server that does not tell the read, answers in one piece.
        guard status == 200, http?.value(forHTTPHeaderField: "Content-Type")?.contains("text/event-stream") == true else {
            var body = Data()
            for try await byte in bytes { body.append(byte) }
            if let refusal = Self.describeRefusal(status: status, body: body) { throw refusal }
            try Self.check(status: status)
            return try decode(V1DescribedFoodList.self, from: body)
        }
        var meal: V1DescribedFoodList?
        do {
            for try await line in bytes.lines where line.hasPrefix("data:") {
                switch try decode(V1MealReadEvent.self, from: Data(line.dropFirst(5).utf8)).content {
                case .progress(let progress):
                    if case .meal(let read) = progress { meal = read }
                    await onProgress(progress)
                case .failure(let message, let status):
                    throw Self.describeRefusal(status: status, body: try JSONEncoder().encode(["error": message])) ?? SharpitAPIError.message(message)
                case .unknown: break
                }
            }
        } catch is URLError {
            // Cut while it was read: not `transport`, which sends the meal again and pays for it twice.
            try Task.checkCancellation()
            throw SharpitAPIError.server
        }
        guard let meal else { throw SharpitAPIError.server }
        return meal
    }

    func photoQuota(token: String) async throws -> V1MealPhotoQuota {
        try decode(V1MealPhotoQuota.self, from: try await send(try request("\(Self.path)/photo-quota", method: "GET", token: token)))
    }

    // MARK: Bodies

    /// Words the server would refuse (under 3 characters) are left out beside a photo, which
    /// stands on its own; the photo goes as the data URL a coach turn carries.
    nonisolated static func describeBody(_ description: String, photo: Data?, country: String?, ahead: Bool = false) throws -> Data {
        var payload: [String: Any] = [:]
        if photo == nil || description.count >= 3 { payload["description"] = description }
        if let photo { payload["photo"] = CoachPhoto.dataURL(photo) }
        if let country { payload["country"] = country }
        if ahead { payload["ahead"] = true }
        return try JSONSerialization.data(withJSONObject: payload)
    }

    /// Nil cooked weight and servings go out as JSON null: the dish weighs its raw ingredients.
    nonisolated static func body(for draft: FoodRecipeDraft) throws -> Data {
        let payload: [String: Any] = [
            "name": draft.name,
            "ingredients": draft.ingredients.map { ["productId": $0.productId, "grams": $0.grams] as [String: Any] },
            "cookedGrams": draft.cookedGrams ?? NSNull(),
            "servings": draft.servings ?? NSNull(),
        ]
        return try JSONSerialization.data(withJSONObject: payload)
    }

    /// Exactly one of `productId` and `quick`, as the server requires.
    nonisolated static func body(for draft: FoodLogDraft) throws -> Data {
        try JSONSerialization.data(withJSONObject: payload(for: draft))
    }

    nonisolated static func payload(for draft: FoodLogDraft) -> [String: Any] {
        var payload: [String: Any] = [
            "trainingDayId": draft.trainingDayId,
            "meal": draft.meal.rawValue,
            "grams": draft.grams,
        ]
        if let id = draft.id { payload["id"] = id }
        if let minute = draft.eatenMinute { payload["eatenMinute"] = minute }
        switch draft.source {
        case .product(let product):
            payload["productId"] = product.id
        case .quick(let quick):
            payload["quick"] = [
                "name": quick.name,
                "kcal": quick.kcal,
                "protein": quick.protein ?? 0,
                "carbs": quick.carbs ?? 0,
                "fat": quick.fat ?? 0,
            ] as [String: Any]
        }
        return payload
    }

    /// Only the fields that change: an absent key leaves the server's value.
    nonisolated static func body(for change: FoodLogEntryChange) throws -> Data {
        var payload: [String: Any] = [:]
        if let grams = change.grams { payload["grams"] = grams }
        if let meal = change.meal { payload["meal"] = meal.rawValue }
        if let minute = change.eatenMinute { payload["eatenMinute"] = minute }
        return try JSONSerialization.data(withJSONObject: payload)
    }

    /// Nil optional values go out as JSON null: the server stores them as "not given".
    nonisolated static func body(for draft: FoodCustomDraft) throws -> Data {
        let payload: [String: Any] = [
            "name": draft.name,
            "brand": draft.brand ?? NSNull(),
            "kcalPer100g": draft.kcalPer100g,
            "proteinPer100g": draft.proteinPer100g,
            "carbsPer100g": draft.carbsPer100g,
            "fatPer100g": draft.fatPer100g,
            "fiberPer100g": draft.fiberPer100g ?? NSNull(),
            "sugarPer100g": draft.sugarPer100g ?? NSNull(),
            "saltPer100g": draft.saltPer100g ?? NSNull(),
            "saturatedFatPer100g": draft.saturatedFatPer100g ?? NSNull(),
            "servingGrams": draft.servingGrams ?? NSNull(),
        ]
        return try JSONSerialization.data(withJSONObject: payload)
    }

    /// In grams every target is sent, nil as JSON null, so a cleared field clears on the server.
    /// In percent only the energy and the three shares go out: the server derives the grams.
    nonisolated static func body(for targets: V1NutritionTargets) throws -> Data {
        var payload: [String: Any] = ["mode": targets.mode.rawValue, "kcal": targets.kcal ?? NSNull()]
        switch targets.mode {
        case .grams:
            payload["proteinG"] = targets.proteinG ?? NSNull()
            payload["carbsG"] = targets.carbsG ?? NSNull()
            payload["fatG"] = targets.fatG ?? NSNull()
        case .percent:
            payload["proteinPct"] = targets.proteinPct ?? NSNull()
            payload["carbsPct"] = targets.carbsPct ?? NSNull()
            payload["fatPct"] = targets.fatPct ?? NSNull()
        }
        return try JSONSerialization.data(withJSONObject: payload)
    }

    // MARK: Transport

    private func request(_ path: String, method: String, query: [URLQueryItem] = [], token: String) throws -> URLRequest {
        guard var components = URLComponents(url: baseURL.appending(path: path), resolvingAgainstBaseURL: false) else {
            throw SharpitAPIError.server
        }
        if !query.isEmpty { components.queryItems = query }
        guard let url = components.url else { throw SharpitAPIError.server }
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if method != "GET" && method != "DELETE" {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        return request
    }

    /// `readsRefusal`: a 400 carries `{ error }` in French, meant for the athlete.
    private func send(_ request: URLRequest, readsRefusal: Bool = false) async throws -> Data {
        let data: Data
        let response: URLResponse
        (data, response) = try await session.sharpitData(for: request)
        // A food entry changes that day's nutrition and Résumé, past days included.
        if request.httpMethod != "GET" { DayReadCache.shared.expireAll() }
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        if readsRefusal, status == 400, let refusal = Self.refusal(in: data) {
            throw SharpitAPIError.message(refusal)
        }
        try Self.check(status: status)
        return data
    }

    /// Describe surfaces Pro / consent / validation / budget / photo-cap errors as French `{ error }` bodies.
    private func sendDescribe(_ request: URLRequest) async throws -> Data {
        let data: Data
        let response: URLResponse
        (data, response) = try await session.sharpitData(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        if let refusal = Self.describeRefusal(status: status, body: data) { throw refusal }
        try Self.check(status: status)
        return data
    }

    /// 402 a spent budget, 422 a photo with no meal on it, 429 the day's photo cap.
    nonisolated static let describeRefusals: Set<Int> = [400, 402, 403, 422, 429, 503]

    /// The server's sentence as the error describe throws: final for 422 and 429, which the same
    /// meal sent again can only meet again. A 429 `photo_cap` carries the allowance; a 403
    /// `pro_required` (words below Pro) is the Pro refusal every screen reads, not a sentence.
    nonisolated static func describeRefusal(status: Int, body: Data) -> (any Error)? {
        guard describeRefusals.contains(status) else { return nil }
        let object = (try? JSONSerialization.jsonObject(with: body)) as? [String: Any]
        let code = object?["code"] as? String
        if status == 403, code == "pro_required" || SharpitAPIError.isProRequired(body) { return SharpitAPIError.proRequired }
        guard let sentence = refusal(in: body) else { return nil }
        guard [422, 429].contains(status) else { return SharpitAPIError.message(sentence) }
        let quota = code == "photo_cap" ? object?["photoQuota"].flatMap(Self.photoQuota(in:)) : nil
        return FoodDescribeRefusal(message: sentence, photoQuota: quota)
    }

    private nonisolated static func photoQuota(in object: Any) -> V1MealPhotoQuota? {
        guard let data = try? JSONSerialization.data(withJSONObject: object) else { return nil }
        return try? JSONDecoder().decode(V1MealPhotoQuota.self, from: data)
    }

    nonisolated static func refusal(in data: Data) -> String? {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let text = (object["error"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
              !text.isEmpty
        else { return nil }
        return text
    }

    nonisolated static func check(status: Int) throws {
        switch status {
        case 200...299: return
        case 400: throw SharpitAPIError.badRequest
        case 401, 403: throw SharpitAPIError.unauthorized
        case 404: throw FoodLogError.notFound
        case 429: throw SharpitAPIError.rateLimited
        case 503: throw FoodLogError.openFoodFactsUnavailable
        default: throw SharpitAPIError.server
        }
    }

    private func decode<Payload: Decodable>(_ type: Payload.Type, from data: Data) throws -> Payload {
        do {
            return try JSONDecoder().decode(type, from: data)
        } catch {
            throw SharpitAPIError.server
        }
    }
}
