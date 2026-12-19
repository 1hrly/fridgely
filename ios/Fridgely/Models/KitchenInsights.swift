import Foundation

nonisolated enum FoodGroup: String, CaseIterable {
    case protein, greens, fiber, grains, fermented, economical

    var examples: [String] {
        switch self {
        case .protein: ["Lentils", "Tofu", "Beans", "Eggs", "Greek yogurt", "Chickpeas", "Chicken", "Fish",
                        "Salmon", "Tuna", "Turkey", "Beef", "Tempeh", "Edamame", "Shrimp", "Steak", "Paneer"]
        case .greens: ["Spinach", "Broccoli", "Kale", "Lettuce", "Greens", "Arugula", "Cabbage", "Chard", "Bok choy"]
        case .fiber: ["Oats", "Beans", "Pears", "Apples", "Berries", "Blueberries", "Raspberries", "Peas",
                      "Avocado", "Chickpeas", "Lentils", "Carrots", "Bananas", "Whole grain", "Brown rice"]
        case .grains: ["Brown rice", "Quinoa", "Oats", "Rice", "Bread", "Pasta", "Noodles", "Potatoes", "Tortillas"]
        case .fermented: ["Sauerkraut", "Yogurt", "Kefir", "Tempeh", "Kimchi", "Miso"]
        case .economical: ["Beans", "Oats", "Rice", "Lentils", "Potatoes", "Eggs", "Cabbage", "Carrots", "Frozen"]
        }
    }

    func matches(_ name: String) -> Bool { name.mentions(examples.map(\.foodKey)) }

    static func priorities(for goal: KitchenGoal) -> [Self] {
        switch goal {
        case .balanced: [.greens, .protein, .fiber]
        case .protein: [.protein, .protein, .greens]
        case .fatLoss: [.greens, .fiber, .protein, .greens]
        case .muscle: [.protein, .protein, .grains]
        case .gut: [.fiber, .greens, .fermented]
        case .budget: [.economical, .economical, .protein]
        }
    }
}

nonisolated extension AssistantFood {
    var unitKey: String { Self.isCount(unit) ? "" : unit?.lowercased() ?? "" }

    // Approximate portions, not nutrition facts. Keep this separate from inventory counts.
    var servingSize: Double {
        switch unitKey {
        case "g": 100
        case "kg": 0.1
        case "ml": 200
        case "l": 0.2
        case "oz": 3.5
        case "lb": 0.22
        default: 1
        }
    }

    var freezerCandidate: Bool {
        name.mentions(["bread", "chicken", "meat", "beef", "fish", "salmon", "pork", "berry", "blueberry",
                       "strawberry", "banana", "spinach", "broccoli", "pea", "herb", "soup", "stew", "rice"])
    }
}

nonisolated struct KitchenInsights {
    struct Suggestion: Identifiable, Codable {
        let name: String
        let reason: String
        var id: String { name.foodKey }
    }

    let score: Int
    let summary: String
    let rescue: [AssistantFood]
    let waste: [Suggestion]
    let shopping: [Suggestion]
    let usualAmounts: [String: Double]
    let shoppingDay: String?

    init(kitchen: Kitchen, memory: KitchenMemory, stock: [AssistantFood], now: Date = .now,
         rates: [String: Double] = [:]) {
        let calendar = Calendar.current
        let today = now.formatted(AssistantFood.dateFormat)
        let valid = stock.filter { ($0.expiry ?? today) >= today && kitchen.permits($0.name) }
        let byName = Dictionary(grouping: valid, by: { $0.name.foodKey })
        let people = Double(kitchen.people)
        let priorities = FoodGroup.priorities(for: kitchen.goal)
        let target = 3 * people
        let coverage = priorities.map { group in
            valid.filter { group.matches($0.name) }.reduce(0.0) { $0 + ($1.quantity ?? 1) / $1.servingSize }
        }
        let fraction = coverage.map { min(1.0, $0 / target) }.reduce(0, +) / Double(coverage.count)
        score = Int((fraction * 100).rounded())
        if let gap = coverage.indices.min(by: { coverage[$0] < coverage[$1] }), coverage[gap] < target {
            let missing = priorities[gap] == .economical ? "budget staples" : priorities[gap].rawValue
            summary = "For the next 3 days, you look short on \(missing)."
        } else {
            summary = "You have a good mix for the next 3 days."
        }
        rescue = stock.filter { kitchen.trip?.atRisk($0, today: now) == true }

        let adds = memory.events.filter { $0.kind == .add }
        let purchaseDays = Set(adds.map { calendar.startOfDay(for: $0.date) })
        let weekdays = Dictionary(grouping: purchaseDays, by: { calendar.component(.weekday, from: $0) })
        if let day = weekdays.max(by: { $0.value.count < $1.value.count }), day.value.count >= 3 {
            shoppingDay = calendar.weekdaySymbols[day.key - 1]
        } else { shoppingDay = nil }

        let consumed = memory.events.filter { $0.kind == .use || $0.kind == .cooked }
        let meals = consumed.filter { $0.kind == .cooked }
        let tossed = memory.events.filter { $0.kind == .toss }.flatMap(\.foods)
        let repeats = memory.wastes()
        waste = repeats.sorted { $0.value > $1.value }.compactMap { key, count in
            guard let food = tossed.last(where: { $0.name.foodKey == key }) else { return nil }
            let favorite = meals.last { $0.foods.contains { $0.name.foodKey == key } }?.recipe?.title
            let alternative: String
            if key.mentions(["herb", "cilantro", "basil", "parsley", "mint"]) { alternative = "Try dried herbs or freeze small portions" }
            else if key.mentions(["milk"]) { alternative = "Try smaller shelf-stable cartons" }
            else if food.freezerCandidate { alternative = "Try frozen portions" }
            else { alternative = "Try a smaller pack" }
            let tip = kitchen.permits(key) ? alternative + (favorite.map { " for \($0)" } ?? "") : "Check your food preferences before restocking"
            return Suggestion(name: food.name, reason: "Tossed \(count) times. \(tip).")
        }

        var suggestions = [Suggestion]()
        var suggested = Set(kitchen.pantry.map(\.foodKey) + memory.groceries.map(\.id))
        func suggest(_ name: String, _ reason: String) {
            if let id = IngredientCatalog.standard.id(for: name), kitchen.staples?[id] != nil { return }
            guard kitchen.permits(name), suggested.insert(name.foodKey).inserted else { return }
            suggestions.append(Suggestion(name: name, reason: reason))
        }
        var amounts = [String: Double]()
        let recent = calendar.date(byAdding: .day, value: -28, to: now) ?? now
        let samples = consumed.filter { $0.date >= recent }.flatMap { event in
            event.foods.map { (food: $0, date: event.date, people: Double(event.people)) }
        }
        let groups = Dictionary(grouping: samples, by: { $0.food.name.foodKey + "|" + $0.food.unitKey })
        var restocks = [String: String]()
        for group in groups.values where group.count >= 2 {
            guard let first = group.first, let last = group.last else { continue }
            let food = last.food, key = food.name.foodKey
            let total = group.reduce(0.0) { $0 + ($1.food.quantity ?? 1) / $1.people } * people
            let days = max(1, (calendar.dateComponents([.day], from: first.date, to: now).day ?? 0) + 1)
            let measure = IngredientCatalog.standard.measure(food.name, food.unit)
            let rate = (rates[measure.catalogId] ?? 0) / measure.factor
            let have = byName[key, default: []].filter { $0.unitKey == food.unitKey }.reduce(0.0) { $0 + ($1.quantity ?? 1) }
            let usual = total / Double(group.count)
            let rounded: (Double) -> Double = { food.unitKey.isEmpty ? ceil($0) : ceil($0 * 100) / 100 }
            amounts[key + "|" + food.unitKey] = rounded(usual)
            guard rate > 0 else { continue }
            guard have < max(usual, rate), !byName[key, default: []].contains(where: { $0.unitKey != food.unitKey }) else { continue }
            let need = max(usual, rate * Double(min(3, days))) - have
            let amount = rounded(repeats[key] == nil ? need : min(need, usual))
            restocks[key] = "\(amount.formatted()) \(food.unit ?? "")".trimmingCharacters(in: .whitespaces)
        }
        usualAmounts = amounts
        let staples = Dictionary(grouping: meals, by: { $0.recipe?.key ?? "" })
        for meal in meals.reversed() {
            guard let recipe = meal.recipe, let history = staples[recipe.key], history.count >= 2,
                  kitchen.permits(recipe) else { continue }
            for food in meal.foods where byName[food.name.foodKey] == nil {
                let key = food.name.foodKey
                guard history.filter({ $0.foods.contains { $0.name.foodKey == key } }).count >= 2 else { continue }
                let amount = restocks[key] ?? food.amount
                suggest(food.name, "\(amount) for \(recipe.title), a go-to meal.")
            }
        }
        for sample in samples.reversed() {
            if let amount = restocks[sample.food.name.foodKey] {
                suggest(sample.food.name, "About \(amount) at your recent pace.")
            }
        }
        let week = calendar.date(byAdding: .day, value: -7, to: now) ?? now
        let log = consumed.filter { $0.date >= week }
        if log.count >= 3 {
            for group in [FoodGroup.greens, .fiber, .protein] {
                let hits = log.filter { $0.foods.contains { group.matches($0.name) } }.count
                if hits * 3 < log.count, !valid.contains(where: { group.matches($0.name) }),
                   let pick = group.examples.first(where: { kitchen.permits($0) && !suggested.contains($0.foodKey) }) {
                    suggest(pick, "Few \(group.rawValue) sources logged this week. Try \(kitchen.people) servings.")
                }
            }
        }
        shopping = suggestions
    }
}
