import SwiftUI

struct RecipeIdeasView: View {
    struct Option {
        let recipe: RecipeSuggestion
        let batch: AssistantUpdate
    }

    let options: [Option]
    let profile: UserProfile
    let mood: Craving?
    let weather: String?
    let recovery: Bool
    let cook: (AssistantUpdate) -> Void
    let skip: (RecipeSuggestion) -> Void
    let start: () -> Void
    let save: (RecipeSuggestion) -> Void
    let swap: (String, String) -> Void
    let available: [FridgeItem]

    var body: some View {
        if options.isEmpty {
            HStack(spacing: 12) {
                FridgeMark(image: .fridgeChef).frame(width: 78, height: 78)
                #if IPHONE_PREVIEW
                Text("No offline match. Try eggs with a stovetop, or fresh fruit with yogurt.")
                #else
                Text("No more matches. Try a different craving or add a few more groceries.")
                #endif
            }
        }
        if recovery { Label("Protein picks first after today's workout", fridgeIcon: .iconStars) }
        if let weather {
            Link("\(weather.capitalized) today · Weather by Open-Meteo", destination: URL(string: "https://open-meteo.com/")!)
                .font(FridgeType.detail)
        }
        if !profile.kitchen.avoid.isEmpty {
            Text("Check labels and cross-contact risks. Recipe suggestions can't verify allergens.")
                .font(FridgeType.detail).foregroundStyle(Palette.cherry)
        }
        if let option = options.first {
            card(option)
            details(option).padding(18).softSurface()
        }
    }

    private func details(_ option: Option) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("From your fridge").cardCaption()
            ForEach(option.recipe.ingredients.indices, id: \.self) { index in
                let ingredient = option.recipe.ingredients[index]
                let edit = option.batch.edits[index]
                let amount = [ingredient.quantity.formatted(), ingredient.unit].filter { !$0.isEmpty }.joined(separator: " ")
                HStack(spacing: 12) {
                    FridgeIcon(GroceryIcon.image(for: ingredient.name, category: edit.before?.food.category), size: 36)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("\(amount) \(ingredient.name)")
                        Text(edit.after.map { "\($0.food.amount) left" } ?? "Uses the last of it")
                            .font(FridgeType.detail)
                            .foregroundStyle(Palette.muted)
                        if let expiry = edit.before?.expiresAt {
                            Text("Expires \(expiry.formatted(date: .abbreviated, time: .omitted))")
                                .font(FridgeType.detail)
                                .foregroundStyle(Palette.muted)
                        }
                    }
                }
                .accessibilityElement(children: .combine)
                #if !IPHONE_PREVIEW
                let alternatives = substitutes(for: ingredient.name, in: option)
                if !alternatives.isEmpty {
                    Menu {
                        ForEach(alternatives) { item in
                            Button(item.name) { swap(edit.id, item.id) }
                        }
                    } label: {
                        Label("Swap \(ingredient.name) and remix", fridgeIcon: .iconRefresh, size: 18)
                            .font(FridgeType.detail)
                    }
                }
                #endif
            }
            if let pantry = option.recipe.pantry, !pantry.isEmpty {
                Text("From the pantry: \(pantry.joined(separator: ", "))").font(FridgeType.detail)
            }
            Text("How to make it").cardCaption().padding(.top, 4)
            ForEach(option.recipe.steps.indices, id: \.self) { index in
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text("\(index + 1).").font(FridgeType.label).foregroundStyle(Palette.cherry)
                    Text(option.recipe.steps[index]).lineSpacing(3)
                }
            }
            Text("Mark as cooked to subtract these amounts. You can undo it here.")
                .font(FridgeType.detail)
                .foregroundStyle(Palette.muted)
                .padding(.top, 4)
            Button {
                cook(option.batch)
            } label: {
                Label("I cooked this", fridgeIcon: .iconDone).frame(maxWidth: .infinity)
            }
            .buttonStyle(PrimaryActionStyle())
            .accessibilityIdentifier("cookRecipe")
        }
    }

    private func substitutes(for name: String, in option: Option) -> [FridgeItem] {
        let groups = FoodGroup.allCases.filter { $0 != .economical && $0.matches(name) }
        let used = Set(option.batch.edits.map(\.id))
        return available.filter { item in
            !used.contains(item.id) && item.name.foodKey != name.foodKey && groups.contains { $0.matches(item.name) }
        }
    }

    private func card(_ option: Option) -> some View {
        let recipe = option.recipe
        return SwipeCard(left: "Skip", right: "Start cooking", up: "Save",
                         onLeft: { skip(recipe) }, onRight: start, onUp: { save(recipe) }) {
            VStack(spacing: 10) {
                HStack {
                    Text(mood?.rawValue ?? "From your fridge").font(FridgeType.label)
                    Spacer()
                    Text("\(options.count) left").font(FridgeType.caption)
                }
                HStack(spacing: -12) {
                    ForEach(recipe.ingredients.prefix(3), id: \.index) { ingredient in
                        FridgeIcon(GroceryIcon.image(for: ingredient.name), size: 76)
                    }
                }
                Text(recipe.title).fridgeHeading().multilineTextAlignment(.center)
                Label("\(recipe.minutes) min · Serves \(recipe.servings ?? profile.kitchen.people)", fridgeIcon: .iconClock, size: 18)
                    .font(FridgeType.detail)
                if let macros = recipe.nutrition { MacroLabel(macros: macros, perServing: true) }
                Text("Swipe left to skip, up to save, right to cook.").font(FridgeType.caption)
                    .multilineTextAlignment(.center).foregroundStyle(Palette.muted)
            }
            .padding(18)
            .softSurface(fill: Palette.butter)
            .background {
                if options.count > 1 {
                    RoundedRectangle(cornerRadius: 22).fill(Palette.blush).padding(.horizontal, 10).offset(y: 7)
                }
            }
        }
        .accessibilityIdentifier("dinnerCard")
    }
}
