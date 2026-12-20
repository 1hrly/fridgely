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
            KitEmptyMessage(title: "No more matches", detail: "Try a different craving or add a few more groceries.", mascot: .fridgeRemix)
        }
        if recovery { Label("Protein picks first after today's workout", fridgeIcon: .kitSparkles) }
        if let weather {
            Link("\(weather.capitalized) today · Weather by Open-Meteo", destination: URL(string: "https://open-meteo.com/")!).kitTextLink()
                .font(FridgeType.detail)
        }
        if !profile.kitchen.avoid.isEmpty {
            KitAlert(message: "Check labels and cross-contact risks. Recipe suggestions can't verify allergens.", tone: .warning)
        }
        if let option = options.first {
            card(option)
            details(option).padding(DS.cardPadding).softSurface()
        }
    }

    private func details(_ option: Option) -> some View {
        VStack(alignment: .leading, spacing: DS.itemSpacing) {
            Text("From your fridge").cardCaption()
            ForEach(option.recipe.ingredients.indices, id: \.self) { index in
                let ingredient = option.recipe.ingredients[index]
                let edit = option.batch.edits[index]
                let current = available.first { $0.id == edit.id && $0.available }
                let amount = [ingredient.quantity.formatted(), ingredient.unit].filter { !$0.isEmpty }.joined(separator: " ")
                HStack(spacing: DS.itemSpacing) {
                    FridgeIcon(GroceryIcon.image(for: ingredient.name, category: edit.before?.food.category), size: 36)
                    VStack(alignment: .leading, spacing: 3) {
                        GroceryLine {
                            Text(ingredient.name).font(FridgeType.label)
                        } amount: {
                            Text(amount).font(FridgeType.label)
                        }
                        if current?.batch != edit.before?.batch {
                            KitAlert(message: "Stock changed. Refresh recipes before cooking.", tone: .warning)
                        } else {
                            Text(edit.after.map { "\($0.food.amount) left" } ?? "Uses the last of it")
                                .font(FridgeType.detail)
                                .foregroundStyle(Palette.muted)
                        }
                        if let expiry = current?.effectiveExpiry {
                            Text(current?.expiresAt == nil
                                 ? ExpiryText.relative(expiry, estimated: true)
                                 : "Expires \(expiry.formatted(date: .abbreviated, time: .omitted))")
                                .font(FridgeType.detail)
                                .foregroundStyle(Palette.muted)
                        }
                    }
                }
                .accessibilityElement(children: .combine)
                let alternatives = substitutes(for: ingredient.name, in: option)
                if !alternatives.isEmpty {
                    Menu {
                        ForEach(alternatives) { item in
                            Button(item.name) { swap(edit.id, item.id) }
                        }
                    } label: {
                        Label("Swap \(ingredient.name) and remix", fridgeIcon: .kitRegenerate, size: 18)
                            .font(FridgeType.detail)
                    }
                }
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
                Label("I cooked this", fridgeIcon: .kitCheckCircle).frame(maxWidth: .infinity)
            }
            .buttonStyle(KitButtonStyle())
            .disabled(!option.batch.edits.allSatisfy { edit in
                available.contains { $0.id == edit.id && $0.batch == edit.before?.batch && $0.available }
            })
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
                    Text("\(options.count) left").kitBadge(.discovery)
                }
                HStack(spacing: -12) {
                    ForEach(recipe.ingredients.prefix(3), id: \.index) { ingredient in
                        FridgeIcon(GroceryIcon.image(for: ingredient.name), size: 76)
                    }
                }
                Text(recipe.title).fridgeHeading().gridTitle().minimumScaleFactor(0.75).multilineTextAlignment(.center)
                if let match = KitchenStore.shared.matches([recipe], items: available, servings: profile.kitchen.people).first {
                    Label("\(recipe.minutes) min · Max \(match.maxServings) servings in stock", fridgeIcon: .kitClock, size: 18)
                        .font(FridgeType.detail)
                    Text("Recipe for \(recipe.servings ?? profile.kitchen.people) · \(match.coverage.formatted(.percent.precision(.fractionLength(0)))) covered")
                        .font(FridgeType.caption)
                }
                if let macros = recipe.nutrition { MacroLabel(macros: macros, perServing: true) }
                Text("Swipe left to skip, up to save, right to cook.").font(FridgeType.caption)
                    .multilineTextAlignment(.center).foregroundStyle(Palette.muted)
            }
            .padding(DS.cardPadding)
            .deckSlot()
            .softSurface()
            .background {
                if options.count > 1 {
                    RoundedRectangle(cornerRadius: DS.cardRadius).fill(Palette.blush).padding(.horizontal, 10).offset(y: 7)
                }
            }
        }
        .accessibilityIdentifier("dinnerCard")
    }
}
