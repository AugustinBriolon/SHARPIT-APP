import Foundation
import Observation

/// One read of a meal, begun at the tap or ahead of it, while the athlete rests from writing. The page
/// waits for its first word on the meal, then for its last.
@Observable
final class SteelMealRead {
    let words: String
    let photo: Data?
    private(set) var found: [V1ReadFood] = []
    /// The whole meal, a chain's own menu aside.
    private(set) var first: V1DescribedFoodList?
    private(set) var last: Result<V1DescribedFoodList, any Error>?
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var waiting: [CheckedContinuation<Void, Never>] = []

    init(words: String, photo: Data?, ahead: Bool, log: FoodLogStore) {
        (self.words, self.photo) = (words, photo)
        task = Task { [weak self] in
            let last: Result<V1DescribedFoodList, any Error>
            do {
                let token = try await log.tokenProvider()
                // A photo goes once: a second try may be a second estimate paid for. So does a read ahead: the tap is its second try.
                last = .success(try await SharpitRetry.run(attempts: photo == nil && !ahead ? 2 : 1, retryingOn: { ($0 as? SharpitAPIError) == .transport }) {
                    try await log.client.followMeal(words, photo: photo, ahead: ahead, token: token) { self?.take($0) }
                })
            } catch {
                last = .failure(error)
            }
            // Answered in one piece, by a server that does not tell the read: its last word is its first.
            if case .success(let meal) = last, self?.first == nil { self?.take(.meal(meal)) }
            self?.last = last
            self?.wake()
        }
    }

    var hasFailed: Bool { if case .failure = last { true } else { false } }

    func cancel() { task?.cancel() }

    /// The meal as soon as it is whole.
    func firstMeal() async throws -> V1DescribedFoodList {
        while true {
            if let first { return first }
            if let last { return try last.get() }
            await withCheckedContinuation { waiting.append($0) }
        }
    }

    /// The last word on it: a chain's menu, when one had to be searched.
    func lastMeal() async throws -> V1DescribedFoodList {
        while true {
            if let last { return try last.get() }
            await withCheckedContinuation { waiting.append($0) }
        }
    }

    /// The pictures are known before the foods are shown.
    private func take(_ progress: MealReadProgress) {
        switch progress {
        case .foods(let foods):
            for food in foods { SteelFoodSigns.shared.learn(food.emoji, for: food.name) }
            found = foods
        case .meal(let meal):
            for food in meal.asDishes.flatMap(\.items) { SteelFoodSigns.shared.learn(food.emoji, for: food.name) }
            if first == nil { first = meal }
        }
        wake()
    }

    private func wake() {
        let waiting = waiting
        self.waiting = []
        waiting.forEach { $0.resume() }
    }
}
