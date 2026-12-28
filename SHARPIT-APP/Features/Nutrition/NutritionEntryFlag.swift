import Charts
import SwiftData
import SwiftUI

struct NutritionEntryFlag: Hashable {
    let meal: String
    let entry: String
    let label: String

    func matches(meal other: V1NutritionMeal, entry name: String) -> Bool {
        (meal == other.name || meal == other.label) && entry == name
    }

    /// The coach keys a flag by the stored meal name (`breakfast`) or its label.
    func matches(meal other: FoodLogMeal, entry name: String) -> Bool {
        (meal == other.storedName || meal == other.label) && entry == name
    }
}
