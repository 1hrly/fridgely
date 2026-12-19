import SwiftData
import SwiftUI
import UIKit

struct InventoryView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \FridgeItem.name) private var items: [FridgeItem]
    @State private var filter: Freshness?
    @State private var search = ""
    @State private var isAdding = false
    @State private var editing: FridgeItem?

    init(filter: Freshness? = nil) {
        _filter = State(initialValue: filter)
    }

    private var query: String { search.trimmingCharacters(in: .whitespacesAndNewlines) }

    private var visible: [FridgeItem] {
        items.filter { item in
            (filter == nil || filter == item.freshness) &&
                (query.isEmpty || item.name.localizedStandardContains(query) || item.category?.localizedStandardContains(query) == true)
        }
        .sorted { ($0.expiresAt ?? .distantFuture) < ($1.expiresAt ?? .distantFuture) }
    }

    var body: some View {
        let results = visible
        VStack(spacing: 0) {
            GrocerySearch(text: $search)
                .frame(height: 52)
                .padding(.horizontal, 8)
            Picker("Freshness", selection: Binding(get: { filter }, set: { value in
                if filter != value { Haptics.tick() }
                filter = value
            })) {
                Text("All").tag(nil as Freshness?)
                Text("Fresh").tag(Freshness.fresh)
                Text("Soon").tag(Freshness.soon)
                Text("Expired").tag(Freshness.expired)
            }
            .pickerStyle(.segmented)
            .padding(.horizontal)
            .padding(.top, 8)

            List(results) { item in
                HStack(spacing: 4) {
                    Button { editing = item } label: {
                        ItemRow(item: item)
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint("Edit item")
                    .accessibilityIdentifier("editItem-\(item.name)")
                    ItemMenu(item: item) { editing = item }
                }
                .padding(.vertical, 4)
                .listRowSeparator(.hidden)
                .listRowBackground(Palette.surface.opacity(0.86))
                .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                    Button(item.tossLabel, image: .iconBin, role: .destructive) {
                        modelContext.delete(item)
                        Haptics.notify(.warning)
                    }
                }
                .swipeActions(edge: .leading) {
                    Button(item.useLabel, image: .iconCheck) {
                        item.useOne(in: modelContext)
                        Haptics.confirm()
                    }
                    .tint(.accentColor)
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .animation(.snappy, value: results.map(\.id))
            .overlay {
                if results.isEmpty { emptyState }
            }
        }
        .fridgeBackground(hour: 10, framing: .list)
        .onChange(of: isAdding || editing != nil) { _, opened in
            if opened { Haptics.tap() }
        }
        .fridgeNavigationTitle(Text("Fridge"))
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button { isAdding = true } label: {
                    FridgeIcon(.iconAdd, size: 28)
                }
                .accessibilityLabel("Add Item")
            }
        }
        .sheet(isPresented: $isAdding) { ItemEditorView(onSave: reveal) }
        .sheet(item: $editing) { item in ItemEditorView(item: item, onSave: reveal) }
    }

    private func reveal(_ item: FridgeItem) {
        if filter != item.freshness { filter = nil }
        search = ""
    }

    @ViewBuilder private var emptyState: some View {
        if !query.isEmpty {
            ContentUnavailableView {
                emptyLabel("No results for \"\(query)\"", mascot: .fridgeScout)
            } description: {
                Text("Try another name or category.")
            }
        } else if let filter, !items.isEmpty {
            ContentUnavailableView {
                emptyLabel("No \(filter.label.lowercased()) items", mascot: filter == .fresh ? .fridgeBasket : .fridgeFresh)
            } actions: {
                Button("Show all items") { self.filter = nil }
            }
        } else {
            ContentUnavailableView {
                emptyLabel("Nothing here yet", mascot: .fridgeBasket)
            } description: {
                Text("Add a grocery to start tracking it on this iPhone.")
            } actions: {
                Button { isAdding = true } label: {
                    Label("Add item", fridgeIcon: .iconAdd, size: 26)
                }
                .buttonStyle(PrimaryActionStyle())
            }
        }
    }

    private func emptyLabel(_ title: LocalizedStringKey, mascot: ImageResource) -> some View {
        VStack(spacing: 8) {
            FridgeMark(image: mascot)
                .frame(height: query.isEmpty ? 148 : 104)
            Text(title).fridgeHeading(FridgeType.heading)
        }
    }
}

// Keep the native search field and its clear action, but use the app's own artwork.
private struct GrocerySearch: UIViewRepresentable {
    @Binding var text: String

    func makeUIView(context: Context) -> UISearchBar {
        let bar = UISearchBar()
        bar.searchBarStyle = .minimal
        bar.placeholder = "Search by name or category"
        bar.setImage(UIImage(resource: .iconSearch), for: .search, state: .normal)
        bar.setImage(UIImage(resource: .iconClose), for: .clear, state: .normal)
        bar.delegate = context.coordinator
        return bar
    }

    func updateUIView(_ bar: UISearchBar, context: Context) {
        if bar.text != text { bar.text = text }
    }

    func makeCoordinator() -> Coordinator { Coordinator($text) }

    final class Coordinator: NSObject, UISearchBarDelegate {
        private let text: Binding<String>

        init(_ text: Binding<String>) { self.text = text }

        func searchBar(_ searchBar: UISearchBar, textDidChange searchText: String) {
            text.wrappedValue = searchText
        }

        func searchBarSearchButtonClicked(_ searchBar: UISearchBar) {
            searchBar.resignFirstResponder()
        }
    }
}

struct ItemMenu: View {
    let item: FridgeItem
    let edit: () -> Void
    @Environment(\.modelContext) private var modelContext

    var body: some View {
        Menu {
            Button("Edit", image: .iconPencil, action: edit)
            Button(item.useLabel, image: .iconDone) {
                withAnimation { item.useOne(in: modelContext) }
                Haptics.confirm()
            }
            Button(item.tossLabel, image: .iconBin, role: .destructive) {
                withAnimation { modelContext.delete(item) }
                Haptics.notify(.warning)
            }
        } label: {
            FridgeIcon(.iconMore, size: 30)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .accessibilityLabel("Actions for \(item.name)")
    }
}

#if DEBUG
#Preview {
    NavigationStack { InventoryView() }
        .modelContainer(PreviewData.container)
}
#endif
