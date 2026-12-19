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
            freshnessFilters
            if !items.isEmpty { SourcesButton() }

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
                        item.toss(in: modelContext)
                        Haptics.notify(.warning)
                    }
                }
                .swipeActions(edge: .leading) {
                    Button(item.useLabel, image: .iconCheck) {
                        item.useOne(in: modelContext)
                        Haptics.confirm()
                    }
                    .tint(Palette.violetFill)
                    .disabled(item.claimedBy != nil)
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

    private var freshnessFilters: some View {
        ScrollViewReader { reader in
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    filterButton(nil, "All")
                    filterButton(.fresh, "Fresh")
                    filterButton(.soon, "Soon")
                    filterButton(.expired, "Expired")
                }
            }
            .contentMargins(.horizontal, 16, for: .scrollContent)
            .scrollIndicators(.hidden)
            .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
            .onChange(of: filter, initial: true) { _, selected in
                reader.scrollTo(selected?.rawValue ?? "all", anchor: .center)
            }
        }
        .padding(.vertical, 6)
    }

    private func filterButton(_ value: Freshness?, _ title: String) -> some View {
        let selected = filter == value
        let key = value?.rawValue ?? "all"
        return Button {
            if !selected { Haptics.tick(); filter = value }
        } label: {
            HStack(spacing: 5) {
                if let value { FridgeIcon(value.icon, size: 18) }
                Text(title).font(FridgeType.label)
            }
            .fixedSize()
            .foregroundStyle(selected ? Palette.violetFill : Palette.ink)
            .padding(.horizontal, 12).padding(.vertical, 6)
            .frame(minWidth: 44, minHeight: 44)
            .background(selected ? Palette.lilac : Palette.surface, in: Capsule())
        }
        .buttonStyle(SetupPressStyle())
        .accessibilityLabel(title)
        .accessibilityIdentifier("freshness-\(key)")
        .accessibilityAddTraits(selected ? .isSelected : [])
        .id(key)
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
            } actions: {
                Button("Clear search") { search = "" }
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
                SampleFridgeButton()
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
            ClaimControl(item: item)
            Button(item.reserved ? "Release reservation" : "Save for tonight", image: .iconLock) {
                item.toggleReservation()
                Haptics.tick()
            }
            Button(item.frozenAt == nil ? "Move to freezer" : "Return to fridge", image: .iconBasket) {
                item.move(frozen: item.frozenAt == nil)
                Haptics.confirm()
            }
            .disabled(item.frozenAt == nil && item.freshness == .expired)
            Button(item.useLabel, image: .iconDone) {
                withAnimation { item.useOne(in: modelContext) }
                Haptics.confirm()
            }.disabled(item.claimedBy != nil)
            Button(item.tossLabel, image: .iconBin, role: .destructive) {
                withAnimation { item.toss(in: modelContext) }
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
