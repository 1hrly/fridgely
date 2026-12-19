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
        switch unit?.lowercased() ?? "" {
        case "", "item", "items", "pc", "pcs", "piece", "pieces", "count", "each": true
        default: false
        }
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

nonisolated struct AssistantPlan: Decodable, Sendable {
    struct Change: Decodable, Sendable {
        let index: Int
        let item: AssistantFood?
        var activity: [StockActivity]? = nil
        var bounds: ScanBounds? = nil
    }

    let message: String
    let changes: [Change]
    let checkinHour: Int?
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
    var nutrition: NutritionEstimate?

    var key: String { title.foodKey }
}

nonisolated struct NutritionEstimate: Codable, Sendable {
    let calories: Int
    let protein: Int
    let carbs: Int
    let fat: Int

    static let zero = Self(calories: 0, protein: 0, carbs: 0, fat: 0)

    static func + (lhs: Self, rhs: Self) -> Self {
        Self(calories: lhs.calories + rhs.calories, protein: lhs.protein + rhs.protein,
             carbs: lhs.carbs + rhs.carbs, fat: lhs.fat + rhs.fat)
    }
}

nonisolated struct PlateEstimate: Decodable, Sendable {
    let title: String
    let nutrition: NutritionEstimate
    let ingredients: [RecipeSuggestion.Ingredient]
}
