import Foundation

nonisolated enum StoreCheck {
    // Use whole words, so a carton labelled "pineapple" never matches apples.
    static func matches(_ label: String, name: String) -> Bool {
        let key = name.foodKey
        return !key.isEmpty && label.mentions([key])
    }

    static func lines(_ text: [String]) -> [String] {
        var seen = Set<String>()
        return text.flatMap { $0.split(whereSeparator: \.isNewline) }.compactMap {
            let label = String($0.prefix(100)).trimmingCharacters(in: .whitespaces)
            guard label.filter(\.isLetter).count >= 2, seen.insert(label.foodKey).inserted else { return nil }
            return label
        }
    }

    // This is a what-if list, never a stock plan. A purchased package may need to
    // supply more than one serving, so include the required amount in each result.
    static func unlocks(_ label: String, stock: [AssistantFood], kitchen: Kitchen, memory: KitchenMemory,
                        today: Date = .now) -> [String] {
        guard kitchen.permits(label), !label.foodKey.isEmpty else { return [] }
        let current = stock.filter { ($0.expiry ?? "9999-12-31") >= today.formatted(AssistantFood.dateFormat) && kitchen.permits($0.name) }
        let staples = ["greek yogurt", "baby spinach", "spinach", "lettuce", "arugula", "tomato", "cucumber",
                       "avocado", "eggs", "apple", "banana", "strawberry", "blueberry", "pear", "yogurt"]
        let ingredient = staples.first { Self.matches(label, name: $0) } ?? label
        let sample = AssistantFood(name: ingredient, category: nil, quantity: Double(kitchen.people * 2), unit: nil, expiry: nil)
        let trial = current + [sample]
        let brief = RecipeBrief(kitchen: kitchen, memory: KitchenMemory(), stock: trial, mood: nil, energy: .automatic, weather: nil)
        let ideas = memory.bookmarks + memory.events.reversed().compactMap { $0.kind == .cooked ? $0.recipe : nil }
            + OfflineRecipes.ideas(stock: trial, brief: brief)
        var seen = Set<String>()
        var matches: [String] = []
        for recipe in ideas where !seen.contains(recipe.key) {
            guard recipe.ingredients.contains(where: { Self.matches(label, name: $0.name) }), kitchen.permits(recipe) else { continue }
            var remaining = current.map { $0.quantity ?? 1 }
            var missing = [RecipeSuggestion.Ingredient]()
            for part in recipe.ingredients {
                if let i = current.indices.first(where: {
                    current[$0].name.foodKey == part.name.foodKey && (current[$0].unit ?? "") == part.unit &&
                        remaining[$0] >= part.quantity
                }) {
                    remaining[i] -= part.quantity
                } else { missing.append(part) }
            }
            guard missing.count == 1, let part = missing.first, Self.matches(label, name: part.name) else { continue }
            seen.insert(recipe.key)
            let amount = [part.quantity.formatted(), part.unit, part.name].filter { !$0.isEmpty }.joined(separator: " ")
            matches.append("\(recipe.title) · needs \(amount)")
            if matches.count == 5 { break }
        }
        return matches
    }
}
