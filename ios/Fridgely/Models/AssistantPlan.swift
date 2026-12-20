import CoreGraphics
import Foundation

nonisolated struct AssistantFood: Codable, Equatable, Sendable {
    let name: String
    let category: String?
    let quantity: Double?
    let unit: String?
    let expiry: String?

    static var dateFormat: Date.ISO8601FormatStyle {
        Date.ISO8601FormatStyle(timeZone: .current).year().month().day()
    }

    var amount: String {
        [quantity?.formatted(), unit].compactMap { $0 }.joined(separator: " ")
    }

    static func stockCount(quantity: Double?, unit: String?) -> Int {
        guard let quantity, quantity >= 1, quantity <= 1_000_000, quantity.rounded() == quantity else { return 1 }
        return isCount(unit) ? Int(quantity) : 1 // A 500 g package is one grocery, not 500 items.
    }

    static func isCount(_ unit: String?) -> Bool {
        IngredientCatalog.isCount(unit)
    }
}

nonisolated struct ScanBounds: Decodable, Sendable {
    let left: CGFloat
    let top: CGFloat
    let right: CGFloat
    let bottom: CGFloat

    func rect(in size: CGSize) -> CGRect? {
        guard size.width > 0, size.height > 0,
              0 <= left, left < right, right <= 1,
              0 <= top, top < bottom, bottom <= 1 else { return nil }
        return CGRect(x: left * size.width, y: top * size.height,
                      width: (right - left) * size.width, height: (bottom - top) * size.height)
    }
}

nonisolated enum ProduceConcern: String, Decodable, Sendable {
    case bruised, crushed, trapped, moisture

    var reason: String {
        switch self {
        case .bruised: "Possible bruising"
        case .crushed: "May be crushed"
        case .trapped: "May be wedged under pressure"
        case .moisture: "Possible pooling or leakage"
        }
    }
}

nonisolated struct AssistantPlan: Decodable, Sendable {
    struct Change: Decodable, Sendable {
        let index: Int
        let item: AssistantFood?
        var activity: [StockActivity]? = nil
        var bounds: ScanBounds? = nil
        var produceConcern: ProduceConcern? = nil
        var visualRipenessScore: Double? = nil
        var alternateCount: Int? = nil
        // A new scan name that may be this inventory index under another name ("mint" for parsley).
        var possibleMatch: Int? = nil
    }

    // Groceries the scan recognized but skipped because they are already in stock.
    struct Seen: Decodable, Sendable {
        let index: Int
    }

    let message: String
    let changes: [Change]
    let checkinHour: Int?
    var fridgeDetected: Bool? = nil
    var kitchenEdits: KitchenEdits? = nil
    var alreadyStocked: [Seen]? = nil

    nonisolated struct KitchenEdits: Decodable, Sendable {
        let people: Int?
        let goal: KitchenGoal?
        let diet: Diet?
        let confident: Bool?
        let freshness: FreshnessMode?
        let addEquipment: [Appliance]
        let addPantry: [String]
        let addAvoid: [String]
    }
}

nonisolated struct RecipeSuggestion: Codable, Sendable {
    struct Ingredient: Codable, Sendable {
        let index: Int
        let name: String
        let quantity: Double
        let unit: String
    }

    let title: String
    let minutes: Int
    let ingredients: [Ingredient]
    let steps: [String]
    var servings: Int?
    var equipment: [Appliance]?
    var pantry: [String]?
    var tags: [String]?
    var nutrition: NutritionEstimate? { NutritionEstimate.from(ingredients, servings: servings ?? 1) }

    var spec: RecipeSpec {
        RecipeSpec(id: key, ingredients: ingredients.map { part in
            let measure = IngredientCatalog.standard.measure(part.name, part.unit)
            return .init(catalogId: measure.catalogId, requiredQtyBase: part.quantity * measure.factor / Double(max(1, servings ?? 1)))
        })
    }

    var key: String { title.foodKey }
}

nonisolated struct NutritionEstimate: Codable, Sendable {
    let calories: Int
    let protein: Int
    let carbs: Int
    let fat: Int

    static let zero = Self(calories: 0, protein: 0, carbs: 0, fat: 0)

    static func total(_ values: [Self]) -> Self? { values.isEmpty ? nil : values.reduce(.zero, +) }

    static func from(_ ingredients: [RecipeSuggestion.Ingredient], servings: Int = 1) -> Self? {
        let catalog = IngredientCatalog.standard
        var total = Macros(), matched = false
        for part in ingredients {
            let measure = catalog.measure(part.name, part.unit)
            guard let entry = catalog.ingredients[measure.catalogId], part.quantity > 0, part.quantity <= 1_000_000 else { continue }
            total.add(entry.per100g, times: part.quantity * measure.factor * entry.gramsPerBase / 100 / Double(max(1, servings)))
            matched = true
        }
        guard matched else { return nil }
        return Self(calories: Int(total.calories.rounded()), protein: Int(total.protein.rounded()),
                    carbs: Int(total.carbs.rounded()), fat: Int(total.fat.rounded()))
    }

    static func + (lhs: Self, rhs: Self) -> Self {
        Self(calories: lhs.calories + rhs.calories, protein: lhs.protein + rhs.protein,
             carbs: lhs.carbs + rhs.carbs, fat: lhs.fat + rhs.fat)
    }
}

nonisolated struct PlateEstimate: Decodable, Sendable {
    let title: String
    var nutrition: NutritionEstimate { NutritionEstimate.from(ingredients) ?? .zero }
    let ingredients: [RecipeSuggestion.Ingredient]
}
