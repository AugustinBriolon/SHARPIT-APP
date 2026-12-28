import SwiftUI

/// A meal photographed into the coach, as the server read it (SHARPIT-WEBAPP ADR-219): the
/// `data-meal` part opens the answer, before the coach's words. Its payload is the food log's
/// own describe answer, so the card and « Décrire un repas » read the same figures.
nonisolated struct CoachMeal: Equatable {
    static let partType = "data-meal"

    let read: V1DescribedFoodList

    init(read: V1DescribedFoodList) {
        self.read = read
    }

    init?(part: JSONValue) {
        guard part["type"]?.string == Self.partType,
              let data = part["data"].flatMap({ try? JSONEncoder().encode($0) }),
              let read = try? JSONDecoder().decode(V1DescribedFoodList.self, from: data),
              read.asDishes.contains(where: { !$0.items.isEmpty })
        else { return nil }
        self.read = read
    }
}

/// What the card reads, in the food log review's own terms (main actor, as the review is).
extension CoachMeal {
    /// « Lentilles aux carottes », « Salade · Pâtes », or « Repas photographié » with no name.
    var title: String {
        let names = read.asDishes.map(\.name).filter { !$0.isEmpty }
        return names.isEmpty ? DescribedMealTotal.photoMealName : names.joined(separator: " · ")
    }

    /// The foods as the review reads them: weights rounded to 5 g, the source, « à vérifier ».
    var lines: [DescribedFoodLine] {
        read.asDishes.flatMap(\.items).map { DescribedFoodLine(from: $0, isPhotoEstimate: true) }
    }

    var total: FoodPortion.Nutrients {
        let total = DescribedMealTotal(lines)
        return .init(kcal: total.kcal, protein: total.protein, carbs: total.carbs, fat: total.fat)
    }
}
