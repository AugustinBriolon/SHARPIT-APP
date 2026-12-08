import AppIntents
import Foundation
#if canImport(VisualIntelligence)
import VisualIntelligence
#endif

/// What the system's camera search saw, kept only when it names something eaten. The labels are
/// Apple's; the image never reaches SharpIt. Pure, so it is tested.
nonisolated enum MealPhotoLabels {
    /// Words that make a label a food or a dish, in the languages the labels come in.
    static let foodWords: Set<String> = [
        "food", "dish", "meal", "plate", "breakfast", "lunch", "dinner", "snack", "dessert", "fruit",
        "vegetable", "salad", "pizza", "pasta", "bread", "sandwich", "burger", "rice", "soup", "meat",
        "fish", "chicken", "beef", "cheese", "cake", "egg", "noodle", "sushi", "curry", "steak",
        "repas", "plat", "assiette", "salade", "pâtes", "pain", "riz", "soupe", "viande", "poisson",
        "poulet", "fromage", "gâteau", "œuf", "oeuf", "fruits", "légumes", "dessert",
    ]

    /// The labels worth putting in the meal's description, in the order seen, without the
    /// generic ones (« food », « dish ») when something more precise is there.
    static func dishes(in labels: [String]) -> [String] {
        let cleaned = labels.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        guard cleaned.contains(where: isFood) else { return [] }
        let generic: Set<String> = ["food", "dish", "meal", "plate", "repas", "plat", "assiette"]
        let precise = cleaned.filter { isFood($0) && !generic.contains($0.lowercased()) }
        var seen = Set<String>()
        return precise.filter { seen.insert($0.lowercased()).inserted }
    }

    /// « pizza, salade »: the seed of « Décrire un repas ».
    static func seed(_ dishes: [String]) -> String {
        dishes.joined(separator: ", ")
    }

    static func describeLink(_ dishes: [String]) -> URL {
        var components = URLComponents(url: WidgetSnapshot.link("/nutrition/describe"), resolvingAgainstBaseURL: false)!
        components.queryItems = [URLQueryItem(name: "text", value: seed(dishes))]
        return components.url!
    }

    private static func isFood(_ label: String) -> Bool {
        let words = label.lowercased().split(whereSeparator: { !$0.isLetter })
        return words.contains { foodWords.contains(String($0)) }
    }
}

/// « Décrire ce repas dans SharpIt », offered under Visual Intelligence's results for a plate.
/// Its identifier is the seed itself, so the system can hand it back without any store.
struct MealPhotoEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Repas photographié"
    static let defaultQuery = MealPhotoEntityQuery()

    let id: String

    var dishes: [String] { id.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) } }

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(
            title: "Décrire ce repas",
            subtitle: "\(id)",
            image: .init(systemName: "fork.knife")
        )
    }
}

struct MealPhotoEntityQuery: EntityQuery {
    func entities(for identifiers: [String]) async throws -> [MealPhotoEntity] {
        identifiers.map(MealPhotoEntity.init(id:))
    }
}

/// Opens « Décrire un repas » on what the camera saw; the estimate itself stays the server's (Pro).
struct OpenMealPhotoIntent: OpenIntent {
    static let title: LocalizedStringResource = "Décrire ce repas"
    static let openAppWhenRun = true

    @Parameter(title: "Repas")
    var target: MealPhotoEntity

    @MainActor
    func perform() async throws -> some IntentResult {
        SharpitPageOpener.request(MealPhotoLabels.describeLink(target.dishes))
        return .result()
    }
}

#if canImport(VisualIntelligence)
/// Visual Intelligence asks SharpIt what it can do with a picture: a meal to describe, or nothing.
@available(iOS 26.0, *)
struct MealPhotoValueQuery: IntentValueQuery {
    func values(for input: SemanticContentDescriptor) async throws -> [MealPhotoEntity] {
        let dishes = MealPhotoLabels.dishes(in: input.labels)
        guard !dishes.isEmpty else { return [] }
        return [MealPhotoEntity(id: MealPhotoLabels.seed(dishes))]
    }
}
#endif
