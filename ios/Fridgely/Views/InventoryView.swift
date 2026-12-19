import SwiftData
import SwiftUI

struct InventoryView: View {
    var filter: Freshness?
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \FridgeItem.expiresAt) private var items: [FridgeItem]
    @State private var isAdding = false

    private var visible: [FridgeItem] {
        let filtered = filter.map { filter in items.filter { $0.freshness == filter } } ?? items
        return filtered.sorted { ($0.expiresAt ?? .distantFuture) < ($1.expiresAt ?? .distantFuture) }
    }

    var body: some View {
        List(visible) { item in
            ItemRow(item: item)
                .swipeActions(edge: .trailing) {
                    Button("Tossed", systemImage: "trash", role: .destructive) { modelContext.delete(item) }
                }
                .swipeActions(edge: .leading) {
                    Button("Used", systemImage: "checkmark") { modelContext.delete(item) }
                        .tint(.accentColor)
                }
        }
        .animation(.default, value: visible.map(\.id))
        .overlay {
            if visible.isEmpty {
                ContentUnavailableView(
                    filter == nil ? "Nothing here yet" : "Nothing \(filter == .fresh ? "fresh" : filter == .soon ? "expiring soon" : "expired")",
                    systemImage: "refrigerator",
                    description: Text(filter == nil ? "Add an item to get started." : "")
                )
            }
        }
        .navigationTitle(filter?.label ?? "Fridge")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("Add Item", systemImage: "plus") { isAdding = true }
            }
        }
        .sheet(isPresented: $isAdding) { AddItemView() }
    }
}

#if DEBUG
#Preview {
    NavigationStack { InventoryView() }
        .modelContainer(PreviewData.container)
}
#endif
