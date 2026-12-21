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
    enum Section: String, CaseIterable { case fridge = "Fridge", list = "List", scan = "Scan", meals = "Meals" }
    @Namespace private var tabMotion
    @State private var iconBeats: [String: Int] = [:]
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var pageRequest: PageRequest?
    @State private var pageOpacity = 1.0
    @State private var pageOffset: CGFloat = 0
    @State private var asking = false
    @State private var openedChat = false
    @State private var listDraft = ""
    @State var section: Section = .fridge
    @State var catching = false
    @State private var catchID = 0
    @State private var settling = false
    private var catchVisible: Bool { showCatch && !settling }
    private var showCatch: Bool { catching && !reduceMotion && section == .fridge && !asking }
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

    private var snapshot: KitchenSnapshot { KitchenStore.shared.snapshot }
    private var stockCount: Int { snapshot.stockCount }

    private func count(_ freshness: Freshness) -> Int {
        snapshot.counts[freshness, default: 0]
    }

    private var urgent: [FridgeItem] {
        let stock = Dictionary(uniqueKeysWithValues: items.map { ($0.id, $0) })
        return snapshot.expiryQueue.compactMap { id in snapshot.life[id]?.freshness == .soon ? stock[id] : nil }
    }

    private var firstName: String { profile.name.split(separator: " ").first.map(String.init) ?? profile.name }

    private var summary: String {
        let expired = count(.expired), soon = count(.soon)
        if expired > 0 { return "\(expired) expired" }
        if soon > 0 { return "\(soon) expiring soon" }
        return "No dates due soon"
    }

    private var screenTitle: String {
        switch section {
        case .fridge: firstName.isEmpty ? "My fridge" : "Hi, \(firstName)"
        case .list: "Grocery list"
        default: section.rawValue
        }
    }

    var body: some View {
        NavigationStack(path: $path) {
            VStack(spacing: 0) {
                ZStack {
                    AppScreenShell(title: screenTitle, hideTitle: catchVisible, overFridgeSky: section == .fridge && !asking, ownsScrollView: section == .list,
                                   pageOffset: pageOffset) {
                        DashboardGuide(items: items.filter { $0.frozenAt == nil }, checkinTime: profile.checkinTimeLabel, open: openShortcut)
                    } trailing: {
                        HStack(spacing: DS.inset) {
                            MusicToggle()
                            Button { isShowingProfile = true } label: {
                                ProfileAvatar(profile: profile)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Profile")
                        }
                    } content: {
                        switch section {
                        case .fridge: home
                        case .scan: scanTools
                        case .meals: mealTools
                        case .list: GroceryListView(profile: profile, input: $listDraft)
                        }
                    }
                    .id(section)
                    .refreshable { await refreshDashboard() }
                    .opacity(asking ? 0 : 1)
                    .allowsHitTesting(!asking)
                    .accessibilityHidden(asking)
                    if openedChat {
                        AssistantView(profile: profile, mode: .ask, closeChat: { requestPage(section) },
                                      chatActive: asking, pageOffset: pageOffset)
                            .transformPreference(MascotBounds.self) { $0 = nil }
                            .opacity(asking ? 1 : 0)
                            .allowsHitTesting(asking)
                            .accessibilityHidden(!asking)
                    }
                }
                .opacity(pageOpacity)
                .task(id: pageRequest) {
                    if let pageRequest { await changePage(pageRequest) }
                }
                navigationBar
            }
            .overlayPreferenceValue(MascotBounds.self) { anchor in
                if showCatch, let anchor {
                    GeometryReader { proxy in
                        let target = proxy[anchor]
                        // FridgeCatch places the mascot in the bottom 30% of the artboard.
                        // Keep its feet anchored while the flight path extends above the display.
                        let side = DS.scanMascotHeight / 0.30
                        BasketCatch()
                            .frame(width: side, height: side)
                            .position(x: target.midX, y: target.midY - side * 0.35)
                            .id(catchID)
                    }
                    .ignoresSafeArea(.container, edges: .top)
                    .allowsHitTesting(false)
                }
            }
            .task(id: catchID) {
                guard catching else { return }
                // The catch ends on the exact starting pose of the resting basket.
                do {
                    try await Task.sleep(for: .milliseconds(2550))
                    withAnimation(.easeInOut(duration: 0.38)) { settling = true }
                    try await Task.sleep(for: .milliseconds(430))
                    catching = false
                } catch { return }
            }
            .onChange(of: section) { catching = false }
            .fridgeBackground(framing: section == .fridge && !asking ? .fridge : .header)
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
            .onChange(of: KitchenStore.shared.failure) {
                if let failure = KitchenStore.shared.failure {
                    errorMessage = failure
                    KitchenStore.shared.failure = nil
                }
            }
            .onChange(of: profile.kitchen, initial: true) { KitchenStore.shared.refresh(in: modelContext) }
            .onChange(of: profile.memory.bookmarks.map(\.key)) { KitchenStore.shared.refresh(in: modelContext) }
            .onChange(of: Household.shared.state) { KitchenStore.shared.refresh(in: modelContext) }
            .task(id: snapshot.life.values.compactMap(\.spoilDate).filter { $0 > .now }.min()) {
                while !Task.isCancelled {
                    let now = Date.now
                    let midnight = Calendar.current.dateInterval(of: .day, for: now)?.end ?? now.addingTimeInterval(86400)
                    let next = snapshot.life.values.compactMap(\.spoilDate).filter { $0 > now }.min() ?? midnight
                    do { try await Task.sleep(for: .seconds(max(1, min(midnight, next).timeIntervalSince(now)))) }
                    catch { return }
                    KitchenStore.shared.refresh(in: modelContext)
                    await notifications.refresh()
                }
            }
            .navigationDestination(for: Freshness.self) { InventoryView(filter: $0) }
            .navigationDestination(for: String.self) { _ in InventoryView() }
            .task {
                if catching { await refreshDashboard(replay: false) }
                else { await sync() }
            }
            .sheet(isPresented: $isShowingProfile) { ProfileView(profile: profile) }
            .sheet(isPresented: $isCheckingStock) { FridgePulseView(profile: profile, items: items) }
            .sheet(isPresented: $isAdding) { ItemEditorView() }
            .sheet(item: $editing) { ItemEditorView(item: $0) }
            .sheet(item: $inspecting) { item in
                ShelfInspector(item: item, profile: profile) { shelfChange = $0 }
                    .presentationDetents([.height(DS.inspectorHeight)])
            }
            .fullScreenCover(isPresented: $isShowingDemo) { DemoScanView() }
            .fullScreenCover(isPresented: $isEditingCheckin) {
                CheckinEditorView(checkinHour: $profile.checkinHour, remindersEnabled: $profile.remindersEnabled,
                                  smartTiming: $profile.kitchen.smartTiming, learnedTime: profile.checkinTimeLabel)
            }
            .sheet(item: $assistantMode) { mode in
                AssistantView(profile: profile, mode: mode, mood: mood, energy: energy)
                    .presentationDetents([.large])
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

    // A nil section opens Ask while retaining the previous tab for Done.
    private struct PageRequest: Equatable {
        let destination: Section?
    }

    private var selected: Section? {
        if let pageRequest { return pageRequest.destination }
        return asking ? nil : section
    }

    private func requestPage(_ destination: Section?) {
        guard selected != destination else { return }
        Haptics.tick()
        pageRequest = PageRequest(destination: destination)
    }

    private func changePage(_ request: PageRequest) async {
        let order = Section.allCases
        let from = asking ? order.count : order.firstIndex(of: section) ?? 0
        let to = request.destination.flatMap { order.firstIndex(of: $0) } ?? order.count
        let distance: CGFloat = reduceMotion ? 0 : (to > from ? DS.itemSpacing : -DS.itemSpacing)
        // Finish fading the old page before replacing it. SwiftUI cancels this
        // task on a newer selection, so rapid taps land on the last choice.
        withAnimation(.easeIn(duration: 0.12)) {
            pageOpacity = 0
            pageOffset = -distance
        }
        do { try await Task.sleep(for: .milliseconds(120)) } catch { return }
        guard !Task.isCancelled else { return }
        catching = false
        if let destination = request.destination {
            asking = false
            section = destination
        } else {
            openedChat = true
            asking = true
        }
        pageRequest = nil
        pageOffset = distance
        withAnimation(.easeOut(duration: 0.23)) {
            pageOpacity = 1
            pageOffset = 0
        }
    }

    private var navigationBar: some View {
        HStack(spacing: 0) {
            tab(.fridge, .iconApple, "fridgeTab")
            tab(.list, .iconBasket, "groceryList")
            tab(.scan, .iconCamera, "scanTab")
            tab(.meals, .iconRecipes, "mealsTab")
            Button {
                iconBeats["Ask", default: 0] += 1
                requestPage(nil)
            } label: {
                tabLabel("Ask", .fridgeAssistant, selected: selected == nil)
            }
            .accessibilityAddTraits(selected == nil ? .isSelected : [])
            .accessibilityLabel("Ask Fridgely")
            .accessibilityIdentifier("askFridgely")
            #if IPHONE_PREVIEW
            .interactionCheck("Ask")
            #endif
        }
        .buttonStyle(KitPressStyle())
        .animation(reduceMotion ? nil : .snappy(duration: 0.32), value: selected)
        .padding(DS.small)
        .dashboardBarGlass()
        .padding(.horizontal, DS.itemSpacing)
        .padding(.vertical, DS.itemSpacing)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Main navigation")
    }

    private func tab(_ destination: Section, _ icon: ImageResource, _ identifier: String) -> some View {
        Button {
            iconBeats[destination.rawValue, default: 0] += 1
            requestPage(destination)
        } label: {
            tabLabel(destination.rawValue, icon, selected: selected == destination)
        }
        .accessibilityAddTraits(selected == destination ? .isSelected : [])
        .accessibilityIdentifier(identifier)
        #if IPHONE_PREVIEW
        .interactionCheck(destination.rawValue)
        #endif
    }

    private func tabLabel(_ label: String, _ icon: ImageResource, selected: Bool) -> some View {
        VStack(spacing: DS.small) {
            DashboardIcon(icon: icon, beat: iconBeats[label, default: 0])
                .frame(width: DS.chipHeight, height: DS.chipHeight)
                .accessibilityHidden(true)
            Text(label).font(FridgeType.caption).lineLimit(1).minimumScaleFactor(0.75)
        }
        .padding(.vertical, DS.small)
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .foregroundStyle(selected ? Palette.violetFill : Palette.ink)
        .frame(maxWidth: .infinity, minHeight: DS.ctaHeight)
        .background {
            if selected {
                Capsule().fill(Palette.ink.opacity(0.07))
                    .matchedGeometryEffect(id: "selection", in: tabMotion)
            }
        }
        .contentShape(Rectangle())
    }

    @ViewBuilder private var home: some View {
        fridgeSummary
        if count(.soon) + count(.expired) > 0 { useFirstCard }
        TripNotice(profile: profile, items: items.filter { $0.frozenAt == nil }, remix: remix)
        #if !IPHONE_PREVIEW
        if !Household.shared.state.shoppers.isEmpty {
            NavigationLink { HouseholdView() } label: {
                HStack {
                    FridgeIcon(.iconBasket, size: 36)
                    Text("Shopping now: \(Household.shared.state.shoppers)").font(FridgeType.label)
                    Spacer()
                    FridgeIcon(.kitPlus)
                }.card(fill: Palette.lilac)
            }.buttonStyle(.plain)
        }
        #endif
        if let change = notifications.widgetChange {
            Button("Undo widget finish") {
                do {
                    try KitchenStore.shared.dispatch(.review(change, undo: true), in: modelContext)
                } catch { errorMessage = "That grocery changed. Your newer edit was kept." }
                notifications.widgetChange = nil
            }.buttonStyle(KitButtonStyle(variant: .soft))
        }
        if !items.isEmpty {
            ShelfPreview(items: items, profile: profile, pulse: { isCheckingStock = true }, inspect: { inspecting = $0 })
        }
        if let shelfChange {
            Button("Undo amount change") {
                do {
                    try KitchenStore.shared.dispatch(.review(shelfChange, undo: true), in: modelContext)
                    Haptics.tap()
                } catch { errorMessage = "The item changed. Your newer edit was kept." }
                self.shelfChange = nil
            }.buttonStyle(KitButtonStyle(variant: .soft))
        }
        VStack(spacing: DS.itemSpacing) {
            checkinCard
            if !items.isEmpty {
                DisclosureGroup("Freshness details") { freshnessCard }
                    .font(FridgeType.label).card()
            }
        }
    }

    private func openShortcut(_ shortcut: DashboardGuide.Shortcut) {
        switch shortcut {
        case .add: isAdding = true
        case .inventory(let filter):
            if let filter { path.append(filter) } else { path.append("all") }
        case .checkin: isEditingCheckin = true
        case .profile: isShowingProfile = true
        case .assistant(let mode): assistantMode = mode
        }
    }

    private var stockLabel: some View {
        let countLabel = stockCount == 1 ? "1 item" : "\(stockCount) items"
        return VStack(alignment: .leading, spacing: DS.small) {
            Text(countLabel)
                .fridgeHeading(FridgeType.heading, color: Palette.midnight)
                .contentTransition(.numericText())
            Text(summary)
                .font(FridgeType.detail)
                .foregroundStyle(count(.expired) > 0 ? Palette.cherry : count(.soon) > 0 ? Palette.amber : Palette.muted)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private var stockMascot: some View {
        // Keep one drawing on screen. Re-enter the idle loop at frame zero,
        // which matches the final catch pose, instead of blending two props.
        Color.clear
            .frame(width: DS.scanMascotHeight, height: DS.scanMascotHeight)
            .anchorPreference(key: MascotBounds.self, value: .bounds) { $0 }
            .overlay {
                if !showCatch {
                    GroceryArt(mascot: .fridgeBasket)
                        .transition(.identity)
                }
            }
            .accessibilityHidden(true)
    }

    private var fridgeSummary: some View {
        VStack(alignment: .leading, spacing: 0) {
            stockMascot
                .frame(maxWidth: .infinity)
                .padding(.top, DS.sectionSpacing)
                .padding(.bottom, DS.itemSpacing)
            if items.isEmpty {
                VStack(spacing: DS.itemSpacing) {
                    Text("Add your first grocery").fridgeHeading(FridgeType.title, color: Palette.midnight)
                        .accessibilityAddTraits(.isHeader)
                    Text("Start with milk, eggs or anything you have. Add a date to track when it expires.")
                        .font(FridgeType.body).foregroundStyle(Palette.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .padding(.bottom, DS.sectionSpacing)
                addItem
            } else {
                FittingRow {
                    NavigationLink(value: "all") {
                        HStack(spacing: DS.inset) {
                            stockLabel
                            FridgeIcon(.kitChevronRight, size: 16).foregroundStyle(Palette.blue)
                        }
                        .frame(maxWidth: .infinity, minHeight: DS.rowHeight, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(KitPressStyle())
                    .accessibilityLabel("In your fridge, \(stockCount) \(stockCount == 1 ? "item" : "items")")
                    .accessibilityValue(summary)
                    .accessibilityIdentifier("fridgeSummary")
                    addItem
                }
                .card()
            }
            FittingRow {
                Button { assistantMode = .scan } label: {
                    Label("Scan fridge", fridgeIcon: .iconCamera, size: 30)
                        .frame(maxWidth: .infinity)
                }
                if items.contains(where: { $0.available }) {
                    Button { remix(nil) } label: {
                        Label("Dinner Deck", fridgeIcon: .iconRecipes, size: 30)
                            .frame(maxWidth: .infinity)
                    }
                    .accessibilityIdentifier("findRecipes")
                }
            }
            .buttonStyle(KitButtonStyle(variant: .ghost))
            .padding(.top, DS.inset)
        }
        .foregroundStyle(Palette.ink)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.28), value: items.isEmpty)
    }

    private var addItem: some View {
        Button { isAdding = true } label: {
            Label("Add item", fridgeIcon: .kitPlus, size: 26)
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(KitButtonStyle())
    }

    private var dinnerDeck: some View {
        Button { remix(nil) } label: {
            Label("Dinner Deck", fridgeIcon: .kitBookOpen)
                .frame(maxWidth: .infinity)
        }
        .accessibilityIdentifier("findRecipes")
        .buttonStyle(KitButtonStyle(variant: .soft, tone: .info))
    }

    @ViewBuilder private var scanTools: some View {
        DashboardIntro(mascot: .fridgeGallery, title: "Scan your fridge",
                       detail: "Take a photo or choose one from your library. Review the items before adding them.")
        Button { assistantMode = .scan } label: {
            Label("Scan fridge", fridgeIcon: .kitCamera).frame(maxWidth: .infinity)
        }.buttonStyle(KitButtonStyle())
        VStack(spacing: DS.inset) {
            Text("Practice without changing your fridge").cardCaption()
            Button { isShowingDemo = true } label: {
                Label("Demo scan", fridgeIcon: .kitImageSquarePictureLibrary)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(KitButtonStyle(variant: .soft, tone: .info))
            .accessibilityIdentifier("demoScan")
            SampleFridgeButton()
        }.card()
    }

    @ViewBuilder private var mealTools: some View {
        if items.contains(where: { $0.available }) {
            DashboardIntro(mascot: .fridgeDeck, title: "What’s for dinner?",
                           detail: "Find recipes using what’s in your fridge, or pick a craving below.")
            dinnerDeck
        } else {
            DashboardIntro(mascot: .fridgeHungry, title: "Dinner Deck", detail: "Add groceries to get recipes for what you have.")
        }
        NavigationLink { SavedMealsView(profile: profile) } label: {
            Label("Saved recipes", fridgeIcon: .kitSparkles).frame(maxWidth: .infinity)
        }.buttonStyle(KitButtonStyle(variant: .soft, tone: .discovery))
        FittingRow {
            Button { assistantMode = .plate } label: {
                Label("Snap plate", fridgeIcon: .kitCamera).frame(maxWidth: .infinity, minHeight: 44)
            }
            .accessibilityIdentifier("snapPlate")
            NavigationLink {
                MealDiary(profile: profile)
            } label: {
                Label("Meal diary", fridgeIcon: .kitCalendar).frame(maxWidth: .infinity, minHeight: 44)
            }.accessibilityIdentifier("mealDiary")
        }
        .buttonStyle(KitButtonStyle(variant: .ghost, tone: .info))
        .padding(.top, 8)
        KitchenDashboard(profile: profile, items: items.filter { $0.frozenAt == nil }, energy: $energy, remix: remix)
    }

    private var freshnessCard: some View {
        VStack(alignment: .leading, spacing: DS.itemSpacing) {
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
                                .monospacedDigit()
                                .kitBadge(freshness.tone)
                                .contentTransition(.numericText())
                            FridgeIcon(.kitChevronRight, size: 15)
                                .foregroundStyle(Palette.muted)
                        }
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var checkinCard: some View {
        Button { isEditingCheckin = true } label: {
            HStack(spacing: DS.inset) {
                let enabled = profile.remindersEnabled && notifications.authorized
                FridgeIcon(enabled ? .kitBell : .kitNotificationOffBell).foregroundStyle(Palette.violetFill)
                Text("Check-in").font(FridgeType.label)
                Spacer(minLength: 0)
                Text(enabled ? profile.checkinTimeLabel : "Off")
                    .font(FridgeType.detail).foregroundStyle(Palette.muted)
                FridgeIcon(.kitChevronRight, size: 16)
            }
            .frame(minHeight: DS.rowHeight)
            .padding(.horizontal, DS.cardPadding)
            .softSurface(fill: Palette.surface)
        }
        .buttonStyle(KitPressStyle())
        .accessibilityIdentifier("checkinCard")
    }

    private var useFirstCard: some View {
        let soon = urgent
        return VStack(spacing: 0) {
            if soon.isEmpty {
                NavigationLink {
                    InventoryView(filter: .expired)
                } label: {
                    statusLabel("Check expired items", detail: summary, item: nil)
                }
                .buttonStyle(.plain)
            } else {
                ScrollView(.horizontal) {
                    HStack(spacing: DS.itemSpacing) {
                        ForEach(soon.prefix(5)) { item in
                            HStack {
                                NavigationLink(value: Freshness.soon) {
                                    statusLabel("Use first · \(item.name)", detail: item.expiryLabel, item: item)
                                }
                                .buttonStyle(.plain)
                                ItemMenu(item: item) { editing = item }
                            }
                            .containerRelativeFrame(.horizontal)
                        }
                    }
                    .scrollTargetLayout()
                }
                .scrollTargetBehavior(.viewAligned)
                .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
            }
        }
        .padding(DS.cardPadding)
        .softSurface(fill: soon.isEmpty ? Palette.blush : Palette.watermelon.opacity(0.13))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("expiryStatus")
    }

    private func statusLabel(_ title: String, detail: String, item: FridgeItem?) -> some View {
        HStack(spacing: DS.itemSpacing) {
            if !typeSize.isAccessibilitySize {
                if let item {
                    ShelfArt(item: item, size: DS.rowHeight)
                } else {
                    FridgeIcon(.iconExpired, size: DS.rowHeight)
                }
            }
            VStack(alignment: .leading, spacing: DS.small) {
                Text(title).cardCaption().lineLimit(typeSize.isAccessibilitySize ? nil : 1)
                Text(detail).font(FridgeType.detail).liveValue()
                    .foregroundStyle(item == nil ? Palette.cherry : Palette.berry)
                    .lineLimit(typeSize.isAccessibilitySize ? nil : 2)
                    .minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            FridgeIcon(.kitChevronRight, size: 16)
        }
    }

    private func refreshDashboard(replay: Bool = true) async {
        if replay && section == .fridge && !reduceMotion {
            settling = false
            catching = true
            catchID += 1
        }
        KitchenStore.shared.refresh(in: modelContext)
        await sync()
        KitchenStore.shared.refresh(in: modelContext)
        await notifications.refresh()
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

private extension View {
    @ViewBuilder func dashboardBarGlass() -> some View {
        if #available(iOS 26.0, *) {
            glassEffect(.regular, in: Capsule())
        } else {
            background(.regularMaterial, in: Capsule())
                .shadow(color: Palette.ink.opacity(0.09), radius: DS.inset, y: DS.small)
        }
    }
}

// Animate only the artwork, leaving the labels and touch targets stationary.
private struct DashboardIcon: View {
    let icon: ImageResource
    let beat: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var appeared = false

    private var angle: Double {
        switch icon {
        case .iconApple: -24
        case .iconBasket: 17
        case .iconRecipes: -13
        case .iconCamera: 0
        default: 12
        }
    }

    var body: some View {
        Group {
            if icon == .fridgeAssistant {
                FridgeMark(image: icon).frame(width: 32, height: 32)
            } else {
                Image(icon).resizable().scaledToFit().frame(width: 28, height: 28)
            }
        }
        .keyframeAnimator(initialValue: CGFloat.zero, trigger: appeared ? beat : -1) { artwork, value in
            let progress = reduceMotion ? 0 : value
            artwork
                .scaleEffect(1 + progress * (icon == .iconCamera ? 0.28 : 0.12))
                .rotationEffect(.degrees(angle * Double(progress)))
                .offset(y: -progress * (icon == .iconApple ? 9 : 5))
                .overlay {
                    if icon == .iconCamera {
                        Circle().fill(.white).opacity(max(0, Double(progress) - 0.3))
                            .frame(width: 14, height: 14)
                    }
                }
        } keyframes: { _ in
            CubicKeyframe(1, duration: 0.18)
            CubicKeyframe(-0.28, duration: 0.14)
            CubicKeyframe(0.15, duration: 0.12)
            CubicKeyframe(0, duration: 0.14)
        }
        .task {
            let order = [ImageResource.iconApple, .iconBasket, .iconCamera, .iconRecipes, .fridgeAssistant]
            let index = order.firstIndex(of: icon) ?? 0
            try? await Task.sleep(for: .milliseconds(100 * index))
            appeared = true
        }
    }
}

#if DEBUG
#Preview {
    DashboardView(profile: PreviewData.profile)
        .modelContainer(PreviewData.container)
}
#endif
