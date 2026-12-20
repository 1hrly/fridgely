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
        .sorted { ($0.effectiveExpiry ?? .distantFuture, $0.id) < ($1.effectiveExpiry ?? .distantFuture, $1.id) }
    }

    var body: some View {
        let results = visible
        VStack(spacing: 0) {
            GrocerySearch(text: $search)
                .frame(height: DS.rowHeight)
                .padding(.horizontal, DS.screenPadding - DS.inset)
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
                .listRowInsets(EdgeInsets(top: 0, leading: DS.cardPadding, bottom: 0, trailing: DS.cardPadding))
                .listRowSeparator(.hidden)
                .listRowBackground(Palette.surface.opacity(0.86))
                .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                    Button(item.tossLabel, image: .kitTrash, role: .destructive) {
                        guard KitchenStore.shared.perform(.toss(item), in: modelContext) else { return }
                        Haptics.notify(.warning)
                    }
                }
                .swipeActions(edge: .leading) {
                    Button(item.useLabel, image: .kitCheck) {
                        guard KitchenStore.shared.perform(.useOne(item), in: modelContext) else { return }
                        Haptics.confirm()
                    }
                    .tint(Palette.violetFill)
                    .disabled(item.claimedBy != nil)
                }
            }
            .listRowSpacing(DS.itemSpacing)
            .scrollDismissesKeyboard(.interactively)
            .animation(.snappy, value: results.map(\.id))
            .overlay {
                if results.isEmpty { emptyState }
            }
        }
        .fridgeBackground(framing: .list)
        .onChange(of: isAdding || editing != nil) { _, opened in
            if opened { Haptics.tap() }
        }
        .fridgeNavigationTitle(Text("Fridge"))
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button { isAdding = true } label: {
                    FridgeIcon(.kitPlus, size: 28)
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
                HStack(spacing: 2) {
                    filterButton(nil, "All")
                    filterButton(.fresh, "Fresh")
                    filterButton(.soon, "Soon")
                    filterButton(.expired, "Expired")
                }
                .kitSegmentedControl()
            }
            .contentMargins(.horizontal, DS.screenPadding, for: .scrollContent)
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
                Text(title)
            }
            .fixedSize()
            .kitSegment(selected: selected, block: false)
        }
        .buttonStyle(KitPressStyle())
        .accessibilityLabel(title)
        .accessibilityIdentifier("freshness-\(key)")
        .accessibilityAddTraits(selected ? .isSelected : [])
        .id(key)
    }

    private func reveal(_ item: FridgeItem) {
        if filter != item.freshness { filter = nil }
        search = ""
    }

    private func emptyMascot(for filter: Freshness) -> ImageResource {
        switch filter {
        case .fresh: .fridgeSeedling
        case .soon: .fridgeNoRush
        case .expired: .fridgeAllClear
        }
    }

    private var emptyState: some View {
        ScrollView {
            VStack(spacing: 16) {
                if !query.isEmpty {
                    KitEmptyMessage(title: "No results for \"\(query)\"", detail: "Try another name or category.", mascot: .fridgeFind)
                    Button("Clear search") { search = "" }.buttonStyle(KitButtonStyle(variant: .soft))
                } else if let filter, !items.isEmpty {
                    KitEmptyMessage(title: "No \(filter.label.lowercased()) items",
                                    mascot: emptyMascot(for: filter))
                    Button("Show all items") { self.filter = nil }.buttonStyle(KitButtonStyle(variant: .soft))
                } else {
                    KitEmptyMessage(title: "Nothing here yet", detail: "Add a grocery to start tracking it on this iPhone.",
                                    mascot: .fridgeFirstItem)
                    Button { isAdding = true } label: {
                        Label("Add item", fridgeIcon: .kitPlus)
                    }
                    .buttonStyle(KitButtonStyle())
                    SampleFridgeButton()
                }
            }
            .padding(DS.cardPadding)
        }
        .defaultScrollAnchor(.center, for: .alignment)
        .scrollBounceBehavior(.basedOnSize)
        .scrollDismissesKeyboard(.interactively)
    }
}

// Retain the native search role, keyboard and clear action.
private struct GrocerySearch: UIViewRepresentable {
    @Binding var text: String

    func makeUIView(context: Context) -> UISearchBar {
        let bar = UISearchBar()
        bar.searchBarStyle = .minimal
        bar.placeholder = "Search by name or category"
        bar.searchTextField.backgroundColor = UIColor(KitToken.gray75)
        bar.searchTextField.layer.cornerRadius = DS.innerRadius
        bar.searchTextField.clipsToBounds = true
        bar.setImage(UIImage(resource: .kitSearch), for: .search, state: .normal)
        bar.setImage(UIImage(resource: .kitXCircleFilled), for: .clear, state: .normal)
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
            Button("Edit", image: .kitEdit, action: edit)
            ClaimControl(item: item)
            Button(item.reserved ? "Release reservation" : "Save for tonight", image: .kitLock) {
                guard KitchenStore.shared.perform(.reserve(item), in: modelContext) else { return }
                Haptics.tick()
            }
            Button(item.frozenAt == nil ? "Move to freezer" : "Return to fridge", image: .iconBasket) {
                guard KitchenStore.shared.perform(.move(item, item.frozenAt == nil ? .freezer : .fridge), in: modelContext) else { return }
                Haptics.confirm()
            }
            .disabled(item.frozenAt == nil && item.freshness == .expired)
            if item.frozenAt == nil {
                Button(item.batch.zone == .pantry ? "Return to fridge" : "Move to pantry", image: .iconJar) {
                    KitchenStore.shared.perform(.move(item, item.batch.zone == .pantry ? .fridge : .pantry), in: modelContext)
                }.disabled(item.freshness == .expired)
            }
            if item.openedAt == nil {
                Button("Mark opened", image: .kitCheck) {
                    KitchenStore.shared.perform(.open(item), in: modelContext)
                }
            }
            Button(item.useLabel, image: .kitCheckCircle) {
                guard KitchenStore.shared.perform(.useOne(item), in: modelContext) else { return }
                Haptics.confirm()
            }.disabled(item.claimedBy != nil)
            Button(item.tossLabel, image: .kitTrash, role: .destructive) {
                guard KitchenStore.shared.perform(.toss(item), in: modelContext) else { return }
                Haptics.notify(.warning)
            }
        } label: {
            FridgeIcon(.kitDotsHorizontal, size: 30)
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
