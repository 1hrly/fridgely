import SwiftData
import SwiftUI

struct ShelfPreview: View {
    @ScaledMetric(relativeTo: .footnote) private var labelWidth: CGFloat = 58
    let items: [FridgeItem]
    let profile: UserProfile
    let pulse: () -> Void
    let inspect: (FridgeItem) -> Void

    var body: some View {
        VStack(spacing: 10) {
            FittingRow {
                NavigationLink {
                    FridgeShelves(profile: profile)
                } label: {
                    HStack {
                        Text("My shelves").fridgeHeading(FridgeType.heading)
                        FridgeIcon(.kitChevronRight, size: 15)
                    }.frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                }
                .accessibilityIdentifier("openShelves")
                Button(action: pulse) {
                    Label("Fridge Pulse", fridgeIcon: .kitCheckCircle)
                }
                .buttonStyle(KitButtonStyle(variant: .ghost, tone: .discovery))
                .accessibilityIdentifier("fridgePulse")
            }
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    ForEach(items.prefix(5)) { item in
                        Button { inspect(item) } label: {
                            VStack(spacing: 4) {
                                ShelfArt(item: item, size: DS.rowHeight)
                                Text(item.name).font(FridgeType.caption)
                                    .gridTitle().multilineTextAlignment(.center)
                            }
                            .containerRelativeFrame(.horizontal) { width, _ in
                                let count = CGFloat(min(5, max(1, items.count)))
                                return max(labelWidth, (width - 8 * (count - 1)) / count)
                            }
                        }
                        .buttonStyle(KitPressStyle())
                        .accessibilityLabel("Check \(item.name), \(item.expiryLabel)")
                    }
                }
            }
            .scrollIndicators(.hidden)
            .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
            .shelfSurface()
        }
    }
}

private extension View {
    func shelfSurface() -> some View {
        padding(DS.cardPadding)
            .frame(maxWidth: .infinity)
            .background(LinearGradient(colors: [Palette.sky, .white, Palette.sky.opacity(0.7)],
                                       startPoint: .top, endPoint: .bottom), in: RoundedRectangle(cornerRadius: DS.cardRadius))
            .overlay(alignment: .bottom) {
                Capsule().fill(LinearGradient(colors: [.white, Color(hex: 0x97C5ED), Color(hex: 0xC2DCF6)],
                                             startPoint: .top, endPoint: .bottom))
                    .frame(height: 10).padding(.horizontal, 3)
            }
    }
}

struct ShelfArt: View {
    let item: FridgeItem
    let size: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var pulse = false

    var body: some View {
        let status = item.freshness
        FridgeIcon(GroceryIcon.image(for: item.name, category: item.category), size: size)
            .background {
                if status != .fresh {
                    Circle().fill(status.marker.opacity(0.32)).blur(radius: 6)
                        .scaleEffect(pulse && !reduceMotion ? 1.18 : 0.95)
                }
            }
            .overlay(alignment: .topTrailing) { FridgeIcon(status.icon, size: 17) }
            .overlay(alignment: .bottomLeading) {
                if item.reserved || item.claimedBy != nil { FridgeIcon(.kitLock, size: 20) }
            }
            .onAppear {
                guard !reduceMotion, status == .expired else { return }
                withAnimation(.easeInOut(duration: 1.2).repeatForever()) { pulse = true }
            }
    }
}

struct FridgeShelves: View {
    let profile: UserProfile
    @Query(sort: \FridgeItem.expiresAt) private var items: [FridgeItem]
    @Environment(\.modelContext) private var context
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .body) private var tileWidth: CGFloat = 104
    @State private var inspecting: FridgeItem?
    @State private var selection = Set<String>()
    @State private var cooking = false
    @State private var lastChange: AssistantUpdate?
    @State private var failed = false

    private var eligible: Set<String> {
        let kitchen = profile.kitchen
        return Set(items.filter { $0.available && kitchen.permits($0.name) }.map(\.id))
    }

    var body: some View {
        let chilled = items.filter { $0.batch.zone == .fridge }
        let pantry = items.filter { $0.batch.zone == .pantry }
        ScrollView {
            VStack(alignment: .leading, spacing: DS.sectionSpacing) {
                Text("Tap to check an amount or swipe left to use one. Drag foods together to cook, or onto the freezer to move them.")
                    .font(FridgeType.detail).foregroundStyle(Palette.muted)
                if !Household.shared.message.isEmpty { KitAlert(message: Household.shared.message, tone: .info) }
                shelf("Freezer", items.filter { $0.frozenAt != nil }, frozen: true)
                shelf("Fridge", chilled.filter { $0.category != "Produce" }, frozen: false)
                let produce = chilled.filter { $0.category == "Produce" }
                if !produce.isEmpty { shelf("Crisper", produce, frozen: false) }
                if !pantry.isEmpty { shelf("Pantry", pantry, frozen: false) }
                Text("Freezing pauses check-ins, not the printed date. Check storage instructions before freezing or thawing.")
                    .font(FridgeType.caption).foregroundStyle(Palette.muted)
            }.padding(DS.cardPadding)
        }
        .fridgeBackground()
        .fridgeNavigationTitle(Text("My shelves"))
        .onChange(of: eligible) { selection.formIntersection(eligible) }
        .safeAreaInset(edge: .bottom) {
            if !selection.isEmpty || lastChange != nil {
                VStack(spacing: 10) {
                    if lastChange != nil {
                        Button("Undo amount change") { undo() }.buttonStyle(KitButtonStyle(variant: .soft))
                    }
                    if !selection.isEmpty {
                        FittingRow {
                            Button("Clear") { selection.removeAll() }.buttonStyle(KitButtonStyle(variant: .ghost))
                            Button { cooking = true } label: {
                                Label("Cook with \(selection.count)", fridgeIcon: .kitBookOpen)
                            }.buttonStyle(KitButtonStyle())
                        }
                    }
                }
                .padding().frame(maxWidth: .infinity).background(.regularMaterial)
            }
        }
        .sheet(item: $inspecting) { item in
            ShelfInspector(item: item, profile: profile) { lastChange = $0 }
                .presentationDetents([.height(DS.inspectorHeight)])
        }
        .sheet(isPresented: $cooking) {
            AssistantView(profile: profile, mode: .recipes, requiredIDs: selection)
        }
        .alert("That item changed. Check the shelf and try again.", isPresented: $failed) {
            Button("OK", role: .cancel) {}
        }
    }

    private func shelf(_ title: String, _ entries: [FridgeItem], frozen: Bool) -> some View {
        let column = typeSize.isAccessibilitySize ? GridItem(.flexible()) : GridItem(.adaptive(minimum: max(100, tileWidth)), spacing: DS.itemSpacing)
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(title).fridgeHeading(FridgeType.heading, color: Palette.blue)
                Spacer()
                Text("\(entries.count)").font(FridgeType.detail.monospacedDigit())
            }
            if entries.isEmpty {
                Label(frozen ? "Drop here to freeze" : "Drop here to return", fridgeIcon: .iconBasket)
                    .font(FridgeType.detail).foregroundStyle(Palette.blue).shelfSurface()
            }
            if !entries.isEmpty {
                LazyVGrid(columns: [column], spacing: DS.itemSpacing) {
                    ForEach(entries) { item in tile(item, frozen: frozen) }
                }
                .shelfSurface()
            }
        }
        .contentShape(Rectangle())
        .dropDestination(for: String.self) { values, _ in
            guard let source = source(values), (source.frozenAt != nil) != frozen else { return false }
            return move(source, frozen: frozen)
        }
    }

    private func tile(_ item: FridgeItem, frozen: Bool) -> some View {
        let selected = selection.contains(item.id)
        let canSelect = item.available && profile.kitchen.permits(item.name)
        return VStack(spacing: 3) {
            Button {
                inspecting = item
                Haptics.tap()
            } label: {
                VStack(spacing: 4) {
                    ShelfArt(item: item, size: 64)
                    Text(item.name).font(FridgeType.label)
                        .gridTitle()
                    Text(item.food.amount.isEmpty ? "1" : item.food.amount).font(FridgeType.caption).liveValue()
                        .lineLimit(1).minimumScaleFactor(0.7)
                    Text(item.expiryLabel).liveValue()
                        .gridTitle()
                        .font(FridgeType.caption).foregroundStyle(item.freshness.color)
                    if item.reserved { Text("Saved tonight").font(FridgeType.caption) }
                    if let person = item.claimedBy { Text("Claimed by \(person)").font(FridgeType.caption) }
                }
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity, minHeight: DS.gridCardHeight, alignment: .top)
            }
            .buttonStyle(KitPressStyle())
            .accessibilityIdentifier("shelf-\(item.name)")
            .simultaneousGesture(DragGesture(minimumDistance: 22, coordinateSpace: .global).onEnded { swipe in
                guard swipe.translation.width < -55, abs(swipe.translation.height) < 32,
                      item.available, swipe.velocity.width < -120 else { return }
                useOne(item)
            })
            .contextMenu {
                ClaimControl(item: item)
                Button(item.reserved ? "Release reservation" : "Save for tonight", image: .kitLock) {
                    guard KitchenStore.shared.perform(.reserve(item), in: context) else { return }
                    Haptics.tick()
                }
                Button(frozen ? "Return to fridge" : "Move to freezer", image: .iconBasket) {
                    _ = move(item, frozen: !frozen)
                }.disabled(!frozen && item.freshness == .expired)
            }
            .draggable("fridgely:\(item.id)")
            .dropDestination(for: String.self) { values, _ in
                guard let other = source(values), other.id != item.id else { return false }
                if (other.frozenAt != nil) != frozen { return move(other, frozen: frozen) }
                guard canSelect, eligible.contains(other.id) else { return false }
                selection = [item.id, other.id]
                Haptics.confirm()
                return true
            }
            if canSelect {
                Button {
                    if !selection.insert(item.id).inserted { selection.remove(item.id) }
                    Haptics.tick()
                } label: {
                    FridgeIcon(selected ? .kitCheckCircle : .kitPlus, size: 24).frame(width: 44, height: 44)
                }
                .accessibilityLabel("Choose \(item.name)")
                .accessibilityAddTraits(selected ? .isSelected : [])
                .disabled(!selected && selection.count >= 3)
            }
        }
        .foregroundStyle(Palette.ink)
        .frame(maxWidth: .infinity)
        .background(selected ? Palette.lilac : .clear, in: RoundedRectangle(cornerRadius: 16))
    }

    private func source(_ values: [String]) -> FridgeItem? {
        guard values.count == 1 else { return nil }
        return items.first { "fridgely:\($0.id)" == values.first }
    }

    private func move(_ item: FridgeItem, frozen: Bool) -> Bool {
        guard !frozen || item.freshness != .expired else { return false }
        let moved = withAnimation(reduceMotion ? nil : .snappy) {
            KitchenStore.shared.perform(.move(item, frozen ? .freezer : .fridge), in: context)
        }
        guard moved else { return false }
        Haptics.confirm()
        return true
    }

    private func useOne(_ item: FridgeItem) {
        do {
            let amount = item.stockCount > 1 ? Double(item.stockCount - 1) : 0
            let batch = try AssistantUpdate(checking: .init(item), remaining: amount, hour: profile.checkinHour)
            try KitchenStore.shared.dispatch(.review(batch), in: context)
            lastChange = batch
            Haptics.confirm()
        } catch { failed = true }
    }

    private func undo() {
        do {
            if let lastChange { try KitchenStore.shared.dispatch(.review(lastChange, undo: true), in: context) }
            Haptics.tap()
        } catch { failed = true }
        lastChange = nil
    }
}

struct ShelfInspector: View {
    let item: FridgeItem
    let profile: UserProfile
    let applied: (AssistantUpdate) -> Void
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var original: AssistantUpdate.Snapshot?
    @State private var fraction = 1.0
    #if IPHONE_PREVIEW
    var checkFraction: Double? = nil
    #endif
    @State private var failed = false

    private func remaining(_ food: AssistantFood) -> Double {
        let amount = food.quantity ?? 1
        let whole = AssistantFood.isCount(food.unit) && amount.rounded() == amount
        return whole ? (amount * fraction).rounded() : amount * fraction
    }

    @Environment(\.dynamicTypeSize) private var typeSize

    private func actionRow(_ title: String, icon: ImageResource, color: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: DS.itemSpacing) {
                FridgeIcon(icon, size: 20).foregroundStyle(color)
                Text(title).font(FridgeType.label).foregroundStyle(Palette.ink)
                Spacer(minLength: 0)
            }
            .frame(minHeight: DS.rowHeight)
            .contentShape(Rectangle())
        }
        .buttonStyle(KitPressStyle())
    }

    private var stockActions: some View {
        VStack(spacing: 0) {
            if item.openedAt == nil {
                actionRow("Mark opened", icon: .kitCheckCircle, color: Palette.blue) {
                    guard KitchenStore.shared.perform(.open(item), in: context) else { failed = true; return }
                    dismiss()
                }
                Divider()
            }
            actionRow(item.reserved ? "Release reservation" : "Save for tonight", icon: .kitClock, color: Palette.violetFill) {
                guard KitchenStore.shared.perform(.reserve(item), in: context) else { failed = true; return }
                dismiss()
            }
            Divider()
            actionRow(item.frozenAt == nil ? "Move to freezer" : "Return to fridge", icon: .kitArrowRight, color: Palette.blue) {
                guard KitchenStore.shared.perform(.move(item, item.frozenAt == nil ? .freezer : .fridge), in: context) else { failed = true; return }
                Haptics.confirm()
                dismiss()
            }
            .disabled(item.frozenAt == nil && item.freshness == .expired)
            .opacity(item.frozenAt == nil && item.freshness == .expired ? 0.5 : 1)
        }
        .padding(.horizontal, DS.cardPadding)
        .softSurface()
    }

    var body: some View {
        ScrollView {
            if let original {
                let food = original.food
                let amount = food.quantity ?? 1
                let whole = AssistantFood.isCount(food.unit) && amount.rounded() == amount
                let left = remaining(food)
                VStack(alignment: .leading, spacing: DS.sectionSpacing) {
                    VStack(spacing: DS.itemSpacing) {
                        GroceryLine {
                            HStack(spacing: DS.inset) {
                                ShelfArt(item: item, size: DS.rowHeight)
                                VStack(alignment: .leading, spacing: DS.small) {
                                    Text(food.name).fridgeHeading(FridgeType.heading)
                                        .lineLimit(typeSize.isAccessibilitySize ? nil : 2)
                                    Text(item.expiryLabel).font(FridgeType.caption).foregroundStyle(item.freshness.color)
                                }
                            }
                        } amount: {
                            VStack(alignment: .trailing, spacing: DS.small) {
                                Text([left.formatted(), food.unit, "left"].compactMap { $0 }.joined(separator: " "))
                                    .font(FridgeType.heading).liveValue()
                                    .animation(.snappy, value: left)
                                Text("\((original.batch.remainingFraction * left / amount).formatted(.percent.precision(.fractionLength(0)))) of original")
                                    .liveValue().font(FridgeType.caption).foregroundStyle(Palette.muted)
                            }
                            .lineLimit(1).minimumScaleFactor(0.65)
                            .frame(width: typeSize.isAccessibilitySize ? nil : DS.amountWidth + DS.rowHeight, alignment: .trailing)
                        }
                        Slider(value: $fraction, in: 0...1, step: whole ? 1 / min(100, amount) : 0.25)
                            .kitSlider()
                            .accessibilityLabel("Amount left")
                            .onChange(of: left) { Haptics.tick() }
                        HStack {
                            Text("Empty")
                            Spacer()
                            Text("Current amount")
                        }.font(FridgeType.caption)
                    }
                    .padding(DS.cardPadding)
                    .softSurface()
                    stockActions
                    if let fruit = item.batch.wholeFruit {
                        DisclosureGroup("Whole fruit storage") {
                            VStack(alignment: .leading, spacing: DS.small) {
                                Text(fruit.guidance)
                                Text("Quality estimates count from when you added this fruit. Check sooner if it was already ripe or stored warm.")
                            }.font(FridgeType.detail).frame(maxWidth: .infinity, alignment: .leading)
                        }.font(FridgeType.label)
                    }
                    if !Household.shared.message.isEmpty { KitAlert(message: Household.shared.message, tone: .info) }
                    ClaimControl(item: item)
                    FreshnessNotice()
                }
                .padding(DS.screenPadding)
            }
        }
        .fridgeActionBar {
            if let original {
                let left = remaining(original.food)
                Button { apply(original, left: left) } label: {
                    Text(left == 0 ? "Finished" : "Save amount").frame(maxWidth: .infinity)
                }
                .buttonStyle(KitButtonStyle())
                .disabled(left >= (original.food.quantity ?? 1) || item.claimedBy != nil)
            }
        }
        .fridgeBackground()
        .onAppear { original = AssistantUpdate.Snapshot(item) }
        #if IPHONE_PREVIEW
        .onChange(of: checkFraction) { _, value in
            if let value { fraction = value }
        }
        #endif
        .alert("That amount changed. Reopen the item to check it.", isPresented: $failed) {
            Button("OK") { dismiss() }
        }
    }

    private func apply(_ snapshot: AssistantUpdate.Snapshot, left: Double) {
        do {
            let batch = try AssistantUpdate(checking: snapshot, remaining: left, hour: profile.checkinHour)
            try KitchenStore.shared.dispatch(.review(batch), in: context)
            applied(batch)
            Haptics.confirm()
            dismiss()
        } catch { failed = true }
    }
}
