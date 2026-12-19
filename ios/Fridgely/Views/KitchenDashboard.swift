import SwiftData
import SwiftUI

struct KitchenDashboard: View {
    let profile: UserProfile
    let items: [FridgeItem]
    @Binding var energy: CookingEnergy
    let remix: (Craving?) -> Void

    var body: some View {
        let kitchen = profile.kitchen
        let insights = KitchenInsights(kitchen: kitchen, memory: profile.memory, stock: items.map(\.food))
        if let trip = kitchen.trip, trip.end > .now {
            VStack(alignment: .leading, spacing: 12) {
                NavigationLink {
                    KitchenSettingsView(profile: profile)
                } label: {
                    HStack {
                        Label(trip.away(on: .now) ? "Away until \(trip.end.formatted(date: .abbreviated, time: .omitted))" : "Clear the fridge", fridgeIcon: .iconCalendar)
                        Spacer()
                        FridgeIcon(.iconPencil)
                    }
                }
                if !trip.away(on: .now) {
                    Text("Due by your return on \(trip.end.formatted(date: .abbreviated, time: .omitted))").font(FridgeType.detail)
                    if insights.rescue.isEmpty { Text("No upcoming dates to rescue.").font(FridgeType.detail) }
                    ForEach(insights.rescue.indices, id: \.self) { index in
                        let food = insights.rescue[index]
                        HStack {
                            FridgeIcon(GroceryIcon.image(for: food.name, category: food.category))
                            Text(food.name)
                            Spacer()
                            Text(food.freezerCandidate ? "Use or freeze" : "Use first").foregroundStyle(Palette.cherry)
                        }.font(FridgeType.detail)
                    }
                    if !insights.rescue.isEmpty {
                        Text("Only freeze fresh food before its use-by date. Check the package first.").font(FridgeType.caption)
                        Button("Find use-it-up recipes") { remix(nil) }.buttonStyle(PrimaryActionStyle())
                    }
                }
            }.card(fill: Palette.butter)
        }
        if items.contains(where: { $0.available }) {
            VStack(alignment: .leading, spacing: 10) {
                ViewThatFits(in: .horizontal) {
                    HStack { energyPicker }
                    VStack(alignment: .leading) { energyPicker }
                }
                ScrollView(.horizontal) {
                    HStack(spacing: 9) {
                        ForEach(Craving.allCases, id: \.self) { mood in
                            Button { remix(mood) } label: {
                                Label("\(mood.rawValue)", fridgeIcon: icon(mood), size: 24)
                                    .font(FridgeType.label)
                                    .padding(.horizontal, 14)
                                    .frame(minHeight: 46)
                                    .background(mood == .spicy ? Palette.blush : Palette.surface, in: Capsule())
                            }
                            .buttonStyle(SetupPressStyle())
                        }
                    }
                }
                .scrollIndicators(.hidden)
            }
        }
        NavigationLink {
            GroceryListView(profile: profile)
        } label: {
            HStack(spacing: 14) {
                if !items.isEmpty {
                    VStack(spacing: 0) {
                        Text("\(insights.score)").fridgeHeading(FridgeType.title, color: Palette.blue)
                        Text("of 100").font(FridgeType.caption)
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel("Fridge score \(insights.score) out of 100")
                } else { FridgeIcon(.iconBasket, size: 44) }
                VStack(alignment: .leading, spacing: 5) {
                    Text("Grocery list").font(FridgeType.label)
                    if let waste = insights.waste.first {
                        Text("\(waste.name): \(waste.reason)").font(FridgeType.detail)
                    } else {
                        Text(items.isEmpty ? "Plan your next shop" : "\(kitchen.goal.rawValue) · \(insights.summary)").font(FridgeType.detail)
                    }
                }
                Spacer(minLength: 0)
                FridgeIcon(.iconChevron, size: 16)
            }
            .card(fill: Palette.sky)
        }.buttonStyle(.plain).accessibilityIdentifier("groceryList")
        if !items.isEmpty { SourcesButton() }
    }

    @ViewBuilder private var energyPicker: some View {
        Text("Craving").cardCaption()
        Spacer(minLength: 8)
        Menu {
            Picker("Energy", selection: $energy) {
                ForEach(CookingEnergy.allCases, id: \.self) { Text($0.rawValue) }
            }
        } label: {
            Label("\(energy.rawValue)", fridgeIcon: .iconClock, size: 18)
                .font(FridgeType.detail).fixedSize(horizontal: false, vertical: true).frame(minHeight: 44)
        }
        .accessibilityLabel("Energy: \(energy.rawValue)")
    }

    private func icon(_ mood: Craving) -> ImageResource {
        switch mood {
        case .comfort: .iconSoup
        case .fresh: .iconGreens
        case .spicy: .iconPepper
        case .protein: .iconBeans
        case .sweet: .iconCake
        }
    }
}

private struct GroceryListView: View {
    let profile: UserProfile
    @Query(sort: \FridgeItem.name) private var items: [FridgeItem]
    @State private var input = ""

    var body: some View {
        let kitchen = profile.kitchen
        let memory = profile.memory
        let insights = KitchenInsights(kitchen: kitchen, memory: memory, stock: items.map(\.food))
        List {
            Section {
                NavigationLink { StoreCheckView(profile: profile) } label: {
                    Label("Store check", fridgeIcon: .iconSearch)
                }.accessibilityIdentifier("storeCheck")
                #if !IPHONE_PREVIEW
                NavigationLink { HouseholdView() } label: {
                    Label("Shared kitchen", fridgeIcon: .iconPerson)
                }
                if !Household.shared.message.isEmpty {
                    Text(Household.shared.message).font(FridgeType.detail).foregroundStyle(Palette.cherry)
                }
                #endif
            }
            Section {
                if memory.groceries.isEmpty {
                    Text("Your list is empty. Type a grocery and tap Add, or choose a suggestion.").font(FridgeType.detail)
                }
                HStack {
                    TextField("Add to grocery list", text: $input).onSubmit { addEntry() }
                    Button { addEntry() } label: { FridgeIcon(.iconPlus) }
                        .accessibilityLabel("Add to list").disabled(input.foodKey.isEmpty)
                }
                ForEach(memory.groceries) { item in
                    Button {
                        profile.memory.groceries.removeAll { $0.id == item.id }
                        Haptics.confirm()
                    } label: {
                        row(item, icon: .iconUnchecked)
                    }.accessibilityHint("Check off and remove from your list")
                    .swipeActions(allowsFullSwipe: false) {
                        if Household.shared.state.me != nil {
                            Button("Share", image: .iconSend) {
                                Task { await Household.shared.send(.init(action: .buy, label: item.name)) }
                            }.tint(Palette.violetFill)
                        }
                    }
                }
            } header: {
                Text(insights.shoppingDay.map { "Next shop · Usually \($0)" } ?? "Next shop")
            } footer: {
                Text("Check off purchases here. Add or scan them separately to update your fridge.")
            }
            if !insights.shopping.isEmpty {
                Section("Suggestions for \(kitchen.people)") {
                    ForEach(insights.shopping) { item in
                        Button {
                            profile.memory.groceries.append(item)
                            Haptics.confirm()
                        } label: { row(item, icon: .iconAdd) }
                    }
                }
            }
            if !insights.waste.isEmpty {
                Section("Often tossed") {
                    ForEach(insights.waste) { row($0, icon: .iconSoon) }
                }
            }
            Section {
                LabeledContent("\(kitchen.goal.rawValue) fridge score", value: "\(insights.score)/100")
                Text(insights.summary)
                SourcesButton()
                NavigationLink("Change my kitchen") { KitchenSettingsView(profile: profile) }
            } footer: {
                Text("Estimated from names and portions of eligible groceries, not a nutrition assessment. Weekly nudges reflect only what you log. Check labels for allergens.")
            }
        }
        .fridgeNavigationTitle(Text("Grocery list"))
        .fridgeBackground(hour: 10, framing: .list)
    }

    private func addEntry() {
        let name = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.foodKey.isEmpty else { return }
        if !profile.memory.groceries.contains(where: { $0.id == name.foodKey }) {
            profile.memory.groceries.append(.init(name: name, reason: ""))
        }
        input = ""
    }

    private func row(_ item: KitchenInsights.Suggestion, icon: ImageResource) -> some View {
        HStack(spacing: 12) {
            FridgeIcon(icon, size: 26)
            VStack(alignment: .leading, spacing: 4) {
                Text(item.name).font(FridgeType.label)
                if !item.reason.isEmpty {
                    Text(item.reason).font(FridgeType.detail).foregroundStyle(Palette.muted)
                }
            }
        }.foregroundStyle(Palette.ink)
    }
}

struct SavedMealsView: View {
    let profile: UserProfile

    var body: some View {
        let kitchen = profile.kitchen
        let memory = profile.memory
        List {
            if memory.bookmarks.isEmpty {
                Text("Tap Save recipe on a meal idea to keep it here.")
                SampleFridgeButton()
            }
            ForEach(memory.bookmarks, id: \.key) { recipe in
                DisclosureGroup(recipe.title) {
                    if kitchen.permits(recipe) {
                        Text("\(recipe.minutes) min · Serves \(recipe.servings ?? kitchen.people)")
                        ForEach(recipe.ingredients, id: \.index) { food in
                            Text("\(food.quantity.formatted()) \(food.unit) \(food.name)")
                        }
                        if let pantry = recipe.pantry, !pantry.isEmpty { Text(pantry.joined(separator: ", ")) }
                        ForEach(recipe.steps.indices, id: \.self) { Text(recipe.steps[$0]) }
                        Text("Saved for reference. Check dates, ingredients and allergens before cooking.").font(FridgeType.caption)
                    } else { Text("This recipe doesn't match your current kitchen.") }
                    ReportMenu(recipe: recipe)
                    Button("Remove bookmark") { profile.memory.bookmarks.removeAll { $0.key == recipe.key } }
                }
            }
            if !memory.tastes.likes.isEmpty {
                Section("More like this") { Text(memory.tastes.likes.joined(separator: ", ")) }
            }
            if !memory.tastes.dislikes.isEmpty {
                Section("Less like this") { Text(memory.tastes.dislikes.joined(separator: ", ")) }
            }
        }
        .fridgeNavigationTitle(Text("Saved recipes"))
        .fridgeBackground(hour: 14, framing: .list)
    }
}
