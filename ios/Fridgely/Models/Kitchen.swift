import Foundation

nonisolated enum Appliance: String, Codable, CaseIterable {
    case stovetop = "Stovetop", oven = "Oven", microwave = "Microwave"
    case airFryer = "Air fryer", riceCooker = "Rice cooker", blender = "Blender"
}

nonisolated enum KitchenGoal: String, Codable, CaseIterable {
    case balanced = "Balanced", protein = "High protein", fatLoss = "Fat loss", muscle = "Muscle gain"
    case gut = "Gut health", budget = "Budget-friendly"
}

nonisolated enum Diet: String, Codable, CaseIterable {
    case any = "No restrictions", vegetarian = "Vegetarian", vegan = "Vegan"
}

nonisolated enum Craving: String, Codable, CaseIterable {
    case comfort = "Comforting", fresh = "Light & fresh", spicy = "Spicy"
    case protein = "High protein", sweet = "Sweet treat"
}

nonisolated enum CookingEnergy: String, Codable, CaseIterable {
    case automatic = "My routine", assembly = "5-min assembly", cooking = "I feel like cooking"
}

nonisolated enum FreshnessMode: String, Codable, CaseIterable {
    case strict = "Strict", standard = "Standard", practical = "Low-waste"

    var leadDays: Int {
        switch self {
        case .strict: 3
        case .standard: 1
        case .practical: 0
        }
    }
}

nonisolated struct Trip: Codable, Equatable {
    var departure: Date
    var days: Int

    var start: Date { Calendar.current.startOfDay(for: departure) }
    var end: Date { Calendar.current.date(byAdding: .day, value: days, to: start) ?? start }
    func away(on date: Date) -> Bool { start <= date && date < end }
    func atRisk(_ food: AssistantFood, today: Date = .now) -> Bool {
        guard today < end, let expiry = food.expiry else { return false }
        return expiry >= today.formatted(AssistantFood.dateFormat) && expiry <= end.formatted(AssistantFood.dateFormat)
    }
}

nonisolated struct Kitchen: Codable, Equatable {
    var people = 1
    var goal = KitchenGoal.balanced
    var diet = Diet.any
    var avoid: [String] = []
    var equipment: Set<Appliance> = [.stovetop]
    var confident = false
    var pantry = ["Salt", "Black pepper"]
    var freshness = FreshnessMode.standard
    var smartTiming = false
    var recipeAlerts = false
    var trip: Trip?
    var weatherCity = ""
    var useWorkouts = false
    var dailyKcal: Double?
    var dailyProtein: Double?
    var staples: [String: UserTargets.Staple]?

    // Conservative name matching is a second check, not a substitute for reading a label.
    var excluded: Set<String> {
        var terms = Set(avoid.map(\.foodKey))
        if diet != .any {
            terms.formUnion(["meat", "fish", "chicken", "turkey", "beef", "pork", "steak", "lamb", "bacon",
                             "sausage", "ham", "shrimp", "prawn", "salmon", "tuna", "gelatin", "anchovy", "shellfish"])
        }
        if diet == .vegan { terms.formUnion(["dairy", "egg", "honey", "ghee", "whey"]) }
        let groups = [
            ["dairy", "milk", "cream", "cheese", "butter", "yogurt", "yoghurt", "whey", "casein", "ghee", "paneer"],
            ["nut", "tree nut", "almond", "cashew", "walnut", "pecan", "pistachio", "hazelnut", "peanut"],
            ["gluten", "wheat", "barley", "rye", "bread", "pasta", "flour", "toast", "noodle"],
            ["soy", "soya", "tofu", "edamame", "tempeh", "miso"],
            ["fish", "salmon", "tuna", "cod", "anchovy", "sardine"],
            ["shellfish", "prawn", "shrimp", "crab", "lobster", "mussel", "oyster"],
            ["egg", "mayo", "mayonnaise"], ["sesame", "tahini"]
        ]
        for group in groups where !terms.isDisjoint(with: group) { terms.formUnion(group) }
        return terms
    }

    func pantryCandidates(from memory: KitchenMemory) -> [String] {
        var known = Set(pantry.map(\.foodKey))
        let staples = ["oil", "soy sauce", "vinegar", "garlic", "cumin", "paprika", "cinnamon", "mustard",
                       "hot sauce", "sesame", "oregano", "turmeric", "chili powder", "salt", "black pepper"]
        return memory.events.reversed().filter { $0.kind == .add }.flatMap(\.foods).compactMap { food in
            guard food.name.mentions(staples), permits(food.name), known.insert(food.name.foodKey).inserted else { return nil }
            return food.name
        }
    }

    func permits(_ text: String) -> Bool {
        let normalized = " \(text.foodKey) "
        return !excluded.contains { normalized.contains(" \($0) ") }
    }

    func permits(_ recipe: RecipeSuggestion) -> Bool {
        let ingredients = recipe.ingredients.map(\.name) + (recipe.pantry ?? [])
        return equipment.isSuperset(of: recipe.equipment ?? []) &&
            (recipe.servings ?? people) == people &&
            Set(pantry).isSuperset(of: recipe.pantry ?? []) &&
            (ingredients + recipe.steps + [recipe.title]).allSatisfy(permits)
    }
}

nonisolated extension String {
    var foodKey: String {
        lowercased().split { !$0.isLetter && !$0.isNumber }.map { word in
            if word.hasSuffix("ies"), word.count > 4 { return String(word.dropLast(3)) + "y" }
            if word.hasSuffix("oes") { return String(word.dropLast(2)) }
            if word.hasSuffix("s"), !word.hasSuffix("ss"), word.count > 3 { return String(word.dropLast()) }
            return String(word)
        }.joined(separator: " ")
    }

    func mentions(_ words: [String]) -> Bool {
        let key = " \(foodKey) "
        return words.contains { key.contains(" \($0) ") }
    }
}

nonisolated struct StockActivity: Codable {
    enum Kind: String, Codable { case add, use, toss }
    let kind: Kind
    let quantity: Double
}

nonisolated struct KitchenEvent: Codable {
    enum Kind: String, Codable { case opened, checkin, add, use, toss, cooked, skipped }
    let kind: Kind
    var date: Date = .now
    var batch = UUID()
    var foods: [AssistantFood] = []
    var recipe: RecipeSuggestion?
    var people = 1
}

nonisolated struct KitchenMemory: Codable {
    var events: [KitchenEvent] = []
    var bookmarks: [RecipeSuggestion] = []
    var groceries: [KitchenInsights.Suggestion] = []
    var checkedRestocks: [String: String]?

    mutating func record(_ event: KitchenEvent) {
        if event.kind == .opened, let last = events.last(where: { $0.kind == .opened }),
           event.date.timeIntervalSince(last.date) < 1_800 { return }
        events.append(event)
        if events.count > 600 { events.removeFirst(events.count - 600) }
    }

    func wastes() -> [String: Int] {
        var counts = [String: Int]()
        for event in events where event.kind == .toss {
            for food in event.foods { counts[food.name.foodKey, default: 0] += 1 }
        }
        return counts.filter { $0.value >= 2 }
    }

    // Pick a recurring half-hour window, not a mean between breakfast and dinner.
    func decisionMinutes(on date: Date, fallback: Int, calendar: Calendar = .current) -> Int {
        var weights = [Int: Int]()
        var days = [Int: Set<Date>]()
        let cutoff = calendar.date(byAdding: .day, value: -42, to: date) ?? date
        for event in events where event.date >= cutoff && event.kind != .skipped && event.kind != .toss {
            let slot = calendar.component(.hour, from: event.date) * 60 + calendar.component(.minute, from: event.date) / 30 * 30
            let day = calendar.startOfDay(for: event.date)
            let sameRoutine = calendar.isDateInWeekend(event.date) == calendar.isDateInWeekend(date)
            let weight = event.kind == .cooked ? 5 : event.kind == .use ? 3 : 1
            if event.kind == .add && days[slot]?.contains(day) == true { continue }
            weights[slot, default: 0] += weight * (sameRoutine ? 3 : 1)
            days[slot, default: []].insert(day)
        }
        let recurring = weights.keys.filter { (days[$0]?.count ?? 0) >= 3 }
        guard let slot = recurring.max(by: { (weights[$0]!, $0) < (weights[$1]!, $1) }) else { return fallback * 60 }
        return max(0, slot - 15)
    }

    var tastes: (likes: [String], dislikes: [String]) {
        var totals = [String: Int]()
        func count(_ recipe: RecipeSuggestion, weight: Int) {
            let tags = (recipe.tags ?? []) + [recipe.title, recipe.minutes <= 15 ? "quick meals" : "longer meals"]
            for tag in Set(tags.map({ $0.lowercased() })) { totals[tag, default: 0] += weight }
        }
        for event in events.suffix(200) {
            if let recipe = event.recipe { count(recipe, weight: event.kind == .cooked ? 3 : -2) }
        }
        for recipe in bookmarks { count(recipe, weight: 2) }
        let ranked = totals.keys.sorted { (totals[$0]!, $0) > (totals[$1]!, $1) }
        return (Array(ranked.filter { totals[$0]! > 0 }.prefix(8)),
                Array(ranked.reversed().filter { totals[$0]! < 0 }.prefix(8)))
    }
}
