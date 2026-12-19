import SwiftData
import SwiftUI
import UIKit

struct MacroLabel: View {
    let macros: NutritionEstimate
    var perServing = false

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text("~\(macros.calories) kcal\(perServing ? " per serving" : "")").font(FridgeType.label)
            Text("\(macros.protein)g protein · \(macros.carbs)g carbs · \(macros.fat)g fat")
                .font(FridgeType.detail)
        }.liveValue().accessibilityElement(children: .combine)
        SourcesButton()
    }
}

struct PlateReview: View {
    let plate: PlateEstimate
    let original: [AssistantUpdate.Snapshot]
    let thumbnail: Data?
    let recentlyCooked: Set<String>
    let confirm: (PlateEstimate, Data?) -> Void
    let retake: () -> Void
    let errorMessage: String?
    @State private var amounts: [String] = []
    @State private var excluded = Set<Int>()
    @State private var deduct = true
    @State private var keepPhoto = false

    private func amount(at position: Int) -> Double? {
        let match = plate.ingredients[position]
        let stock = original[match.index].food.quantity ?? 1
        guard amounts.indices.contains(position),
              let used = try? Double(amounts[position], format: .number.grouping(.never), lenient: false),
              used > 0, used <= stock,
              !AssistantFood.isCount(match.unit) || stock.rounded() != stock || used.rounded() == used else { return nil }
        return used
    }

    private var valid: Bool {
        !deduct || plate.ingredients.indices.allSatisfy { excluded.contains($0) || amount(at: $0) != nil }
    }

    private var selected: [RecipeSuggestion.Ingredient] {
        plate.ingredients.indices.compactMap { i in
            guard deduct, !excluded.contains(i), let used = amount(at: i) else { return nil }
            let match = plate.ingredients[i]
            return .init(index: match.index, name: match.name, quantity: used, unit: match.unit)
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DS.sectionSpacing) {
                review
                if let errorMessage { KitAlert(message: errorMessage) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(DS.screenPadding)
        }
        .fridgeActionBar {
            FittingRow {
                Button("Retake photo", action: retake).buttonStyle(KitButtonStyle(variant: .ghost))
                logButton
            }
        }
        .onAppear {
            if amounts.isEmpty {
                excluded = Set(plate.ingredients.indices.filter { recentlyCooked.contains(plate.ingredients[$0].name.foodKey) })
                amounts = plate.ingredients.map { $0.quantity.formatted(.number.grouping(.never).precision(.fractionLength(0...12))) }
            }
        }
    }

    @ViewBuilder private var review: some View {
        if let thumbnail, let image = UIImage(data: thumbnail) {
            ReviewPhoto(image: image)
        }
        VStack(alignment: .leading, spacing: DS.itemSpacing) {
            Text(plate.title).fridgeHeading()
            if let macros = NutritionEstimate.from(selected) { MacroLabel(macros: macros) }
            Text("Only selected portions with known nutrition count. Unmatched foods and hidden ingredients aren't included.")
                .font(FridgeType.detail).foregroundStyle(Palette.muted)
            if thumbnail != nil { Toggle("Keep a small photo in my diary", isOn: $keepPhoto) }
        }.card(fill: Palette.butter)
        if plate.ingredients.isEmpty {
            KitAlert(message: "No matching groceries. You can still log the plate without changing stock.", tone: .info)
        } else {
            VStack(alignment: .leading, spacing: DS.itemSpacing) {
                Toggle("Deduct from fridge", isOn: $deduct).font(FridgeType.label)
                if plate.ingredients.contains(where: { recentlyCooked.contains($0.name.foodKey) }) {
                    KitAlert(message: "Foods used in the last two hours of cooking start unchecked. Select them only if you used more.", tone: .warning)
                } else {
                    Text("Already marked this recipe cooked? Switch off deductions to avoid counting it twice.")
                        .font(FridgeType.detail)
                }
                if deduct, amounts.count == plate.ingredients.count {
                    ForEach(plate.ingredients.indices, id: \.self) { position in
                        let match = plate.ingredients[position]
                        let food = original[match.index].food
                        let enabled = !excluded.contains(position)
                        Button {
                            if !excluded.insert(position).inserted { excluded.remove(position) }
                            Haptics.tick()
                        } label: {
                            GroceryLine {
                                HStack(spacing: DS.inset) {
                                    KitCheckbox(checked: enabled)
                                    Text(match.name).font(FridgeType.label)
                                }
                            } amount: {
                                Text("Have \(food.amount.isEmpty ? "1" : food.amount)").font(FridgeType.detail)
                            }
                            .frame(minHeight: DS.rowHeight)
                        }
                        .accessibilityAddTraits(enabled ? .isSelected : [])
                        if enabled {
                            HStack {
                                Text("Used")
                                TextField("Amount", text: $amounts[position]).multilineTextAlignment(.trailing)
                                    .keyboardType(.decimalPad)
                                    .accessibilityLabel("\(match.name) used")
                                Text(match.unit)
                            }.kitInput(invalid: amount(at: position) == nil)
                            if let used = amount(at: position) {
                                let remaining = Decimal(food.quantity ?? 1) - Decimal(used)
                                Text("\(remaining.formatted()) \(match.unit) left").font(FridgeType.caption).liveValue()
                                    .frame(maxWidth: .infinity, alignment: .trailing)
                            } else {
                                KitAlert(message: "Enter an available amount in the original unit.")
                            }
                        }
                    }
                }
            }.card()
        }
    }

    private var logButton: some View {
        Button {
            confirm(PlateEstimate(title: plate.title, ingredients: selected), keepPhoto ? thumbnail : nil)
        } label: {
            Label("Log plate", fridgeIcon: .kitCheckCircle).frame(maxWidth: .infinity)
        }
        .buttonStyle(KitButtonStyle())
        .disabled(!valid)
        .accessibilityIdentifier("logPlate")
    }
}

struct MealDiary: View {
    let profile: UserProfile
    @State private var adding = false
    @Query(sort: \MealEntry.date, order: .reverse) private var entries: [MealEntry]
    @Environment(\.modelContext) private var context
    @State private var date = Date.now
    @State private var removing: MealEntry?

    var body: some View {
        let meals = entries.filter { Calendar.current.isDate($0.date, inSameDayAs: date) }
        List {
            Section {
                DatePicker("Day", selection: $date, in: ...Date.now, displayedComponents: .date)
                if meals.isEmpty {
                    KitEmptyMessage(title: "No plates logged on this day. Use Snap plate to add a meal.", mascot: .fridgePlate)
                    Button("Snap plate for today") { adding = true }.buttonStyle(KitButtonStyle(variant: .soft))
                } else {
                    if let total = NutritionEstimate.total(meals.compactMap(\.nutrition)) { MacroLabel(macros: total) }
                }
            } footer: {
                Text("Estimates for logged plates only, not a measure of daily nutrition.")
            }
            ForEach(meals) { meal in
                VStack(alignment: .leading, spacing: 10) {
                    if let data = meal.thumbnail, let image = UIImage(data: data) {
                        Image(uiImage: image).resizable().scaledToFit().clipShape(RoundedRectangle(cornerRadius: 16))
                    }
                    Text(meal.title).fridgeHeading(FridgeType.heading)
                    Text(meal.date.formatted(date: .omitted, time: .shortened)).font(FridgeType.caption)
                    if let macros = meal.nutrition { MacroLabel(macros: macros) }
                    else { Text("No known portions logged").font(FridgeType.detail) }
                    ReportMenu(kind: "plate", content: meal.title + ReportMenu.estimates(meal.nutrition))
                    Text(meal.deducted.isEmpty ? "No fridge changes" : "Used: " + meal.deducted.joined(separator: ", "))
                        .font(FridgeType.detail).foregroundStyle(Palette.muted)
                }
                .swipeActions(allowsFullSwipe: false) {
                    Button("Remove", image: .kitTrash, role: .destructive) { removing = meal }
                }
            }
        }
        .confirmationDialog("Remove this entry and its photo? This won't change your fridge.",
                            isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }),
                            titleVisibility: .visible, presenting: removing) { entry in
            Button("Remove entry", role: .destructive) {
                context.delete(entry)
            }
            Button("Cancel", role: .cancel) {}
        }
        .fridgeBackground(framing: .list)
        .fridgeNavigationTitle(Text("Meal diary"))
        .sheet(isPresented: $adding, onDismiss: { date = .now }) { AssistantView(profile: profile, mode: .plate) }
    }
}
