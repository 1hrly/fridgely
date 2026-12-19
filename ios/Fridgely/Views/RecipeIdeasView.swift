import SwiftUI

struct RecipeIdeasView: View {
    struct Option {
        let recipe: RecipeSuggestion
        let batch: AssistantUpdate
    }

    let options: [Option]
    let cook: (AssistantUpdate) -> Void
    @State private var selected: Int? = 0

    var body: some View {
        HStack(spacing: 12) {
            FridgeMark(image: .fridgeChef).frame(width: 78, height: 78)
            if options.isEmpty {
                Text("No meal ideas yet. Add a few more groceries and try again.")
            } else {
                Text("Cook what you have").fridgeHeading(FridgeType.heading)
            }
        }
        ForEach(options.indices, id: \.self) { index in
            let option = options[index]
            VStack(alignment: .leading, spacing: 16) {
                Button {
                    Haptics.tap()
                    selected = selected == index ? nil : index
                } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(option.recipe.title).font(FridgeType.label)
                            Label("\(option.recipe.minutes) min", fridgeIcon: .iconClock, size: 18)
                                .font(FridgeType.detail).foregroundStyle(Palette.muted)
                        }
                        Spacer()
                        FridgeIcon(.iconChevron, size: 16)
                            .rotationEffect(.degrees(selected == index ? 90 : 0))
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected == index ? .isSelected : [])
                if selected == index { details(option) }
            }
            .padding(18)
            .foregroundStyle(Palette.ink)
            .softSurface()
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
            }
            Text("How to make it").cardCaption().padding(.top, 4)
            ForEach(option.recipe.steps.indices, id: \.self) { index in
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text("\(index + 1).").font(FridgeType.label).foregroundStyle(Palette.muted)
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
}
