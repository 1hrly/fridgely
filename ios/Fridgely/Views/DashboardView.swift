import SwiftData
import SwiftUI

struct DashboardView: View {
    @Bindable var profile: UserProfile
    @ObservedObject private var notifications = NotificationManager.shared
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dynamicTypeSize) private var typeSize
    @Query(sort: \FridgeItem.expiresAt) private var items: [FridgeItem]
    @State private var path = NavigationPath()
    @State private var assistantMode: AssistantView.Mode?
    @State private var isAdding = false
    @State private var editing: FridgeItem?
    @State private var isShowingProfile = false
    @State private var isEditingCheckin = false
    @State private var isShowingDemo = false
    @State private var errorMessage: String?

    private var presentingSheet: Bool {
        isShowingProfile || isAdding || isEditingCheckin || isShowingDemo || editing != nil || assistantMode != nil
    }

    private var stockCount: Int { items.reduce(0) { $0 + $1.stockCount } }

    private func count(_ freshness: Freshness) -> Int {
        items.reduce(0) { $0 + ($1.freshness == freshness ? $1.stockCount : 0) }
    }

    private var urgent: [FridgeItem] {
        items.filter { $0.freshness == .soon }
    }

    private var firstName: String { profile.name.split(separator: " ").first.map(String.init) ?? profile.name }

    private var summary: (text: String, mascot: ImageResource) {
        if items.isEmpty { return ("Add your first grocery to get started.", .fridgeBasket) }
        let expired = count(.expired), soon = count(.soon)
        if expired > 0 { return ("\(expired) expired, \(soon) expiring soon", .fridgeCalendar) }
        if soon > 0 { return ("\(soon) expiring in the next 2 days", .fridgeSoon) }
        if items.contains(where: { $0.expiresAt == nil }) { return ("No upcoming expiry dates", .fridgeWelcome) }
        return ("Everything is fresh", .fridgeFresh)
    }

    var body: some View {
        let stats = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 16)) : AnyLayout(HStackLayout(spacing: 14))
        NavigationStack(path: $path) {
            ScrollView {
                VStack(spacing: 16) {
                    fridgeSummary
                    if !urgent.isEmpty { useFirstCard }
                    if !items.isEmpty { freshnessCard }
                    stats {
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
                    DashboardGuide(items: items, checkinTime: profile.checkinTimeLabel, open: openShortcut)
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 12)
            }
            .fridgeBackground(hour: Calendar.current.component(.hour, from: .now))
            .fridgeNavigationTitle(Text("Hi, \(firstName)"))
            .onChange(of: presentingSheet) { if presentingSheet { Haptics.tap() } }
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button { isShowingProfile = true } label: {
                        Text(profile.initials)
                            .font(FridgeType.medium(14, relativeTo: .subheadline))
                            .foregroundStyle(Palette.ink)
                            .lineLimit(1)
                            .minimumScaleFactor(0.65)
                            .frame(width: 34, height: 34)
                            .background(Palette.surface, in: Circle())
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
            .sheet(isPresented: $isAdding) { ItemEditorView() }
            .sheet(item: $editing) { ItemEditorView(item: $0) }
            .fullScreenCover(isPresented: $isShowingDemo) { DemoScanView() }
            .fullScreenCover(isPresented: $isEditingCheckin) {
                CheckinEditorView(checkinHour: $profile.checkinHour, remindersEnabled: $profile.remindersEnabled)
            }
            .sheet(item: $assistantMode) { mode in
                AssistantView(profile: profile, mode: mode)
                    .presentationDetents(mode == .recipes ? [.large] : [.medium, .large])
                    .presentationDragIndicator(.visible)
            }
            .alert("Something went wrong", isPresented: .constant(errorMessage != nil)) {
                Button("OK") { errorMessage = nil }
            } message: {
                Text(errorMessage ?? "")
            }
        }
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
            .foregroundStyle(Palette.actionInk)
            .padding(.horizontal, 18)
            .padding(.vertical, 10)
            .frame(minHeight: 56)
            .background(Palette.action, in: Capsule())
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
                                .fridgeHeading(FridgeType.hero.monospacedDigit())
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
                    GroceryArt(mascot: status.mascot)
                        .frame(width: typeSize.isAccessibilitySize ? 64 : 132, height: 132)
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

            #if !IPHONE_PREVIEW
            let actions = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 10)) : AnyLayout(HStackLayout(spacing: 10))
            actions {
                Button { assistantMode = .ask } label: {
                    Label("Ask Fridgely", fridgeIcon: .iconChat, size: 26)
                        .frame(maxWidth: .infinity, minHeight: 50)
                        .background(Palette.surface, in: Capsule())
                }
                .accessibilityIdentifier("askFridgely")
                if items.contains(where: { $0.freshness != .expired }) {
                    Button { assistantMode = .recipes } label: {
                        Label("Recipes", fridgeIcon: .iconRecipes, size: 26)
                            .frame(maxWidth: .infinity, minHeight: 50)
                            .background(Palette.surface, in: Capsule())
                    }
                    .accessibilityIdentifier("findRecipes")
                }
            }
            .font(FridgeType.label)
            .buttonStyle(.plain)
            .padding(.top, 18)
            #endif

            HStack(spacing: 10) {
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
                        .background(Palette.surface.opacity(0.78), in: Capsule())
                }
                .buttonStyle(.plain)
                #endif
            }
            .padding(.top, 14)
        }
        .foregroundStyle(Palette.ink)
        .padding(.vertical, 6)
        .animation(.snappy, value: stockCount)
    }

    private var freshnessCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Freshness").cardCaption()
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
                    .fridgeHeading(FridgeType.medium(36, relativeTo: .largeTitle).monospacedDigit())
                    .contentTransition(.numericText())
                Text("in the next 2 days")
                    .font(FridgeType.caption)
                    .foregroundStyle(Palette.muted)
            }
            .card()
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
                    .fridgeHeading(FridgeType.medium(26, relativeTo: .title2))
                    .minimumScaleFactor(0.7)
                    .lineLimit(1)
                Text(profile.remindersEnabled && notifications.authorized ? "Reminders on" : "Reminders off")
                    .font(FridgeType.caption)
                    .foregroundStyle(Palette.muted)
            }
            .card()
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
