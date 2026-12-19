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

nonisolated struct AssistantPlan: Decodable, Sendable {
    struct Change: Decodable, Sendable {
        let index: Int
        let item: AssistantFood?
    }

    let message: String
    let changes: [Change]
    let checkinHour: Int?
}

nonisolated struct RecipeSuggestion: Decodable, Sendable {
    struct Ingredient: Decodable, Sendable {
        let index: Int
        let name: String
        let quantity: Double
        let unit: String
    }

    let title: String
    let minutes: Int
    let ingredients: [Ingredient]
    let steps: [String]
}
