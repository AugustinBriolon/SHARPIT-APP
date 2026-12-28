import OSLog
import SwiftUI

/// A food-log write the coach proposed (`tool-logFoods`), as the thread shows it.
nonisolated struct CoachFoodLogProposal: Equatable, Identifiable {
    struct Item: Equatable, Identifiable {
        let id: String
        var name: String
        var grams: Double
        var kcalPer100g: Double
        var proteinPer100g: Double
        var carbsPer100g: Double
        var fatPer100g: Double
    }

    let id: String
    /// The approval id the store answers with — kept across failed states for « Réessayer ».
    let approvalId: String
    let status: CoachProposal.Status
    let date: String?
    let meal: FoodLogMeal
    let items: [Item]
    /// Original tool input — kept so macros survive when the athlete edits grams/meal.
    let baseInput: [String: JSONValue]

    /// Nil for a part that is not a food-log proposal.
    init?(part: JSONValue) {
        guard part["type"]?.string == "tool-logFoods" else { return nil }
        let input = part["input"] ?? .object([:])
        let output = part["output"]

        id = part["toolCallId"]?.string ?? part["approval"]?["id"]?.string ?? "logFoods"
        approvalId = part["approval"]?["id"]?.string ?? id
        if case .object(let object) = input {
            baseInput = object
        } else {
            baseInput = [:]
        }

        let state = part["state"]?.string ?? ""
        let approval = part["approval"]
        switch state {
        case "approval-requested" where approval?["isAutomatic"] != .bool(true):
            status = .awaiting(approvalId: approvalId)
        case "approval-responded":
            status = approval?["approved"] == .bool(false) ? .refused : .accepted
        case "output-denied":
            status = .refused
        case "output-available" where output?["ok"] != .bool(false):
            status = .applied
        case "output-available", "output-error":
            let raw = (output?["error"]?.string ?? part["errorText"]?.string)?
                .trimmingCharacters(in: .whitespaces)
            status = .failed(raw?.nilIfEmpty ?? String(localized: "Ces aliments n'ont pas pu être ajoutés au journal"))
        default:
            status = .drafting
        }

        date = (input["date"]?.string ?? output?["date"]?.string).map(Self.formattedDate)
        if let mealRaw = input["meal"]?.string, let meal = FoodLogMeal(rawValue: mealRaw) {
            self.meal = meal
        } else {
            meal = .lunch
        }

        let rawItems = input["items"]?.array ?? []
        items = rawItems.enumerated().compactMap { index, value in
            guard let name = value["name"]?.string?.trimmingCharacters(in: .whitespaces), !name.isEmpty
            else { return nil }
            let grams = value["grams"]?.number ?? 100
            return Item(
                id: "\(index)-\(name)",
                name: name,
                grams: grams,
                kcalPer100g: value["kcalPer100g"]?.number ?? 0,
                proteinPer100g: value["proteinPer100g"]?.number ?? 0,
                carbsPer100g: value["carbsPer100g"]?.number ?? 0,
                fatPer100g: value["fatPer100g"]?.number ?? 0
            )
        }
        // Drafting may arrive before items stream in; awaiting needs at least one line.
        if items.isEmpty, case .awaiting = status { return nil }
    }

    /// Tool input after the athlete adjusted meal and grams.
    func patchedInput(meal: FoodLogMeal, items: [Item]) -> JSONValue {
        var next = baseInput
        next["meal"] = .string(meal.rawValue)
        next["items"] = .array(items.map { item in
            .object([
                "name": .string(item.name),
                "grams": .number(item.grams),
                "kcalPer100g": .number(item.kcalPer100g),
                "proteinPer100g": .number(item.proteinPer100g),
                "carbsPer100g": .number(item.carbsPer100g),
                "fatPer100g": .number(item.fatPer100g),
            ])
        })
        return .object(next)
    }

    /// The card's energy: each food's whole kcal at the grams shown, so it equals the figures above it.
    /// A line whose grams do not parse counts at the coach's weight, as its own figure does.
    static func totalKcal(of lines: [(gramsText: String, source: Item)]) -> Double {
        lines.reduce(0) { sum, line in
            let grams = FoodLogForm.grams(line.gramsText) ?? line.source.grams
            return sum + (line.source.kcalPer100g * grams / 100).rounded()
        }
    }

    /// Parses edited grams back into proposal items. Nil when any line is empty or out of range.
    static func readyItems(from lines: [(gramsText: String, source: Item)]) -> [Item]? {
        var items: [Item] = []
        for line in lines {
            guard let grams = FoodLogForm.grams(line.gramsText), grams > 0 else { return nil }
            var item = line.source
            item.grams = grams
            items.append(item)
        }
        return items.isEmpty ? nil : items
    }

    /// Quick picks for a proposed weight: the coach's portion when distinct, then 100 g and 200 g.
    static func gramPresets(proposedGrams: Double) -> [FoodPortion.Preset] {
        var presets: [FoodPortion.Preset] = []
        let rounded = proposedGrams.rounded()
        if proposedGrams > 0, rounded != 100, rounded != 200 {
            // The weight itself sits in the field beside it: the chip only brings it back.
            presets.append(FoodPortion.Preset(label: String(localized: "Portion"), grams: proposedGrams))
        }
        presets.append(FoodPortion.Preset(label: "100 g", grams: 100))
        presets.append(FoodPortion.Preset(label: "200 g", grams: 200))
        return presets
    }

    private static func formattedDate(_ raw: String) -> String {
        let parts = raw.split(separator: "-")
        guard parts.count == 3, let month = Int(parts[1]), let day = Int(parts[2]) else { return raw }
        return "\(day)/\(month)"
    }
}

private extension String {
    nonisolated var nilIfEmpty: String? { isEmpty ? nil : self }
}
