import SwiftData
import SwiftUI

struct DashboardView: View {
    @Bindable var profile: UserProfile
    @ObservedObject private var notifications = NotificationManager.shared
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.scenePhase) private var scenePhase
    @Query(sort: \FridgeItem.expiresAt) private var items: [FridgeItem]
    @State private var path = NavigationPath()
    @State private var assistantMode: AssistantView.Mode?
    @State private var mood: Craving?
    @State private var energy = CookingEnergy.automatic
    @State private var isAdding = false
    @State private var editing: FridgeItem?
    @State private var isShowingProfile = false
    @State private var isEditingCheckin = false
    @State private var isShowingDemo = false
    @State private var isCheckingStock = false
    @State private var inspecting: FridgeItem?
    @State private var shelfChange: AssistantUpdate?
    @State private var errorMessage: String?

    private var presentingSheet: Bool {
        isShowingProfile || isAdding || isEditingCheckin || isShowingDemo || isCheckingStock ||
            editing != nil || inspecting != nil || assistantMode != nil
    }

    private var stockCount: Int { items.reduce(0) { $0 + $1.stockCount } }

    private func count(_ freshness: Freshness) -> Int {
        items.reduce(0) { $0 + ($1.freshness == freshness ? $1.stockCount : 0) }
    }

    private var urgent: [FridgeItem] {
        items.filter { $0.freshness == .soon && $0.frozenAt == nil }
    }

    private var firstName: String { profile.name.split(separator: " ").first.map(String.init) ?? profile.name }

    private var summary: (text: String, mascot: ImageResource) {
        if items.isEmpty { return ("Add your first grocery to get started.", .fridgeBasket) }
        let expired = count(.expired), soon = count(.soon)
        if expired > 0 { return ("\(expired) expired, \(soon) expiring soon", .fridgeCalendar) }
        if soon > 0 { return ("\(soon) expiring in the next 2 days", .fridgeSoon) }
        if items.contains(where: { $0.expiresAt == nil }) { return ("No upcoming expiry dates", .fridgeWelcome) }
        return ("No dates in the next 2 days", .fridgeFresh)
    }

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(spacing: 16) {
                    fridgeSummary
                    if notifications.authorization == .denied,
                       items.contains(where: { $0.available && !Calendar.current.isDateInToday($0.checkedAt ?? .distantPast) }) {
                        Button { isCheckingStock = true } label: {
                            HStack(spacing: 12) {
                                FridgeIcon(.iconBellOff, size: 32)
                                VStack(alignment: .leading, spacing: 4) {
                                    Text("Quick Stock Check").font(FridgeType.label)
                                    Text("Reminders are off. Check up to three groceries here.").font(FridgeType.detail)
                                }
                                Spacer()
                                FridgeIcon(.iconChevron, size: 16)
                            }.card(fill: Palette.lilac)
                        }.buttonStyle(.plain)
                    }
                    #if !IPHONE_PREVIEW
                    if !Household.shared.state.shoppers.isEmpty {
                        NavigationLink { HouseholdView() } label: {
                            HStack {
                                FridgeIcon(.iconBasket, size: 36)
                                Text("Shopping now: \(Household.shared.state.shoppers)").font(FridgeType.label)
                                Spacer()
                                FridgeIcon(.iconPlus)
                            }.card(fill: Palette.lilac)
                        }.buttonStyle(.plain)
                    }
                    #endif
                    if let change = notifications.widgetChange {
                        Button("Undo widget finish") {
                            do {
                                try change.save(in: modelContext, profile: profile, excluding: [], undo: true)
                            } catch { errorMessage = "That grocery changed. Your newer edit was kept." }
                            notifications.widgetChange = nil
                        }
                    }
                    if !items.isEmpty {
                        ShelfPreview(items: items, profile: profile, pulse: { isCheckingStock = true }, inspect: { inspecting = $0 })
                    }
                    if let shelfChange {
                        Button("Undo amount change") {
                            do {
                                try shelfChange.save(in: modelContext, profile: profile, excluding: [], undo: true)
                                Haptics.tap()
                            } catch { errorMessage = "The item changed. Your newer edit was kept." }
                            self.shelfChange = nil
                        }.font(FridgeType.label)
                    }
                    if !urgent.isEmpty { useFirstCard }
                    KitchenDashboard(profile: profile, items: items.filter { $0.frozenAt == nil }, energy: $energy, remix: remix)
                    if !items.isEmpty { freshnessCard }
                    FittingRow(spacing: 14) {
                        if !items.isEmpty { expiringCard }
                        checkinCard
                    }
                    .frame(minHeight: 140)
                }
                .padding(.horizontal, 18)
                .padding(.top, 12)
                .padding(.bottom, 24)
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                HStack(spacing: 0) {
                    demoScanButton
                    Spacer(minLength: 10)
                    DashboardGuide(items: items.filter { $0.frozenAt == nil }, checkinTime: profile.checkinTimeLabel, open: openShortcut)
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 12)
            }
            .fridgeBackground(hour: Calendar.current.component(.hour, from: .now))
            .fridgeNavigationTitle(Text(firstName.isEmpty ? "My fridge" : "Hi, \(firstName)"))
            .onChange(of: scenePhase, initial: true) { _, phase in
                guard phase == .active, !isShowingDemo, !isShowingProfile else { return }
                profile.memory.record(KitchenEvent(kind: .opened))
                if profile.kitchen.trip?.end ?? .distantFuture <= .now { profile.kitchen.trip = nil }
            }
            .onChange(of: notifications.openRecipes && !presentingSheet, initial: true) { _, open in
                if open {
                    notifications.openRecipes = false
                    remix(nil)
                }
            }
            .onChange(of: presentingSheet) { if presentingSheet { Haptics.tap() } }
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button { isShowingProfile = true } label: {
                        Text(profile.initials)
                            .font(FridgeType.medium(14, relativeTo: .subheadline))
                            .foregroundStyle(Palette.surface)
                            .lineLimit(1)
                            .minimumScaleFactor(0.65)
                            .frame(width: 34, height: 34)
                            .background(Palette.cherry, in: Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Profile")
                }
            }
            .navigationDestination(for: Freshness.self) { InventoryView(filter: $0) }
            .navigationDestination(for: String.self) { _ in InventoryView() }
            #if !IPHONE_PREVIEW
            .refreshable { await sync() }
            .task { await sync() }
            #endif
            .sheet(isPresented: $isShowingProfile) { ProfileView(profile: profile) }
            .sheet(isPresented: $isCheckingStock) { FridgePulseView(profile: profile, items: items) }
            .sheet(isPresented: $isAdding) { ItemEditorView() }
            .sheet(item: $editing) { ItemEditorView(item: $0) }
            .sheet(item: $inspecting) { item in
                ShelfInspector(item: item, profile: profile) { shelfChange = $0 }
                    .presentationDetents([.medium, .large])
            }
            .fullScreenCover(isPresented: $isShowingDemo) { DemoScanView() }
            .fullScreenCover(isPresented: $isEditingCheckin) {
                CheckinEditorView(checkinHour: $profile.checkinHour, remindersEnabled: $profile.remindersEnabled,
                                  smartTiming: $profile.kitchen.smartTiming, learnedTime: profile.checkinTimeLabel)
            }
            .sheet(item: $assistantMode) { mode in
                AssistantView(profile: profile, mode: mode, mood: mood, energy: energy)
                    .presentationDetents(mode == .ask && profile.aiConsentVersion == AIConsent.version && !typeSize.isAccessibilitySize ? [.medium, .large] : [.large])
                    .presentationDragIndicator(.visible)
            }
            .alert("Something went wrong", isPresented: .constant(errorMessage != nil)) {
                Button("OK") { errorMessage = nil }
            } message: {
                Text(errorMessage ?? "")
            }
        }
    }

    private func remix(_ craving: Craving?) {
        mood = craving
        assistantMode = .recipes
    }

    private var demoScanButton: some View {
        Button { isShowingDemo = true } label: {
            HStack(spacing: 9) {
                FridgeIcon(.iconCamera, size: 32)
                Text("Demo scan")
                    .font(FridgeType.label)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 18)
            .padding(.vertical, 10)
            .frame(minHeight: 56)
            .background(Palette.violetFill, in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(SetupPressStyle())
        .layoutPriority(1)
        .accessibilityLabel("Demo scan")
        .accessibilityHint("Try a sample fridge without using your camera or changing your groceries.")
        .accessibilityIdentifier("demoScan")
    }

    private func openShortcut(_ shortcut: DashboardGuide.Shortcut) {
        switch shortcut {
        case .add: isAdding = true
        case .inventory(let filter):
            if let filter { path.append(filter) } else { path.append("all") }
        case .checkin: isEditingCheckin = true
        case .profile: isShowingProfile = true
        #if !IPHONE_PREVIEW
        case .assistant(let mode): assistantMode = mode
        #endif
        }
    }

    private var fridgeSummary: some View {
        let status = summary
        return VStack(alignment: .leading, spacing: 0) {
            NavigationLink(value: "all") {
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("In your fridge").cardCaption()
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Text("\(stockCount)")
                                .fridgeHeading(FridgeType.hero.monospacedDigit(), color: Palette.blue)
                                .contentTransition(.numericText())
                            Text(stockCount == 1 ? "item" : "items")
                                .font(FridgeType.body)
                                .foregroundStyle(Palette.muted)
                        }
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                        Text(status.text)
                            .font(FridgeType.detail)
                            .lineSpacing(3)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                    if !typeSize.isAccessibilitySize {
                        GroceryArt(mascot: status.mascot)
                            .aspectRatio(1, contentMode: .fit)
                            .frame(minWidth: 72, maxWidth: 132, maxHeight: 132)
                    }
                    FridgeIcon(.iconChevron, size: 16)
                        .foregroundStyle(Palette.muted)
                }
                .padding(.horizontal, 6)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("In your fridge, \(stockCount) \(stockCount == 1 ? "item" : "items")")
            .accessibilityValue(status.text)
            .accessibilityIdentifier("fridgeSummary")

            FittingRow {
                #if !IPHONE_PREVIEW
                Button { assistantMode = .ask } label: {
                    Label("Ask Fridgely", fridgeIcon: .iconChat, size: 26)
                        .frame(maxWidth: .infinity, minHeight: 50)
                        .foregroundStyle(Palette.blue)
                        .background(Palette.sky, in: Capsule())
                }
                .accessibilityIdentifier("askFridgely")
                #endif
                if items.contains(where: { $0.available }) {
                    Button { remix(nil) } label: {
                        Label("Dinner Deck", fridgeIcon: .iconRecipes, size: 26)
                            .frame(maxWidth: .infinity, minHeight: 50)
                            .foregroundStyle(Palette.cherry)
                            .background(Palette.blush, in: Capsule())
                    }
                    .accessibilityIdentifier("findRecipes")
                }
            }
            .font(FridgeType.label)
            .buttonStyle(.plain)
            .padding(.top, 18)

            FittingRow {
                Button { isAdding = true } label: {
                    Label("Add item", fridgeIcon: .iconAdd, size: 26)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(PrimaryActionStyle())
                #if !IPHONE_PREVIEW
                Button { assistantMode = .scan } label: {
                    Label("Scan fridge", fridgeIcon: .iconCamera, size: 26)
                        .font(FridgeType.label)
                        .frame(maxWidth: .infinity, minHeight: 50)
                        .foregroundStyle(Color.accentColor)
                        .background(Palette.lilac, in: Capsule())
                }
                .buttonStyle(.plain)
                #endif
            }
            .padding(.top, 14)
            if items.isEmpty { SampleFridgeButton() }
            #if !IPHONE_PREVIEW
            FittingRow {
                Button { assistantMode = .plate } label: {
                    Label("Snap plate", fridgeIcon: .iconCamera).frame(maxWidth: .infinity, minHeight: 44)
                }
                .accessibilityIdentifier("snapPlate")
                NavigationLink {
                    MealDiary(profile: profile)
                } label: {
                    Label("Meal diary", fridgeIcon: .iconCalendar).frame(maxWidth: .infinity, minHeight: 44)
                }.accessibilityIdentifier("mealDiary")
            }
            .foregroundStyle(Palette.blue)
            .font(FridgeType.label)
            .padding(.top, 8)
            #endif
        }
        .foregroundStyle(Palette.ink)
        .padding(.vertical, 6)
        .animation(.snappy, value: stockCount)
    }

    private var freshnessCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Estimated Freshness").cardCaption()
            let segments = Freshness.allCases.filter { count($0) > 0 }
            GeometryReader { proxy in
                let available = max(0, proxy.size.width - 3 * CGFloat(max(0, segments.count - 1)))
                HStack(spacing: 3) {
                    ForEach(segments) { freshness in
                        Capsule()
                            .fill(freshness.marker)
                            .frame(width: available * CGFloat(count(freshness)) / CGFloat(max(1, stockCount)))
                    }
                }
            }
            .frame(height: 6)
            .animation(.snappy, value: Freshness.allCases.map { count($0) })
            SourcesButton()
            VStack(spacing: 0) {
                ForEach(Freshness.allCases) { freshness in
                    NavigationLink(value: freshness) {
                        HStack(spacing: 10) {
                            FridgeIcon(freshness.icon, size: 24)
                            Text(freshness.label)
                                .font(FridgeType.body)
                            Spacer()
                            Text("\(count(freshness))")
                                .font(FridgeType.label.monospacedDigit())
                                .foregroundStyle(freshness.color)
                                .contentTransition(.numericText())
                            FridgeIcon(.iconChevron, size: 15)
                                .foregroundStyle(Palette.muted)
                        }
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .card()
    }

    private var expiringCard: some View {
        NavigationLink(value: Freshness.soon) {
            VStack(alignment: .leading, spacing: 0) {
                Text("Expiring soon").cardCaption()
                Spacer()
                Text("\(count(.soon))")
                    .fridgeHeading(FridgeType.medium(36, relativeTo: .largeTitle).monospacedDigit(), color: Palette.amber)
                    .contentTransition(.numericText())
                Text("in the next 2 days")
                    .font(FridgeType.caption)
                    .foregroundStyle(Palette.muted)
            }
            .card(fill: Palette.butter)
        }
        .buttonStyle(.plain)
    }

    private var checkinCard: some View {
        Button { isEditingCheckin = true } label: {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Text("Check-in").cardCaption()
                    Spacer()
                    FridgeIcon(.iconPencil, size: 20)
                }
                Spacer()
                Text(profile.checkinTimeLabel)
                    .fridgeHeading(FridgeType.medium(26, relativeTo: .title2), color: .accentColor)
                    .minimumScaleFactor(0.7)
                    .lineLimit(1)
                Text(profile.remindersEnabled && notifications.authorized ? (profile.kitchen.smartTiming ? "Smart timing" : "Reminders on") : "Reminders off")
                    .font(FridgeType.caption)
                    .foregroundStyle(Palette.muted)
            }
            .card(fill: Palette.lilac)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("checkinCard")
    }

    private var useFirstCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Use these first").cardCaption()
            VStack(spacing: 0) {
                ForEach(urgent.prefix(5)) { item in
                    HStack {
                        ItemRow(item: item, compactIcon: true)
                        ItemMenu(item: item) { editing = item }
                    }
                    .frame(minHeight: 52)
                }
            }
        }
        .card()
    }

    private func sync() async {
        guard !ProcessInfo.processInfo.arguments.contains("-uiTesting") else { return }
        #if DEBUG
        guard ProcessInfo.processInfo.environment["XCODE_RUNNING_FOR_PREVIEWS"] != "1" else { return }
        #endif
        do {
            try await InventorySync.run(in: modelContext)
        } catch is CancellationError {
        } catch let error as URLError where error.code == .cancelled {
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

#if DEBUG
#Preview {
    DashboardView(profile: PreviewData.profile)
        .modelContainer(PreviewData.container)
}
#endif
