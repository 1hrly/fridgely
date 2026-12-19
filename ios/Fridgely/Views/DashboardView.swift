import SwiftData
import SwiftUI

struct DashboardView: View {
    @Bindable var profile: UserProfile
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \FridgeItem.expiresAt) private var items: [FridgeItem]
    @State private var assistantMode: AssistantView.Mode?
    @State private var isAdding = false
    @State private var editing: FridgeItem?
    @State private var isShowingProfile = false
    @State private var isEditingCheckin = false
    @State private var errorMessage: String?

    private var presentingSheet: Bool {
        isShowingProfile || isAdding || isEditingCheckin || editing != nil || assistantMode != nil
    }

    private var stockCount: Int { items.reduce(0) { $0 + $1.stockCount } }

    private func count(_ freshness: Freshness) -> Int {
        items.reduce(0) { $0 + ($1.freshness == freshness ? $1.stockCount : 0) }
    }

    private var urgent: [FridgeItem] {
        items.filter { $0.freshness == .soon }
    }

    private var hoursUntilCheckin: Int {
        let delta = (profile.checkinHour - Calendar.current.component(.hour, from: .now) + 24) % 24
        return delta == 0 ? 24 : delta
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
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    fridgeCard
                    if !urgent.isEmpty { useFirstCard }
                    if !items.isEmpty { freshnessCard }
                    HStack(spacing: 14) {
                        if !items.isEmpty { expiringCard }
                        checkinCard
                    }
                    .frame(minHeight: 140)
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 24)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Hi, \(firstName)")
            .onChange(of: presentingSheet) { if presentingSheet { Haptics.tap() } }
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button { isShowingProfile = true } label: {
                        Text(profile.initials)
                            .font(.subheadline.bold())
                            .foregroundStyle(.white)
                            .frame(width: 34, height: 34)
                            .background(Color.accentColor, in: Circle())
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
            .sheet(isPresented: $isEditingCheckin) { CheckinEditorView(checkinHour: $profile.checkinHour) }
            .sheet(item: $assistantMode) { mode in
                AssistantView(profile: profile, mode: mode)
                    .presentationDetents([.medium, .large])
                    .presentationDragIndicator(.visible)
            }
            .alert("Something went wrong", isPresented: .constant(errorMessage != nil)) {
                Button("OK") { errorMessage = nil }
            } message: {
                Text(errorMessage ?? "")
            }
        }
    }

    private var fridgeCard: some View {
        let status = summary
        return VStack(alignment: .leading, spacing: 0) {
            NavigationLink(value: "all") {
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("In your fridge").font(.subheadline.weight(.semibold))
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Text("\(stockCount)")
                                .font(.system(size: 56, weight: .bold, design: .rounded))
                                .contentTransition(.numericText())
                            Text(stockCount == 1 ? "item" : "items")
                                .font(.title3.weight(.medium))
                                .opacity(0.85)
                        }
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                        Text(status.text)
                            .font(.subheadline)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                    FridgeMark(image: status.mascot)
                        .frame(width: 104, height: 108)
                    Image(systemName: "chevron.right")
                        .font(.footnote.weight(.semibold))
                        .opacity(0.7)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("In your fridge, \(stockCount) \(stockCount == 1 ? "item" : "items")")
            .accessibilityValue(status.text)
            .accessibilityIdentifier("fridgeSummary")

            #if !IPHONE_PREVIEW
            Button { assistantMode = .ask } label: {
                HStack(spacing: 10) {
                    Image(systemName: "sparkles").foregroundStyle(Color(hex: 0x08744C))
                    Text("Ask Fridgely").font(.headline)
                    Spacer()
                    Image(systemName: "arrow.up.right").font(.subheadline.bold())
                }
                .foregroundStyle(Color(hex: 0x11291D))
                .padding(.horizontal, 18)
                .frame(minHeight: 50)
                .background(.white, in: Capsule())
            }
            .buttonStyle(.plain)
            .padding(.top, 18)
            .accessibilityIdentifier("askFridgely")
            #endif

            HStack(spacing: 10) {
                Button { isAdding = true } label: {
                    Label("Add item", systemImage: "plus")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity, minHeight: 46)
                        .background(.black.opacity(0.18), in: Capsule())
                }
                #if !IPHONE_PREVIEW
                Button { assistantMode = .scan } label: {
                    Label("Scan fridge", systemImage: "camera.fill")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity, minHeight: 46)
                        .background(.black.opacity(0.18), in: Capsule())
                }
                #endif
            }
            .buttonStyle(.plain)
            .padding(.top, 10)
        }
        .card(.green)
        .animation(.snappy, value: stockCount)
    }

    private var freshnessCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Freshness").cardCaption()
            GeometryReader { proxy in
                HStack(spacing: 3) {
                    if items.isEmpty {
                        Capsule().fill(.white.opacity(0.25))
                    } else {
                        ForEach(Freshness.allCases.filter { count($0) > 0 }) { freshness in
                            Capsule()
                                .fill(freshness.onColor)
                                .frame(width: max(0, proxy.size.width - 6) * CGFloat(count(freshness)) / CGFloat(max(1, stockCount)))
                        }
                    }
                }
            }
            .frame(height: 10)
            .animation(.snappy, value: Freshness.allCases.map { count($0) })
            VStack(spacing: 0) {
                ForEach(Freshness.allCases) { freshness in
                    if freshness != .fresh { Divider().overlay(.white.opacity(0.25)) }
                    NavigationLink(value: freshness) {
                        HStack(spacing: 10) {
                            Circle().fill(freshness.onColor).frame(width: 10, height: 10)
                            Text(freshness.label)
                            Spacer()
                            Text("\(count(freshness))")
                                .font(.body.monospacedDigit().weight(.semibold))
                                .contentTransition(.numericText())
                            Image(systemName: "chevron.right")
                                .font(.footnote.weight(.semibold))
                                .opacity(0.6)
                        }
                        .frame(height: 40)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .card(.blue)
    }

    private var expiringCard: some View {
        NavigationLink(value: Freshness.soon) {
            VStack(alignment: .leading, spacing: 0) {
                Text("Expiring soon").cardCaption()
                Spacer()
                Text("\(count(.soon))")
                    .font(.system(size: 44, weight: .bold, design: .rounded))
                    .contentTransition(.numericText())
                Text("in the next 2 days")
                    .font(.caption)
                    .opacity(0.85)
            }
            .card(.copper)
        }
        .buttonStyle(.plain)
    }

    private var checkinCard: some View {
        Button { isEditingCheckin = true } label: {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Text("Check-in").cardCaption()
                    Spacer()
                    Image(systemName: "pencil")
                        .font(.footnote.weight(.semibold))
                        .opacity(0.7)
                }
                Spacer()
                Text(profile.checkinTimeLabel)
                    .font(.system(size: 30, weight: .bold, design: .rounded))
                    .minimumScaleFactor(0.7)
                    .lineLimit(1)
                Text("in \(hoursUntilCheckin) \(hoursUntilCheckin == 1 ? "hour" : "hours")")
                    .font(.caption)
                    .opacity(0.85)
            }
            .card(.lime)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("checkinCard")
    }

    private var useFirstCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Use these first").cardCaption()
            VStack(spacing: 0) {
                ForEach(urgent.prefix(5)) { item in
                    if item.id != urgent.first?.id { Divider().overlay(.white.opacity(0.25)) }
                    HStack {
                        ItemRow(item: item, isOnColor: true)
                        ItemMenu(item: item) { editing = item }
                    }
                    .frame(minHeight: 52)
                }
            }
        }
        .tint(.white)
        .card(.pink)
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

extension Color {
    init(hex: UInt32) {
        self.init(red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
    }
}
