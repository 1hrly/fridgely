import Foundation

// Small hand-written recipes for local examples and suggestions. Use exact names:
// "chicken salad" isn't a salad green, and "egg whites" aren't whole eggs.
nonisolated enum OfflineRecipes {
    static func ideas(stock: [AssistantFood], brief: RecipeBrief) -> [RecipeSuggestion] {
        var options: [RecipeSuggestion] = []
        let people = Double(brief.people)
        func ingredient(_ names: [String], count: Double, grams: Double) -> RecipeSuggestion.Ingredient? {
            for (index, food) in stock.enumerated() where names.contains(food.name.foodKey) {
                let amount: Double
                switch food.unitKey {
                case "": amount = count * people
                case "g": amount = grams * people
                case "kg": amount = grams * people / 1000
                default: continue
                }
                if amount <= (food.quantity ?? 1) {
                    return .init(index: index, name: food.name, quantity: amount, unit: food.unit ?? "")
                }
            }
            return nil
        }
        func add(_ title: String, _ minutes: Int, _ foods: [RecipeSuggestion.Ingredient], _ steps: [String],
                 _ mood: Craving, tools: [Appliance] = [], pantry: [String] = []) {
            guard (brief.mood == nil || brief.mood == mood), Set(brief.equipment).isSuperset(of: tools),
                  brief.energy != .assembly || (minutes <= 5 && tools.isEmpty) else { return }
            options.append(RecipeSuggestion(title: title, minutes: minutes, ingredients: foods, steps: steps,
                                            servings: brief.people, equipment: tools, pantry: pantry, tags: [mood.rawValue]))
        }
        let greens = ingredient(["spinach", "lettuce", "arugula", "baby spinach"], count: 1, grams: 60)
        let tomato = ingredient(["tomato", "cucumber", "avocado"], count: 1, grams: 100)
        let fruit = ingredient(["apple", "banana", "strawberry", "blueberry", "berry", "pear"], count: 1, grams: 100)
        let chili = brief.pantry.first { $0.mentions(["chili", "chilli", "hot sauce", "sriracha"]) }
        if let base = greens ?? tomato {
            let extra = greens == nil ? nil : tomato
            let ingredients = [base, extra].compactMap { $0 }
            let step = "Wash the produce, trim and peel as needed, then chop into bite-sized pieces."
            add("Crisp \(base.name.lowercased()) salad", 5, ingredients, [step, "Toss and serve chilled."], .fresh)
            if let chili { add("Fiery chopped salad", 5, ingredients, [step, "Toss with a pinch or dash of \(chili)."], .spicy, pantry: [chili]) }
        }
        if let fruit {
            let yogurt = ingredient(["greek yogurt", "yogurt"], count: 1, grams: 150)
            let foods = [fruit, yogurt].compactMap { $0 }
            let prep = "Wash and trim the fruit. Remove any peel, core or seeds and slice."
            add("Chilled fruit cup", 5, foods, [prep, yogurt == nil ? "Chill briefly and serve." : "Layer with yogurt."], .sweet)
            add("Fresh fruit smoothie", 5, foods, [prep, "Blend with a splash of cold water until smooth."], .fresh, tools: [.blender])
            if yogurt != nil { add("Fruit yogurt bowl", 5, foods, [prep, "Fold into the yogurt."], .protein) }
        }
        if let eggs = ingredient(["egg"], count: 2, grams: 100) {
            let steps = ["Beat the eggs in a bowl. Pour into a nonstick skillet over medium-low heat.",
                         "Stir gently until fully set and cooked to 160 F (71 C) throughout."]
            add("Soft scramble", 10, [eggs], steps, .comfort, tools: [.stovetop])
            add("Fluffy scrambled eggs", 10, [eggs], steps, .protein, tools: [.stovetop])
            if let chili { add("Chili scramble", 10, [eggs], steps + ["Finish with a little \(chili)."], .spicy, tools: [.stovetop], pantry: [chili]) }
            add("Mug eggs", 8, [eggs], ["Beat two eggs per serving in separate large microwave-safe bowls.",
                "Microwave one at a time in 30-second bursts, stirring between each, until fully set at 160 F (71 C). Let stand for 2 minutes."],
                .protein, tools: [.microwave])
        }
        return options
    }
}
