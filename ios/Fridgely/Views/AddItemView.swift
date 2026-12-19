import SwiftData
import SwiftUI

struct AddItemView: View {
    static let categories = ["Produce", "Dairy", "Meat & fish", "Leftovers", "Drinks", "Other"]

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @State private var name = ""
    @State private var category = "Other"
    @State private var hasExpiry = true
    @State private var expiresAt = Calendar.current.date(byAdding: .day, value: 5, to: .now) ?? .now
    @FocusState private var isNameFocused: Bool

    private var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Name, e.g. Milk", text: $name)
                        .textInputAutocapitalization(.sentences)
                        .focused($isNameFocused)
                    Picker("Category", selection: $category) {
                        ForEach(Self.categories, id: \.self) { Text($0) }
                    }
                }
                Section {
                    Toggle("Has an expiry date", isOn: $hasExpiry)
                    if hasExpiry {
                        DatePicker("Expires", selection: $expiresAt, displayedComponents: .date)
                    }
                }
            }
            .navigationTitle("Add Item")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add") {
                        let endOfDay = Calendar.current.date(bySettingHour: 23, minute: 59, second: 59, of: expiresAt) ?? expiresAt
                        modelContext.insert(FridgeItem(id: UUID().uuidString, name: trimmedName, category: category, expiresAt: hasExpiry ? endOfDay : nil))
                        dismiss()
                    }
                    .disabled(trimmedName.isEmpty)
                }
            }
            .onAppear { isNameFocused = true }
        }
    }
}

#Preview {
    AddItemView()
        .modelContainer(for: FridgeItem.self, inMemory: true)
}
