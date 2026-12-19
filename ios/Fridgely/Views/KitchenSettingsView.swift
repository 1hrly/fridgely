import SwiftData
import SwiftUI

extension Array where Element == String {
    var validFoodList: Bool {
        count <= 30 && allSatisfy { !$0.foodKey.isEmpty && $0.utf16.count <= 100 }
    }
}

struct FoodListField: View {
    let title: String
    @Binding var values: [String]
    @State private var input = ""
    @State private var draftIndex: Int?
    @FocusState private var focused: Bool

    // Keep even an unsubmitted last tag in the binding: Save must never lose an exclusion.
    private func update(_ text: String) {
        var tags = values
        if let draftIndex, tags.indices.contains(draftIndex) { tags.remove(at: draftIndex) }
        let parts = text.components(separatedBy: CharacterSet(charactersIn: ",;\n"))
        tags += parts.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        input = parts.last ?? ""
        draftIndex = input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : tags.indices.last
        values = tags
    }

    private func commit() {
        draftIndex = nil
        input = ""
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(FridgeType.label)
            if values.count > (draftIndex == nil ? 0 : 1) {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 120), spacing: DS.itemSpacing)], spacing: DS.itemSpacing) {
                    ForEach(values.indices, id: \.self) { index in
                        if index != draftIndex {
                            let tag = values[index]
                            Button {
                                commit()
                                values.remove(at: index)
                            } label: {
                                HStack(spacing: 4) {
                                    Text(tag).lineLimit(1)
                                    Spacer(minLength: 0)
                                    FridgeIcon(.kitX, size: 16)
                                }
                                .frame(height: DS.chipHeight - DS.small).kitBadge(.discovery)
                                .frame(minHeight: KitToken.control).contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Remove \(tag)")
                        }
                    }
                }
            }
            TextField("Separate with commas", text: Binding(get: { input }, set: { update($0) }))
                .focused($focused)
                .kitInput(focused: focused, invalid: !values.validFoodList)
                .accessibilityLabel(title)
                .autocorrectionDisabled()
                .onSubmit { commit() }
                .onChange(of: focused) { if !focused { commit() } }
            if !values.validFoodList {
                KitAlert(message: "Use up to 30 names, each 1-100 characters long.")
            }
        }
    }
}

struct KitchenSettingsView: View {
    let profile: UserProfile
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var kitchen: Kitchen
    @State private var name: String
    @State private var authorizing = false
    @State private var problem: String?

    init(profile: UserProfile) {
        self.profile = profile
        _kitchen = State(initialValue: profile.kitchen)
        _name = State(initialValue: profile.name)
    }

    var body: some View {
        Form {
            Section("At home") {
                TextField("Your name (optional)", text: $name)
                    .kitInput()
                KitchenPreferences(kitchen: $kitchen)
                KitRadioGroup(title: "Skill", selection: $kitchen.confident,
                              options: [("Beginner", false), ("Confident", true)])
            }
            Section {
                FoodListField(title: "Allergies or exclusions", values: $kitchen.avoid)
                FoodListField(title: "Always in my pantry", values: $kitchen.pantry)
                ForEach(kitchen.pantryCandidates(from: profile.memory).prefix(5), id: \.self) { name in
                    Button {
                        kitchen.pantry.append(name)
                        Haptics.tick()
                    } label: {
                        Label("Remember \(name)", fridgeIcon: .iconJar)
                    }
                }
            } footer: {
                Text("Add staples like olive oil, garlic or soy sauce once. They won't be deducted. Filters can't check product labels or cross-contact. Always verify ingredients.")
            }
            Section("Appliances") {
                KitchenAppliances(kitchen: $kitchen)
            }
            Section {
                TextField("Daily protein (g)", value: $kitchen.dailyProtein, format: .number).keyboardType(.numberPad).kitInput()
                TextField("Daily calories (kcal)", value: $kitchen.dailyKcal, format: .number).keyboardType(.numberPad).kitInput()
                ForEach(IngredientCatalog.standard.ingredients.keys.sorted(), id: \.self) { id in
                    if let entry = IngredientCatalog.standard.ingredients[id], let name = entry.names.first {
                        staple(id, name: name, unit: entry.unit)
                    }
                }
            } header: {
                Text("Optional targets and restocks")
            } footer: {
                Text("Turn on staples to add them to your list at the threshold or when less than 36 hours remain. These estimates use logged portions, not medical guidance.")
            }
            Section {
                Picker("Freshness", selection: $kitchen.freshness) {
                    ForEach(FreshnessMode.allCases, id: \.self) { Text($0.rawValue) }
                }.kitSelectControl()
                Toggle("Learn my check-in time", isOn: $kitchen.smartTiming)
                Toggle("Include recipe ideas", isOn: $kitchen.recipeAlerts)
            } header: {
                Text("Check-ins")
            } footer: {
                Text("Enable reminders on the dashboard. Strict checks 3 days early, Standard 1 day early and Low-waste on the date. Check for spoilage and follow use-by dates in every mode. Repeat waste gets 2 extra days' notice.")
            }
            tripSection
            #if !IPHONE_PREVIEW
            Section {
                TextField("City for weather (optional)", text: $kitchen.weatherCity).kitInput()
                Link("Weather by Open-Meteo", destination: URL(string: "https://open-meteo.com/")!).kitTextLink()
                // Swift 6.3 crashes during code generation with a direct method reference here.
                Toggle("Apple Health workouts", isOn: Binding(get: { kitchen.useWorkouts }, set: { enableHealth($0) }))
                    .disabled(authorizing)
                if authorizing { KitLoading(label: "Requesting Apple Health access") }
            } header: {
                Text("Meal ideas")
            } footer: {
                Text("Enter a city to look up its weather with Open-Meteo when you request recipes. Clear it to opt out. With Health access, 45 minutes of workouts today moves protein picks up on this iPhone. No workout data is sent. Manage read access in Health.")
            }
            #endif
            Section {
                Button("Save kitchen", action: save).buttonStyle(KitButtonStyle())
                    .disabled(!canSave)
            } footer: {
                Text("Your history stays here. For AI recipes, Wherearound AI receives kitchen preferences, exclusions, meal and portion preferences, priority groceries and weather, not your name, city or trip dates.")
            }
        }
        .tint(Palette.violetFill)
        .scrollDismissesKeyboard(.interactively)
        .fridgeBackground(framing: .list)
        .fridgeNavigationTitle(Text("My kitchen"))
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Save", action: save).disabled(!canSave)
            }
        }
        .alert("Couldn't update your kitchen", isPresented: .constant(problem != nil)) {
            Button("OK") { problem = nil }
        } message: { Text(problem ?? "") }
    }

    private var tripSection: some View {
        Section {
            Toggle("Away mode", isOn: Binding(get: { kitchen.trip != nil }, set: { enabled in
                let tomorrow = Calendar.current.date(byAdding: .day, value: 1, to: .now) ?? .now
                kitchen.trip = enabled ? Trip(departure: tomorrow, days: 4) : nil
            }))
            if let trip = Binding($kitchen.trip) {
                DatePicker("Leave", selection: trip.departure,
                           in: min(trip.wrappedValue.start, Calendar.current.startOfDay(for: .now))...,
                           displayedComponents: .date)
                KitStepper("Away for \(trip.wrappedValue.days) days", value: trip.days, in: 1...365)
                LabeledContent("Back", value: trip.wrappedValue.end.formatted(date: .abbreviated, time: .omitted))
            }
        } footer: {
            Text("See what to use or freeze before you leave. Check-ins pause while you're away and resume on your return.")
        }
    }

    private func staple(_ id: String, name: String, unit: IngredientCatalog.Unit) -> some View {
        let step = unit == .pcs ? 1.0 : 50.0
        let suffix = unit.rawValue
        func set(_ value: UserTargets.Staple?) {
            var staples = kitchen.staples ?? [:]
            staples[id] = value
            kitchen.staples = staples
        }
        return VStack(alignment: .leading) {
            Toggle(name, isOn: Binding(get: { kitchen.staples?[id] != nil }, set: { enabled in
                let low = unit == .pcs ? 3.0 : unit == .ml ? 250.0 : 100.0
                set(enabled ? .init(threshold: low, target: low * 4) : nil)
            }))
            if let rule = kitchen.staples?[id] {
                KitStepper("At \(Int(rule.threshold)) \(suffix)", value: Binding(get: { rule.threshold }, set: {
                    set(.init(threshold: $0, target: rule.target))
                }), in: 0...(rule.target - step), step: step)
                KitStepper("Fill to \(Int(rule.target)) \(suffix)", value: Binding(get: { rule.target }, set: {
                    set(.init(threshold: rule.threshold, target: $0))
                }), in: (rule.threshold + step)...(step * 200), step: step)
            }
        }
    }

    private var canSave: Bool {
        !authorizing && kitchen.avoid.validFoodList && kitchen.pantry.validFoodList &&
            [kitchen.dailyKcal, kitchen.dailyProtein].compactMap { $0 }.allSatisfy { (1...100000).contains($0) }
    }

    #if !IPHONE_PREVIEW
    private func enableHealth(_ enabled: Bool) {
        guard enabled else { kitchen.useWorkouts = false; return }
        authorizing = true
        Task {
            defer { authorizing = false }
            do {
                try await MealContext.enableWorkouts()
                kitchen.useWorkouts = true
            } catch { problem = "Health isn't available. You can still get meal ideas." }
        }
    }
    #endif

    private func save() {
        do {
            try context.save()
            kitchen.weatherCity = kitchen.weatherCity.trimmingCharacters(in: .whitespacesAndNewlines)
            profile.kitchen = kitchen
            profile.name = name.trimmingCharacters(in: .whitespacesAndNewlines)
            try context.save()
            Haptics.confirm()
            dismiss()
        } catch {
            context.rollback()
            problem = "Check your settings and try again."
        }
    }
}
