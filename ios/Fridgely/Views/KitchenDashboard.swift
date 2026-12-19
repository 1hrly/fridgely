import SwiftData
import SwiftUI

struct KitchenDashboard: View {
    let profile: UserProfile
    let items: [FridgeItem]
    @Binding var energy: CookingEnergy
    let remix: (Craving?) -> Void

    var body: some View {
        let kitchen = profile.kitchen
        let snapshot = KitchenStore.shared.snapshot
        let insights = KitchenInsights(kitchen: kitchen, memory: profile.memory, stock: items.map(\.food), rates: snapshot.rates)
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
                            }
                            .buttonStyle(KitButtonStyle(variant: .soft, tone: mood == .spicy ? .danger : .secondary))
                        }
                    }
                }
                .scrollIndicators(.hidden)
            }
        }
        NavigationLink {
            GroceryListView(profile: profile)
        } label: {
            HStack(spacing: DS.itemSpacing) {
                if !items.isEmpty {
                    VStack(spacing: 0) {
                        Text("\(insights.score)").liveValue().frame(minWidth: DS.amountWidth).fridgeHeading(FridgeType.title, color: Palette.blue)
                        Text("of 100").font(FridgeType.caption)
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel("Fridge score \(insights.score) out of 100")
                } else { FridgeIcon(.iconBasket, size: 44) }
                VStack(alignment: .leading, spacing: 5) {
                    Text("Grocery list").font(FridgeType.label)
                    if !snapshot.groceries.isEmpty {
                        Text("\(KitchenStore.shared.groceries(for: profile).count) on your list").font(FridgeType.detail)
                    }
                    if let waste = insights.waste.first {
                        Text("\(waste.name): \(waste.reason)").font(FridgeType.detail)
                    } else {
                        Text(items.isEmpty ? "Plan your next shop" : "\(kitchen.goal.rawValue) · \(insights.summary)").font(FridgeType.detail)
                    }
                }
                Spacer(minLength: 0)
                FridgeIcon(.kitChevronRight, size: 16)
            }
            .card(fill: Palette.sky)
        }.buttonStyle(.plain).accessibilityIdentifier("groceryList")
        if snapshot.pool.calories > 0 || snapshot.rescued > 0 || snapshot.wasted > 0 || !snapshot.rescueIds.isEmpty {
            KitchenTotals(snapshot: snapshot, kitchen: kitchen, items: items, saved: profile.memory.bookmarks)
        }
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
            Label("\(energy.rawValue)", fridgeIcon: .kitClock, size: 18)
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

private struct KitchenTotals: View {
    let snapshot: KitchenSnapshot
    let kitchen: Kitchen
    let items: [FridgeItem]
    let saved: [RecipeSuggestion]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("From known portions").cardCaption()
            let protein = snapshot.today.protein
            let calories = snapshot.today.calories
            Text("Today: \(Int(calories.rounded())) kcal, \(Int(protein.rounded())) g protein")
                .font(FridgeType.label).liveValue()
            if let goal = kitchen.dailyProtein, goal > 0 {
                HStack {
                    KitCircularProgress(value: protein, total: goal).accessibilityLabel("Daily protein")
                    Text("\(Int(protein.rounded())) of \(goal.formatted()) g protein").font(FridgeType.detail)
                }
            }
            if let goal = kitchen.dailyKcal, goal > 0 {
                HStack {
                    KitCircularProgress(value: calories, total: goal, color: Palette.blue).accessibilityLabel("Daily calories")
                    Text("\(Int(calories.rounded())) of \(goal.formatted()) kcal").font(FridgeType.detail)
                }
            }
            Text("\(Int(snapshot.pool.protein.rounded())) g protein available").liveValue()
            if let days = snapshot.proteinDays {
                Text("About \(days.formatted(.number.precision(.fractionLength(1)))) days at your target")
            }
            if snapshot.rescued > 0 || snapshot.wasted > 0 {
                Text("Rescued \(snapshot.rescued.formatted(.currency(code: "USD"))) / wasted \(snapshot.wasted.formatted(.currency(code: "USD")))")
                    .liveValue().animation(.snappy, value: snapshot.rescued)
            }
            if snapshot.urgentRescued > 0 {
                Text("Of that, \(snapshot.urgentRescued.formatted(.currency(code: "USD"))) was used in the final 36 hours.")
            }
            ForEach(snapshot.frequentWaste.sorted(), id: \.self) { id in
                if let name = IngredientCatalog.standard.ingredients[id]?.names.first {
                    Label("\(name) tossed at least 3 times. Try a smaller pack.", fridgeIcon: .iconSoon)
                }
            }
            ForEach(snapshot.rescueIds.prefix(3), id: \.self) { id in
                if let item = items.first(where: { $0.id == id }), kitchen.permits(item.name) {
                    Label("Use \(item.name) first. It may expire before you finish it.", fridgeIcon: .iconSoon)
                }
            }
            if let best = snapshot.recipes.first(where: { $0.maxServings >= kitchen.people && $0.rescueScore > 0 }),
               let recipe = saved.first(where: { $0.key == best.id }) {
                Label("Rescue recipe: \(recipe.title)", fridgeIcon: .kitBookOpen)
            }
            SourcesButton()
        }.font(FridgeType.detail).card()
    }
}

struct GroceryListView: View {
    let profile: UserProfile
    @Query(sort: \FridgeItem.name) private var items: [FridgeItem]
    @State private var input = ""

    var body: some View {
        let kitchen = profile.kitchen
        let memory = profile.memory
        let groceries = KitchenStore.shared.groceries(for: profile)
        let insights = KitchenInsights(kitchen: kitchen, memory: memory, stock: items.filter { $0.frozenAt == nil }.map(\.food),
                                       rates: KitchenStore.shared.snapshot.rates)
        List {
            Section {
                NavigationLink { StoreCheckView(profile: profile) } label: {
                    Label("Store check", fridgeIcon: .kitSearch)
                }.accessibilityIdentifier("storeCheck")
                #if !IPHONE_PREVIEW
                NavigationLink { HouseholdView() } label: {
                    Label("Shared kitchen", fridgeIcon: .kitUser)
                }
                if !Household.shared.message.isEmpty {
                    KitAlert(message: Household.shared.message, tone: .info)
                }
                #endif
            }
            Section {
                if groceries.isEmpty {
                    KitEmptyMessage(title: "Your list is empty", detail: "Type a grocery and tap Add, or choose a suggestion.", mascot: .fridgeList)
                }
                HStack {
                    TextField("Add to grocery list", text: $input).onSubmit { addEntry() }.kitInput()
                    Button { addEntry() } label: { FridgeIcon(.kitPlus) }
                        .buttonStyle(KitButtonStyle(variant: .solid, uniform: true))
                        .accessibilityLabel("Add to list").disabled(input.foodKey.isEmpty)
                }
                ForEach(groceries) { item in
                    Button {
                        KitchenStore.shared.checkOff(item, profile: profile)
                        Haptics.confirm()
                    } label: {
                        row(item, icon: .kitSquareCheckboxUnchecked)
                    }.accessibilityHint("Check off and remove from your list")
                    .swipeActions(allowsFullSwipe: false) {
                        if Household.shared.state.me != nil {
                            Button("Share", image: .kitShare) {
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
                    ForEach(insights.shopping.filter { pick in !groceries.contains { $0.id == pick.id } }) { item in
                        Button {
                            profile.memory.groceries.append(item)
                            Haptics.confirm()
                        } label: { row(item, icon: .kitPlus) }.buttonStyle(KitButtonStyle(variant: .ghost))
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
        .fridgeBackground(framing: .list)
    }

    private func addEntry() {
        let name = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.foodKey.isEmpty else { return }
        if !KitchenStore.shared.groceries(for: profile).contains(where: { $0.id == name.foodKey }) {
            profile.memory.groceries.append(.init(name: name, reason: ""))
        }
        input = ""
    }

    private func row(_ item: KitchenInsights.Suggestion, icon: ImageResource) -> some View {
        HStack(spacing: DS.itemSpacing) {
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
                KitEmptyMessage(title: "No saved recipes yet", detail: "Tap Save on a meal idea to keep it here.", mascot: .fridgeDeck)
                SampleFridgeButton()
            }
            ForEach(memory.bookmarks, id: \.key) { recipe in
                DisclosureGroup(recipe.title) {
                    if kitchen.permits(recipe) {
                        Text("\(recipe.minutes) min · Serves \(recipe.servings ?? kitchen.people)")
                        if let match = KitchenStore.shared.snapshot.recipes.first(where: { $0.id == recipe.key }) {
                            Text("\(match.coverage.formatted(.percent.precision(.fractionLength(0)))) covered. Max \(match.maxServings) servings with current stock.")
                        }
                        ForEach(recipe.ingredients, id: \.index) { food in
                            Text("\(food.quantity.formatted()) \(food.unit) \(food.name)")
                        }
                        if let pantry = recipe.pantry, !pantry.isEmpty { Text(pantry.joined(separator: ", ")) }
                        ForEach(recipe.steps.indices, id: \.self) { Text(recipe.steps[$0]) }
                        Text("Saved for reference. Check dates, ingredients and allergens before cooking.").font(FridgeType.caption)
                    } else { Text("This recipe doesn't match your current kitchen.") }
                    ReportMenu(recipe: recipe)
                    Button("Remove bookmark") { profile.memory.bookmarks.removeAll { $0.key == recipe.key } }.buttonStyle(KitButtonStyle(variant: .ghost))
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
        .fridgeBackground(framing: .list)
    }
}

struct TripNotice: View {
    let profile: UserProfile
    let items: [FridgeItem]
    let remix: (Craving?) -> Void

    var body: some View {
        let kitchen = profile.kitchen
        let snapshot = KitchenStore.shared.snapshot
        let insights = KitchenInsights(kitchen: kitchen, memory: profile.memory, stock: items.map(\.food), rates: snapshot.rates)
        if let trip = kitchen.trip, trip.end > .now {
            VStack(alignment: .leading, spacing: DS.itemSpacing) {
                NavigationLink {
                    KitchenSettingsView(profile: profile)
                } label: {
                    HStack {
                        Label(trip.away(on: .now) ? "Away until \(trip.end.formatted(date: .abbreviated, time: .omitted))" : "Clear the fridge", fridgeIcon: .kitCalendar)
                        Spacer()
                        FridgeIcon(.kitEdit)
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
                        Button("Find use-it-up recipes") { remix(nil) }.buttonStyle(KitButtonStyle())
                    }
                }
            }.card()
        }
    }
}
