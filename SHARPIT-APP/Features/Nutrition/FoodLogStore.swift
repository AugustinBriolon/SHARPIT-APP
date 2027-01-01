import Foundation
import Observation
import SwiftData
import SwiftUI

/// One training day of the in-app food log (SHARPIT ADR-061): its entries by meal, the
/// athlete's targets and the foods logged lately.
///
/// A write never makes the athlete wait: the change shows on the tap and goes out behind,
/// through `SharpitRetry`. One that fails for good is put back and said in the app's toast,
/// since the sheet it came from is closed by then. Every write the server takes rebuilds the
/// day there, so `onChange` reads `/api/v1/nutrition` again for the totals rather than adding
/// them up here.
@MainActor
@Observable
final class FoodLogStore {
    enum Phase: Equatable {
        case loading
        case ready
        case failed(String)
    }

    /// Why the day could not be read.
    var failure: String? { if case .failed(let message) = phase { message } else { nil } }

    /// One meal of the day and what was logged in it, oldest first.
    struct MealSection: Equatable, Identifiable {
        let meal: FoodLogMeal
        let entries: [V1FoodLogEntry]

        var id: FoodLogMeal { meal }
        var kcal: Double { entries.reduce(0) { $0 + $1.kcal } }
        var protein: Double { entries.reduce(0) { $0 + $1.protein } }
        var carbs: Double { entries.reduce(0) { $0 + $1.carbs } }
        var fat: Double { entries.reduce(0) { $0 + $1.fat } }
    }

    private(set) var phase: Phase = .loading
    private(set) var trainingDayId: String
    private(set) var entries: [V1FoodLogEntry] = []
    private(set) var targets: V1NutritionTargets = .none
    /// Kept on the iPhone as they change (`FoodShelf`), so a day never read still offers them.
    private(set) var usual: [V1FoodLogRecentFood] = []
    private(set) var recent: [V1FoodLogRecentFood] = [] {
        didSet { shelf?.remember(recent) }
    }
    /// Meals the athlete chose not to eat (SHARPIT ADR-113). Food logged in one clears it on the
    /// server, so `isSkipped` only trusts it while the meal is empty.
    private(set) var skippedMeals: Set<FoodLogMeal> = []
    /// The server's score of each meal and of the day (SHARPIT ADR-070), read with the entries.
    private(set) var health: V1FoodLogDayHealth?
    /// The entries each meal's score was computed on: a meal changed since shows no score until
    /// the server scored it again, never a stale one.
    private var healthBasis: [FoodLogMeal: [String]] = [:]

    let client: any FoodLogServing
    let tokenProvider: () async throws -> String
    private let onChange: @MainActor () async -> Void
    private let reportFailure: @MainActor (String) -> Void
    /// When Apple Santé is linked and nutrition write is allowed, mirror day totals.
    private let healthWriter: (any HealthWriting)?
    /// One Santé mirror at a time — overlapping replaceQuantity calls would race deletes.
    @ObservationIgnored private var mirrorChain: Task<Void, Never>?
    private let loadGate = LoadGate()
    /// Where the day's last answer is kept, so a visit paints it before the server replies.
    private let modelContext: ModelContext?
    private let shelf: FoodShelf?

    init(
        trainingDayId: String = TrainingDayId.today(now: .now),
        client: any FoodLogServing,
        tokenProvider: @escaping () async throws -> String,
        onChange: @escaping @MainActor () async -> Void = {},
        reportFailure: @escaping @MainActor (String) -> Void = { SharpitWriteFailures.shared.report($0) },
        healthWriter: (any HealthWriting)? = nil,
        modelContext: ModelContext? = nil,
        shelf: FoodShelf? = nil
    ) {
        self.modelContext = modelContext
        self.shelf = shelf
        self.trainingDayId = trainingDayId
        self.client = client
        self.tokenProvider = tokenProvider
        self.onChange = onChange
        self.reportFailure = reportFailure
        self.healthWriter = healthWriter
        paintKeptDay()
        if recent.isEmpty { recent = shelf?.recent ?? [] }
    }

    /// The four meals, always in the order a day is read, empty ones included.
    var sections: [MealSection] {
        FoodLogMeal.allCases.map { meal in
            MealSection(meal: meal, entries: entries.filter { $0.meal == meal })
        }
    }

    var hasEntries: Bool { !entries.isEmpty }

    /// A meal's score, when its entries are still the ones the server scored.
    func mealHealth(_ meal: FoodLogMeal) -> V1MealHealth? {
        guard healthBasis[meal] == Self.basis(of: entries, meal: meal) else { return nil }
        return health?.meal(meal)
    }

    /// The day's score, when no meal changed since the server scored it.
    var dayHealth: V1MealHealth? {
        let current = FoodLogMeal.allCases.allSatisfy { healthBasis[$0] == Self.basis(of: entries, meal: $0) }
        return current ? health?.day : nil
    }

    func isSkipped(_ meal: FoodLogMeal) -> Bool {
        skippedMeals.contains(meal) && !entries.contains { $0.meal == meal }
    }

    func section(_ meal: FoodLogMeal) -> MealSection {
        MealSection(meal: meal, entries: entries.filter { $0.meal == meal })
    }

    /// The weight last logged of a food, for the portion picker's presets.
    func lastGrams(of product: V1FoodProduct) -> Double? {
        recent.first { $0.product.id == product.id }?.lastGrams
    }

    /// Reads a day. Another day than the one held clears the entries first, so a day never
    /// shows under another date.
    func load(trainingDayId dayId: String, force: Bool = false) async {
        let dayChanged = dayId != trainingDayId
        if dayChanged {
            trainingDayId = dayId
            entries = []
            skippedMeals = []
            phase = .loading
            loadGate.invalidate()
            paintKeptDay()
        }
        await loadGate.run(key: dayId, force: force || dayChanged) {
            do {
                let day = try await self.client.day(trainingDayId: dayId, token: try await self.tokenProvider())
                guard dayId == self.trainingDayId else { return false }
                self.adopt(day)
                self.keep()
                return true
            } catch is CancellationError {
                return false
            } catch {
                guard dayId == self.trainingDayId, self.phase != .ready else { return false }
                self.phase = .failed(SharpitErrorGuidance.message(for: error, subject: String(localized: "Ton journal alimentaire")))
                return false
            }
        }
    }

    // MARK: Writes

    /// Shows the entry at once with its nutrients worked out here, then swaps it for the
    /// server's once it is stored.
    func add(_ draft: FoodLogDraft) async {
        var draft = draft
        let id = UUID().uuidString.lowercased()
        draft.id = id
        let pending = Self.pendingEntry(for: draft)
        entries.append(pending)
        do {
            let stored = try await SharpitRetry.run(keptAs: .change("food:\(id)")) { [draft] in
                try await client.add(draft, token: try await tokenProvider())
            }
            replace(pending.id, with: Self.keepingHealth(of: pending, in: stored))
            rememberRecent(draft, stored: stored)
            await onChange()
            await refreshHealth()
            await mirrorNutritionToAppleHealth()
        } catch is SharpitOutbox.Kept {
            replace(pending.id, with: Self.entry(pending, storedAs: id))
            await settleKept()
        } catch {
            entries.removeAll { $0.id == pending.id }
            reportFailure(Self.failureMessage(error, action: String(localized: "Aliment non ajouté")))
        }
    }

    /// Several foods at once (a described meal): all shown on the tap, sent in one request, and
    /// swapped for the server's rows in one change so the day moves once, not per food. The
    /// server stores them all or none, so a failure for good takes them all back.
    /// With a `groupLabel` they are one named meal (SHARPIT ADR-134), grouped from the tap.
    func add(_ drafts: [FoodLogDraft], groupLabel: String? = nil) async {
        guard drafts.count > 1 else {
            if let draft = drafts.first { await add(draft) }
            return
        }
        let groupId = groupLabel.map { _ in UUID().uuidString.lowercased() }
        let pendingGroup = groupId.map { "pending-\($0)" }
        let drafts = drafts.map { draft in
            var draft = draft
            draft.id = UUID().uuidString.lowercased()
            draft.groupId = groupId
            return draft
        }
        let pending = drafts.map { draft in
            var entry = Self.pendingEntry(for: draft)
            entry.groupId = pendingGroup
            entry.groupLabel = groupLabel
            return entry
        }
        entries.append(contentsOf: pending)
        let pendingIds = Set(pending.map(\.id))
        do {
            let stored = try await SharpitRetry.run(keptAs: .change("food-batch")) {
                try await client.add(drafts, groupLabel: groupLabel, token: try await tokenProvider())
            }
            // Same rows, new ids: swapped without the list animating them out and in again.
            var swap = Transaction()
            swap.disablesAnimations = true
            withTransaction(swap) {
                entries = entries.map { entry in
                    guard let index = pending.firstIndex(where: { $0.id == entry.id }), index < stored.count else { return entry }
                    return Self.keepingHealth(of: entry, in: stored[index])
                }
            }
            for (draft, entry) in zip(drafts, stored) { rememberRecent(draft, stored: entry) }
            await onChange()
            await refreshHealth()
            await mirrorNutritionToAppleHealth()
        } catch is SharpitOutbox.Kept {
            for (draft, shown) in zip(drafts, pending) {
                guard let id = draft.id else { continue }
                replace(shown.id, with: Self.entry(shown, storedAs: id, groupId: groupId))
            }
            await settleKept()
        } catch {
            entries.removeAll { pendingIds.contains($0.id) }
            reportFailure(Self.failureMessage(error, action: String(localized: "Aliments non ajoutés")))
        }
    }

    func update(_ entry: V1FoodLogEntry, _ change: FoodLogEntryChange) async {
        guard let index = entries.firstIndex(where: { $0.id == entry.id }) else { return }
        let original = entries[index]
        entries[index] = Self.applying(change, to: original)
        do {
            let stored = try await SharpitRetry.run(keptAs: .change("food:\(entry.id)")) {
                try await client.update(entryId: entry.id, change, token: try await tokenProvider())
            }
            replace(entry.id, with: Self.keepingHealth(of: original, in: stored))
            await onChange()
            await refreshHealth()
            await mirrorNutritionToAppleHealth()
        } catch is SharpitOutbox.Kept {
            await settleKept()
        } catch {
            replace(entry.id, with: original)
            reportFailure(Self.failureMessage(error, action: String(localized: "Modification non enregistrée")))
        }
    }

    func delete(_ entry: V1FoodLogEntry) async {
        guard let index = entries.firstIndex(where: { $0.id == entry.id }) else { return }
        entries.remove(at: index)
        do {
            try await SharpitRetry.run(keptAs: .change("food:\(entry.id)")) {
                try await client.delete(entryId: entry.id, token: try await tokenProvider())
            }
            await onChange()
            await refreshHealth()
            await mirrorNutritionToAppleHealth()
        } catch FoodLogError.notFound {
            // Already gone on the server: what the athlete asked for is true.
            await onChange()
            await refreshHealth()
            await mirrorNutritionToAppleHealth()
        } catch is SharpitOutbox.Kept {
            await settleKept()
        } catch {
            entries.insert(entry, at: min(index, entries.count))
            reportFailure(Self.failureMessage(error, action: String(localized: "Aliment non supprimé")))
        }
    }

    /// A named meal and its foods, gone on the tap; put back whole if the server refuses.
    func deleteGroup(_ groupId: String) async {
        let previous = entries
        entries.removeAll { $0.groupId == groupId }
        guard entries.count != previous.count else { return }
        do {
            try await SharpitRetry.run(keptAs: .change("food-group:\(groupId)")) {
                try await client.deleteGroup(id: groupId, token: try await tokenProvider())
            }
        } catch FoodLogError.notFound {
            // Already gone on the server: what the athlete asked for is true.
        } catch is SharpitOutbox.Kept {
            await settleKept()
            return
        } catch {
            entries = previous
            reportFailure(Self.failureMessage(error, action: String(localized: "Repas non supprimé")))
            return
        }
        await onChange()
        await refreshHealth()
        await mirrorNutritionToAppleHealth()
    }

    /// Marks an empty meal skipped on purpose, or clears it, so the coach's reading does not take
    /// it for a gap in the diary.
    func setSkipped(_ meal: FoodLogMeal, _ skipped: Bool) async {
        let previous = skippedMeals
        if skipped { skippedMeals.insert(meal) } else { skippedMeals.remove(meal) }
        let dayId = trainingDayId
        do {
            let stored = try await SharpitRetry.run(keptAs: .whole("skipped:\(dayId):\(meal.rawValue)")) {
                try await client.setSkipped(meal, skipped: skipped, trainingDayId: dayId, token: try await tokenProvider())
            }
            guard dayId == trainingDayId else { return }
            skippedMeals = Set(stored)
            keep()
            await onChange()
        } catch is SharpitOutbox.Kept {
            keep()
        } catch {
            skippedMeals = previous
            reportFailure(Self.failureMessage(error, action: String(localized: "Repas non mis à jour")))
        }
    }

    func setTargets(_ newTargets: V1NutritionTargets) async {
        let previous = targets
        targets = newTargets
        let dayId = trainingDayId
        do {
            let stored = try await SharpitRetry.run {
                try await client.setTargets(newTargets, trainingDayId: dayId, token: try await tokenProvider())
            }
            // The day turned while the write was out: these targets are not this day's.
            guard dayId == trainingDayId else { return }
            targets = stored
            keep()
            await onChange()
        } catch {
            targets = previous
            reportFailure(Self.failureMessage(error, action: String(localized: "Objectifs non enregistrés")))
        }
    }

    /// An own food edited from the sheet: the recent list picks it with its new values.
    func productChanged(_ product: V1FoodProduct) {
        recent = recent.map { $0.product.id == product.id ? V1FoodLogRecentFood(product: product, lastGrams: $0.lastGrams) : $0 }
        usual = usual.map { $0.product.id == product.id ? V1FoodLogRecentFood(product: product, lastGrams: $0.lastGrams) : $0 }
    }

    /// An own food deleted: it can no longer be picked. Entries logged with it stay.
    func productDeleted(_ product: V1FoodProduct) {
        recent.removeAll { $0.product.id == product.id }
        usual.removeAll { $0.product.id == product.id }
        shelf?.write(shelf?.recent.filter { $0.product.id != product.id } ?? [], .recent)
    }

    // MARK: Copy and saved meals (SHARPIT ADR-071)

    /// Logs the same meal of the day before — or, without a meal, the whole day — into this day.
    /// The day before is not held here, so the rows arrive with the server's answer; an empty
    /// source is said rather than doing nothing.
    func copyFromPreviousDay(_ meal: FoodLogMeal?) async {
        guard let from = TrainingDayId.previous(trainingDayId) else { return }
        let dayId = trainingDayId
        do {
            let copied: [V1FoodLogEntry]
            do {
                copied = try await SharpitRetry.run {
                    try await client.copy(from: from, meal: meal, to: dayId, token: try await tokenProvider())
                }
            } catch where Self.isOffline(error) {
                // Offline, the day before as last kept on the iPhone, food by food.
                guard let kept = ResponseCache.read(V1FoodLogDay.self, key: ResponseCacheKey.foodLogDay(from), context: modelContext)
                else { throw error }
                let source = kept.entries.filter { meal == nil || $0.meal == meal }
                guard !source.isEmpty else { throw error }
                let items = source.map {
                    V1SavedMealItem(productId: $0.productId, name: $0.name, brand: $0.brand, grams: $0.grams, kcal: $0.kcal,
                                    protein: $0.protein, carbs: $0.carbs, fat: $0.fat, fiber: $0.fiber, sugar: $0.sugar)
                }
                let drafts = zip(items, source).map { item, entry in
                    Self.drafts(of: [item], day: dayId, meal: entry.meal).first
                }.compactMap { $0 }
                guard drafts.count == source.count else { throw error }
                await add(drafts)
                return
            }
            guard dayId == trainingDayId else { return }
            guard !copied.isEmpty else {
                reportFailure(meal == nil ? String(localized: "Rien de noté la veille : rien à copier.") : String(localized: "Ce repas était vide la veille : rien à copier."))
                return
            }
            entries.append(contentsOf: copied)
            await onChange()
            await refreshHealth()
            await mirrorNutritionToAppleHealth()
        } catch {
            reportFailure(Self.failureMessage(error, action: String(localized: "Repas non copié")))
        }
    }

    /// Shows the saved foods in the meal at once, then swaps them for the server's entries.
    func logSavedMeal(_ saved: V1SavedMeal, into meal: FoodLogMeal) async {
        let pending = Self.pendingEntries(for: saved, meal: meal)
        entries.append(contentsOf: pending)
        let pendingIds = Set(pending.map(\.id))
        let dayId = trainingDayId
        do {
            let stored: [V1FoodLogEntry]
            do {
                stored = try await SharpitRetry.run {
                    try await client.logSavedMeal(id: saved.id, trainingDayId: dayId, meal: meal, token: try await tokenProvider())
                }
            } catch where Self.isOffline(error) {
                // Offline the meal is logged food by food, which the outbox keeps and sends later.
                let drafts = Self.drafts(of: saved.items, day: dayId, meal: meal)
                guard drafts.count == saved.items.count else { throw error }
                entries.removeAll { pendingIds.contains($0.id) }
                await add(drafts, groupLabel: saved.name)
                return
            }
            entries.removeAll { pendingIds.contains($0.id) }
            guard dayId == trainingDayId else { return }
            entries.append(contentsOf: stored)
            await onChange()
            await refreshHealth()
            await mirrorNutritionToAppleHealth()
        } catch {
            entries.removeAll { pendingIds.contains($0.id) }
            reportFailure(Self.failureMessage(error, action: String(localized: "Repas non ajouté")))
        }
    }

    /// Keeps a meal of this day under a name. It needs the server's answer to be listed, so the
    /// caller learns whether it was kept; a failure is said in the toast.
    /// With `groupId`, only that named meal's foods are kept.
    func saveMeal(_ meal: FoodLogMeal, name: String, groupId: String? = nil) async -> V1SavedMeal? {
        let dayId = trainingDayId
        do {
            return try await SharpitRetry.run {
                try await client.saveMeal(name: name, trainingDayId: dayId, meal: meal, groupId: groupId, token: try await tokenProvider())
            }
        } catch {
            reportFailure(Self.failureMessage(error, action: String(localized: "Repas non enregistré")))
            return nil
        }
    }

    nonisolated static func pendingEntries(for saved: V1SavedMeal, meal: FoodLogMeal) -> [V1FoodLogEntry] {
        saved.items.map { item in
            V1FoodLogEntry(
                id: "pending-\(UUID().uuidString)", meal: meal, productId: item.productId, name: item.name,
                brand: item.brand, grams: item.grams, kcal: item.kcal, protein: item.protein,
                carbs: item.carbs, fat: item.fat, fiber: item.fiber, sugar: item.sugar, createdAt: nil
            )
        }
    }

    // MARK: Helpers

    nonisolated static func isOffline(_ error: Error) -> Bool {
        (error as? SharpitAPIError) == .transport || error is URLError
    }

    /// A kept meal's foods as drafts: a catalog food by its id, one without as its own figures.
    nonisolated static func drafts(of items: [V1SavedMealItem], day: String, meal: FoodLogMeal) -> [FoodLogDraft] {
        items.compactMap { item in
            if let product = V1FoodProduct(savedItem: item) {
                return FoodLogDraft(trainingDayId: day, meal: meal, grams: item.grams, source: .product(product))
            }
            guard item.grams > 0 else { return nil }
            let quick = FoodQuickAdd(name: item.name, kcal: item.kcal, protein: item.protein, carbs: item.carbs, fat: item.fat)
            return FoodLogDraft(trainingDayId: day, meal: meal, grams: item.grams, source: .quick(quick))
        }
    }


    /// Mirrors the day's totals into Apple Santé when write access was granted. Failures stay quiet.
    /// Serialized so two quick edits never interleave delete/save on the same day.
    private func mirrorNutritionToAppleHealth() async {
        guard healthWriter != nil else { return }
        let previous = mirrorChain
        let next = Task { [weak self] in
            await previous?.value
            await self?.performNutritionMirror()
        }
        mirrorChain = next
        await next.value
    }

    private func performNutritionMirror() async {
        guard let healthWriter else { return }
        let day = trainingDayId
        let kcal = entries.reduce(0.0) { $0 + $1.kcal }
        let protein = entries.reduce(0.0) { $0 + $1.protein }
        let carbs = entries.reduce(0.0) { $0 + $1.carbs }
        let fat = entries.reduce(0.0) { $0 + $1.fat }
        try? await healthWriter.saveNutritionDay(
            day: day,
            kcal: kcal,
            proteinG: protein,
            carbsG: carbs,
            fatG: fat
        )
    }

    private func adopt(_ day: V1FoodLogDay) {
        entries = day.entries
        targets = day.targets
        // A day with no recent foods of its own still offers the ones kept on the iPhone.
        recent = day.recent.isEmpty ? shelf?.recent ?? [] : day.recent
        usual = day.usual
        skippedMeals = Set(day.skippedMeals)
        adoptHealth(day)
        phase = .ready
    }

    /// Shows the day as last kept on the iPhone: a visit never waits on the server for a day
    /// already read (`docs/adr/0038`).
    private func paintKeptDay() {
        guard let kept = ResponseCache.read(
            V1FoodLogDay.self, key: ResponseCacheKey.foodLogDay(trainingDayId), context: modelContext
        ) else { return }
        adopt(kept)
    }

    /// Keeps the day as shown, without the rows still on their way, and its score only while
    /// the entries are the ones the server scored: a kept score must match its entries.
    private func keep() {
        guard phase == .ready else { return }
        let scored = dayHealth != nil
        let day = V1FoodLogDay(
            trainingDayId: trainingDayId,
            entries: entries.filter { !$0.isPending },
            health: scored ? health : nil,
            targets: targets,
            recent: recent,
            usual: usual,
            skippedMeals: FoodLogMeal.allCases.filter(skippedMeals.contains)
        )
        ResponseCache.write(day, key: ResponseCacheKey.foodLogDay(trainingDayId), context: modelContext)
    }

    private func adoptHealth(_ day: V1FoodLogDay) {
        health = day.health
        healthBasis = Dictionary(uniqueKeysWithValues: FoodLogMeal.allCases.map {
            ($0, Self.basis(of: day.entries, meal: $0))
        })
    }

    /// Reads the day again for its scores once a write landed. The entries stay as shown: the
    /// score only shows where they match what the server scored.
    private func refreshHealth() async {
        keep()
        guard !entries.contains(where: \.isPending) else { return }
        let dayId = trainingDayId
        guard let day = try? await client.day(trainingDayId: dayId, token: try await tokenProvider()),
              dayId == trainingDayId
        else { return }
        adoptHealth(day)
        keep()
    }

    nonisolated static func basis(of entries: [V1FoodLogEntry], meal: FoodLogMeal) -> [String] {
        entries.filter { $0.meal == meal }.map { "\($0.id):\($0.grams)" }.sorted()
    }

    /// The network stopped a write that is safe on the iPhone: the day is kept as shown, so it
    /// opens so after a relaunch, and Apple Santé has it. The server's scores wait for the sending.
    private func settleKept() async {
        keep()
        await mirrorNutritionToAppleHealth()
    }

    /// The row under the id the server will store it as: no longer on its way, so it can be edited
    /// or deleted before it was even sent.
    nonisolated static func entry(_ shown: V1FoodLogEntry, storedAs id: String, groupId: String? = nil) -> V1FoodLogEntry {
        V1FoodLogEntry(
            id: id, meal: shown.meal, productId: shown.productId, name: shown.name, brand: shown.brand,
            grams: shown.grams, kcal: shown.kcal, protein: shown.protein, carbs: shown.carbs, fat: shown.fat,
            fiber: shown.fiber, sugar: shown.sugar, createdAt: shown.createdAt, health: shown.health,
            groupId: groupId, groupLabel: shown.groupLabel, eatenMinute: shown.eatenMinute
        )
    }

    private func replace(_ id: String, with entry: V1FoodLogEntry) {
        guard let index = entries.firstIndex(where: { $0.id == id }) else { return }
        entries[index] = entry
    }

    private func rememberRecent(_ draft: FoodLogDraft, stored: V1FoodLogEntry) {
        guard case .product(let product) = draft.source else { return }
        recent.removeAll { $0.product.id == product.id }
        recent.insert(V1FoodLogRecentFood(product: product, lastGrams: stored.grams), at: 0)
    }

    nonisolated static func pendingEntry(for draft: FoodLogDraft) -> V1FoodLogEntry {
        let id = "pending-\(UUID().uuidString)"
        switch draft.source {
        case .product(let product):
            let portion = FoodPortion.nutrients(of: product, grams: draft.grams)
            return V1FoodLogEntry(
                id: id, meal: draft.meal, productId: product.id, name: product.name, brand: product.brand,
                grams: draft.grams, kcal: portion.kcal, protein: portion.protein, carbs: portion.carbs, fat: portion.fat,
                health: product.health, eatenMinute: draft.eatenMinute
            )
        case .quick(let quick):
            return V1FoodLogEntry(
                id: id, meal: draft.meal, productId: nil, name: quick.name, brand: nil, grams: draft.grams,
                kcal: quick.kcal, protein: quick.protein ?? 0, carbs: quick.carbs ?? 0, fat: quick.fat ?? 0,
                eatenMinute: draft.eatenMinute
            )
        }
    }

    /// The server's echo, with the score the row already showed when the echo carries none: a
    /// portion changes the grams, never the food's quality.
    nonisolated static func keepingHealth(of shown: V1FoodLogEntry, in stored: V1FoodLogEntry) -> V1FoodLogEntry {
        guard stored.health == nil, stored.productId == shown.productId else { return stored }
        var kept = stored
        kept.health = shown.health
        return kept
    }

    nonisolated static func applying(_ change: FoodLogEntryChange, to entry: V1FoodLogEntry) -> V1FoodLogEntry {
        var updated = entry
        if let grams = change.grams, grams != entry.grams {
            let portion = FoodPortion.nutrients(of: entry, grams: grams)
            updated.grams = grams
            updated.kcal = portion.kcal
            updated.protein = portion.protein
            updated.carbs = portion.carbs
            updated.fat = portion.fat
        }
        if let meal = change.meal { updated.meal = meal }
        if let minute = change.eatenMinute { updated.eatenMinute = minute }
        return updated
    }

    nonisolated static func failureMessage(_ error: Error, action: String) -> String {
        switch error {
        case let error as SharpitAPIError where error == .unauthorized:
            String(localized: "\(action) : ta session a expiré.")
        case let error as SharpitAPIError where error == .transport:
            String(localized: "\(action) : pas de connexion internet.")
        case FoodLogError.notFound:
            String(localized: "\(action) : cet aliment n'existe plus.")
        default:
            String(localized: "\(action). Réessaie dans un instant.")
        }
    }
}

nonisolated extension V1FoodLogEntry {
    init(
        id: String, meal: FoodLogMeal, productId: String?, name: String, brand: String?, grams: Double,
        kcal: Double, protein: Double, carbs: Double, fat: Double
    ) {
        self.init(
            id: id, meal: meal, productId: productId, name: name, brand: brand, grams: grams,
            kcal: kcal, protein: protein, carbs: carbs, fat: fat, fiber: nil, sugar: nil, createdAt: nil
        )
    }

    /// Shown before the server answered: the row reads as on its way.
    var isPending: Bool { id.hasPrefix("pending-") }
}
