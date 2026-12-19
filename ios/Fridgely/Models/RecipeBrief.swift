import Foundation

// This is the entire personalization payload. Never encode the profile, location,
// workout signal, event log, notification times or trip dates into a request.
nonisolated struct RecipeBrief: Encodable {
    struct Amount: Encodable {
        let index: Int
        let quantity: Double
    }
    let people: Int
    let goal: KitchenGoal
    let diet: Diet
    let avoid: [String]
    let equipment: [Appliance]
    let pantry: [String]
    let confident: Bool
    let mood: Craving?
    let energy: CookingEnergy
    let weekend: Bool
    let weather: String?
    let likes: [String]
    let dislikes: [String]
    let rescue: [Int]
    let usualAmounts: [Amount]
    var required: [Int] = []
    var maxMinutes: Int?
    var focus: String?

    init(kitchen: Kitchen, memory: KitchenMemory, stock: [AssistantFood], mood: Craving?,
         energy: CookingEnergy, weather: String?, now: Date = .now) {
        people = kitchen.people
        goal = kitchen.goal
        diet = kitchen.diet
        avoid = kitchen.avoid
        equipment = Appliance.allCases.filter(kitchen.equipment.contains)
        pantry = kitchen.pantry.filter(kitchen.permits)
        confident = kitchen.confident
        self.mood = mood
        self.energy = energy
        weekend = Calendar.current.isDateInWeekend(now)
        self.weather = weather
        let taste = memory.tastes
        likes = taste.likes.filter(kitchen.permits)
        dislikes = taste.dislikes
        let waste = memory.wastes()
        rescue = stock.indices.filter {
            kitchen.trip?.atRisk(stock[$0], today: now) == true || waste[stock[$0].name.foodKey] != nil
        }
        let amounts = KitchenInsights(kitchen: kitchen, memory: memory, stock: stock, now: now).usualAmounts
        usualAmounts = stock.indices.compactMap { index in
            let food = stock[index]
            guard let amount = amounts[food.name.foodKey + "|" + food.unitKey] else { return nil }
            return Amount(index: index, quantity: min(amount, food.quantity ?? 1))
        }
    }

    func rank(_ recipe: RecipeSuggestion, recovery: Bool) -> Int {
        let tags = Set(((recipe.tags ?? []) + [recipe.title, recipe.minutes <= 15 ? "quick meals" : "longer meals"]).map { $0.lowercased() })
        var score = tags.intersection(likes).count - tags.intersection(dislikes).count * 2
        if recipe.ingredients.contains(where: { rescue.contains($0.index) }) { score += 5 }
        if recovery && recipe.ingredients.contains(where: { FoodGroup.protein.matches($0.name) }) { score += 10 }
        return score
    }
}
