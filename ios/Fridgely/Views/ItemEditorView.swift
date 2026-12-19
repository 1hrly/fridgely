import SwiftData
import SwiftUI

struct ItemEditorView: View {
    private static let categories = ["Produce", "Dairy", "Meat & fish", "Leftovers", "Drinks", "Other"]
    private static let units = ["", "g", "kg", "ml", "L", "oz", "lb"]
    private let item: FridgeItem?
    private let onSave: (FridgeItem) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @State private var name: String
    @State private var category: String
    @State private var quantity: String
    @State private var unit: String
    @State private var hasExpiry: Bool
    @State private var expiresAt: Date
    @State private var showSaveError = false
    @FocusState private var isNameFocused: Bool

    init(item: FridgeItem? = nil, onSave: @escaping (FridgeItem) -> Void = { _ in }) {
        self.item = item
        self.onSave = onSave
        _name = State(initialValue: item?.name ?? "")
        _category = State(initialValue: item?.category ?? "Other")
        _quantity = State(initialValue: Self.format(item?.quantity ?? 1))
        _unit = State(initialValue: item?.unit ?? "")
        _hasExpiry = State(initialValue: item?.expiresAt != nil)
        _expiresAt = State(initialValue: item?.expiresAt ?? .now)
    }

    private static func format(_ value: Double) -> String {
        value.formatted(.number.grouping(.never).precision(.fractionLength(0...12)))
    }

    private var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    private var amount: Double? {
        guard let value = try? Double(quantity, format: .number.grouping(.never), lenient: false),
              value > 0, value <= 1_000_000 else { return nil }
        return value
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack(spacing: 12) {
                        FridgeIcon(GroceryIcon.image(for: name, category: category), size: 44)
                        TextField("Name, e.g. Milk", text: $name)
                            .font(FridgeType.body)
                            .textInputAutocapitalization(.sentences)
                            .focused($isNameFocused)
                            .submitLabel(.done)
                    }
                    Picker("Category", selection: $category) {
                        ForEach(Self.categories, id: \.self) { choice in
                            Label(choice, image: GroceryIcon.category(choice))
                        }
                        if !Self.categories.contains(category) { Text(category).tag(category) }
                    }
                } footer: {
                    if trimmedName.utf16.count > 100 { Text("Use a name of 100 characters or less.") }
                }
                .listRowBackground(Palette.surface.opacity(0.86))
                Section {
                    HStack {
                        Text("Quantity")
                        Spacer()
                        Button {
                            if let amount {
                                quantity = Self.format(amount - 1)
                                Haptics.tick()
                            }
                        } label: {
                            FridgeIcon(.iconMinus).frame(width: 44, height: 44).contentShape(Rectangle())
                        }
                        .accessibilityLabel("Decrease quantity")
                        .disabled((amount ?? 0) <= 1)
                        TextField("Quantity", text: $quantity)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.center)
                            .font(FridgeType.label.monospacedDigit())
                            .frame(minWidth: 60, maxWidth: 104)
                            .accessibilityIdentifier("itemQuantity")
                        Button {
                            quantity = Self.format((amount ?? 0) + 1)
                            Haptics.tick()
                        } label: {
                            FridgeIcon(.iconPlus).frame(width: 44, height: 44).contentShape(Rectangle())
                        }
                        .accessibilityLabel("Increase quantity")
                        .disabled((amount ?? 0) >= 1_000_000)
                    }
                    .buttonStyle(SetupPressStyle())
                    Picker("Unit", selection: $unit) {
                        ForEach(Self.units, id: \.self) { Text($0.isEmpty ? "Items" : $0) }
                        if !Self.units.contains(unit) { Text(unit).tag(unit) }
                    }
                    .accessibilityIdentifier("itemUnit")
                } footer: {
                    if amount == nil {
                        Text("Enter a quantity greater than zero, up to 1,000,000.")
                    } else if !unit.isEmpty {
                        Text("This counts as \(AssistantFood.stockCount(quantity: amount, unit: unit)) in your fridge.")
                    }
                }
                .listRowBackground(Palette.surface.opacity(0.86))
                Section {
                    Toggle(isOn: $hasExpiry) {
                        Label("Expiry date", fridgeIcon: .iconCalendar)
                    }
                    ViewThatFits(in: .horizontal) {
                        HStack { shortcuts }
                        VStack { shortcuts }
                    }
                    if hasExpiry {
                        DatePicker("Expires", selection: $expiresAt, displayedComponents: .date)
                    }
                }
                .listRowBackground(Palette.surface.opacity(0.86))
            }
            .scrollDismissesKeyboard(.interactively)
            .onChange(of: category) { Haptics.tick() }
            .onChange(of: unit) { Haptics.tick() }
            .fridgeBackground(hour: 16, framing: .list)
            .fridgeNavigationTitle(Text(item == nil ? "Add Item" : "Edit Item"))
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(item == nil ? "Add" : "Save", action: save)
                        .disabled(trimmedName.isEmpty || trimmedName.utf16.count > 100 || amount == nil)
                }
            }
            .onAppear { isNameFocused = item == nil }
            .alert("Couldn't save this item", isPresented: $showSaveError) {
                Button("OK", role: .cancel) {}
            } message: {
                Text("Your changes haven't been saved. Please try again.")
            }
        }
    }

    @ViewBuilder private var shortcuts: some View {
        shortcut("Today", days: 0)
        shortcut("Tomorrow", days: 1)
        shortcut("1 week", days: 7)
    }

    private func shortcut(_ title: String, days: Int) -> some View {
        let date = Calendar.current.date(byAdding: .day, value: days, to: .now) ?? .now
        let selected = hasExpiry && Calendar.current.isDate(expiresAt, inSameDayAs: date)
        return Button {
            isNameFocused = false
            expiresAt = date
            hasExpiry = true
            Haptics.tap()
        } label: {
            Text(title).choiceLabel(selected: selected)
        }
        .buttonStyle(SetupPressStyle())
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func save() {
        guard let amount else { return }
        let entry = item ?? FridgeItem(id: UUID().uuidString, name: trimmedName)
        let endOfDay = Calendar.current.dateInterval(of: .day, for: expiresAt)?.end.addingTimeInterval(-1)
        do {
            try modelContext.save()
            entry.name = trimmedName
            entry.category = category
            entry.quantity = amount
            entry.unit = unit.isEmpty ? nil : unit
            entry.expiresAt = hasExpiry ? endOfDay : nil
            entry.updatedAt = .now
            if item == nil { modelContext.insert(entry) }
            try modelContext.save()
            onSave(entry)
            Haptics.notify(.success)
            dismiss()
        } catch {
            modelContext.rollback()
            Haptics.notify(.error)
            showSaveError = true
        }
    }
}

#Preview {
    ItemEditorView()
        .modelContainer(for: FridgeItem.self, inMemory: true)
}
