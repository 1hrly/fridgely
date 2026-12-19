import SwiftUI
import UIKit

struct SampleFridgeButton: View {
    var profile: UserProfile? = nil
    @State private var showing = false

    var body: some View {
        Button { showing = true } label: {
            Label("Try Sample Fridge", fridgeIcon: .iconBasket).font(FridgeType.label).frame(minHeight: 44)
        }
        .buttonStyle(KitButtonStyle(variant: .ghost))
        .sheet(isPresented: $showing) { SampleFridgeView(profile: profile) }
    }
}

struct SampleFridgeView: View {
    let profile: UserProfile?
    @Environment(\.dismiss) private var dismiss
    @State private var stock = examples
    @State private var generated: [RecipeSuggestion]?
    @State private var activity: String?
    @State private var message: String?

    private static let examples: [AssistantFood] = [
        ("Tomato", 4, 1), ("Grapes", 1, 2), ("Eggs", 4, 6), ("Bell pepper", 1, 4),
        ("Cheese", 1, 8), ("Carrots", 5, 9), ("Lemons", 2, 7), ("Onions", 2, 12),
        ("Oranges", 3, 10), ("Butter", 1, 14), ("Pickles", 1, 21), ("Soy sauce", 1, 30)
    ].map { name, count, days in
        let date = Calendar.current.date(byAdding: .day, value: days, to: .now)
        return AssistantFood(name: name, category: nil, quantity: Double(count), unit: nil,
                             expiry: date?.formatted(AssistantFood.dateFormat))
    }

    private func brief(for stock: [AssistantFood]) -> RecipeBrief {
        RecipeBrief(kitchen: Kitchen(), memory: KitchenMemory(), stock: stock, mood: nil, energy: .automatic, weather: nil)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if let photo = UIImage(named: "SampleFridge.jpg") {
                        Image(uiImage: photo).resizable().scaledToFit().frame(maxHeight: 305)
                            .frame(maxWidth: .infinity).background(Palette.ink, in: RoundedRectangle(cornerRadius: DS.cardRadius))
                            .clipShape(RoundedRectangle(cornerRadius: DS.cardRadius))
                            .accessibilityLabel("Open fridge with eggs, fruit and vegetables")
                    }
                    Text(generated == nil ? "12 groceries, 2 coming up" : "AI found \(stock.count) groceries").fridgeHeading()
                    Text(generated == nil ? "Example dates and meals for a sample kitchen, not your dietary settings. Nothing is saved." : "Live results for the sample photo only. Unknown dates stay blank. Your own groceries haven't changed.")
                        .font(FridgeType.detail)
                    if let profile {
                        Button("Scan sample and suggest recipes with AI") {
                            Task { await scan(profile) }
                        }
                        .buttonStyle(KitButtonStyle(variant: .soft, tone: .discovery, loading: activity != nil))
                        .disabled(activity != nil)
                    }
                    if let activity { KitLoading(label: activity, kind: .generation) }
                    if let message { KitAlert(message: message) }
                    NavigationLink {
                        recipes
                    } label: {
                        Text("See sample recipes").frame(maxWidth: .infinity)
                    }.buttonStyle(KitButtonStyle())
                    ForEach(stock.indices, id: \.self) { index in
                        let food = stock[index]
                        HStack {
                            FridgeIcon(GroceryIcon.image(for: food.name), size: 34)
                            Text(food.name)
                            Spacer()
                            Text(food.expiry ?? "No date").font(FridgeType.detail)
                                .foregroundStyle(generated == nil && index < 2 ? Palette.violetFill : Palette.ink)
                        }.padding(12).softSurface()
                    }
                    SourcesButton()
                    Link("Photo: W.carter, Wikimedia Commons (resized)", destination: URL(string: "https://commons.wikimedia.org/wiki/File:Open_refrigerator_with_food_at_night.jpg")!).kitTextLink()
                    Link("Photo licensed under CC BY-SA 4.0", destination: URL(string: "https://creativecommons.org/licenses/by-sa/4.0/")!).kitTextLink()
                }.padding(DS.screenPadding)
            }
            .fridgeBackground()
            .fridgeNavigationTitle(Text("Sample fridge"))
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }

    private var recipes: some View {
        let ideas = generated ?? OfflineRecipes.ideas(stock: stock, brief: brief(for: stock))
        return List {
            Text("Sample kitchen only. Check ingredients and allergens before cooking.")
            if ideas.isEmpty {
                Button("No matches. Show offline examples") { stock = Self.examples; generated = nil }.buttonStyle(KitButtonStyle(variant: .soft))
            }
            ForEach(ideas.indices, id: \.self) { index in
                let idea = ideas[index]
                Section {
                    Text(idea.title).fridgeHeading(FridgeType.heading)
                    Text("\(idea.minutes) min").font(FridgeType.detail)
                    ForEach(idea.steps.indices, id: \.self) { Text(idea.steps[$0]) }
                    if let macros = idea.nutrition { MacroLabel(macros: macros, perServing: true) }
                    if generated != nil { ReportMenu(recipe: idea) }
                }
            }
            SourcesButton()
        }
        .fridgeBackground(framing: .list)
        .fridgeNavigationTitle(Text("Sample recipes"))
    }

    // Do not use the real inventory, recipe preferences, or SwiftData even on a live run.
    private func scan(_ profile: UserProfile) async {
        guard activity == nil, let image = UIImage(named: "SampleFridge.jpg"), let data = ImageCompressor.jpeg(from: image) else { return }
        activity = "Scanning the sample fridge"
        message = nil
        defer { activity = nil }
        do {
            let plan = try await APIClient.shared.scan(photo: data, inventory: [], consent: AIConsent(profile))
            let found = plan.changes.compactMap(\.item)
            guard !found.isEmpty else {
                message = "No groceries detected. You can still explore the example list."
                return
            }
            activity = "Generating sample recipes"
            let ideas = try await APIClient.shared.recipes(inventory: found, kitchen: brief(for: found), consent: AIConsent(profile))
            stock = found
            generated = ideas
        } catch { message = error.localizedDescription }
    }
}
