import SwiftData
import SwiftUI

struct DashboardView: View {
    @Bindable var profile: UserProfile
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \FridgeItem.expiresAt) private var items: [FridgeItem]
    @State private var isScanning = false
    @State private var isAdding = false
    @State private var isShowingProfile = false
    @State private var isEditingCheckin = false
    @State private var errorMessage: String?

    private func count(_ freshness: Freshness) -> Int { items.count { $0.freshness == freshness } }

    private var urgent: [FridgeItem] {
        items.filter { $0.freshness != .fresh }.sorted { ($0.expiresAt ?? .distantFuture) < ($1.expiresAt ?? .distantFuture) }
    }

    private var hoursUntilCheckin: Int {
        let delta = (profile.checkinHour - Calendar.current.component(.hour, from: .now) + 24) % 24
        return delta == 0 ? 24 : delta
    }

    private var firstName: String { profile.name.split(separator: " ").first.map(String.init) ?? profile.name }

    private var summary: String {
        if items.isEmpty { return "Add what you have to start tracking." }
        if count(.expired) > 0 { return "\(count(.expired)) expired, \(count(.soon)) expiring soon" }
        if count(.soon) > 0 { return "\(count(.soon)) expiring in the next 2 days" }
        return "Everything is fresh"
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    fridgeCard
                    freshnessCard
                    HStack(spacing: 14) {
                        expiringCard
                        checkinCard
                    }
                    .frame(height: 150)
                    useFirstCard
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 24)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Hi, \(firstName)")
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
            .refreshable { await sync() }
            .task { await sync() }
            .sheet(isPresented: $isShowingProfile) { ProfileView(profile: profile) }
            .sheet(isPresented: $isAdding) { AddItemView() }
            .sheet(isPresented: $isEditingCheckin) { CheckinEditorView(checkinHour: $profile.checkinHour) }
            .fullScreenCover(isPresented: $isScanning) {
                ScanView { image in
                    Task { await upload(image) }
                }
                .ignoresSafeArea()
            }
            .alert("Something went wrong", isPresented: .constant(errorMessage != nil)) {
                Button("OK") { errorMessage = nil }
            } message: {
                Text(errorMessage ?? "")
            }
        }
    }

    private var fridgeCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            NavigationLink(value: "all") {
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Label("In your fridge", systemImage: "refrigerator.fill")
                            .font(.subheadline.weight(.semibold))
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.footnote.weight(.semibold))
                            .opacity(0.7)
                    }
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text("\(items.count)")
                            .font(.system(size: 56, weight: .bold, design: .rounded))
                            .contentTransition(.numericText())
                        Text(items.count == 1 ? "item" : "items")
                            .font(.title3.weight(.medium))
                            .opacity(0.85)
                    }
                    Text(summary)
                        .font(.subheadline)
                        .opacity(0.85)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("fridgeSummary")

            HStack(spacing: 10) {
                Button { isAdding = true } label: {
                    Label("Add item", systemImage: "plus")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color(hex: 0x0B0B0C))
                        .frame(maxWidth: .infinity, minHeight: 46)
                        .background(.white, in: Capsule())
                }
                Button { isScanning = true } label: {
                    Label("Scan fridge", systemImage: "camera.fill")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity, minHeight: 46)
                        .background(.white.opacity(0.2), in: Capsule())
                }
            }
            .buttonStyle(.plain)
            .padding(.top, 18)
        }
        .card(.green)
        .animation(.snappy, value: items.count)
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
                                .frame(width: max(8, (proxy.size.width - 6) * CGFloat(count(freshness)) / CGFloat(items.count)))
                        }
                    }
                }
            }
            .frame(height: 10)
            .animation(.snappy, value: items.map(\.id))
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
            if urgent.isEmpty {
                Text(items.isEmpty ? "Your fridge is empty." : "Nothing is expiring in the next two days.")
                    .opacity(0.9)
                    .padding(.top, 4)
            } else {
                VStack(spacing: 0) {
                    ForEach(urgent.prefix(5)) { item in
                        if item.id != urgent.first?.id { Divider().overlay(.white.opacity(0.25)) }
                        HStack {
                            ItemRow(item: item, isOnColor: true)
                            Menu {
                                Button("Used", systemImage: "checkmark") { withAnimation { modelContext.delete(item) } }
                                Button("Tossed", systemImage: "trash", role: .destructive) { withAnimation { modelContext.delete(item) } }
                            } label: {
                                Image(systemName: "ellipsis.circle")
                                    .font(.title3)
                                    .frame(width: 44, height: 44)
                            }
                            .accessibilityLabel("Actions for \(item.name)")
                        }
                        .frame(minHeight: 52)
                    }
                }
            }
        }
        .tint(.white)
        .card(.pink)
    }

    private func sync() async {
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

    private func upload(_ image: UIImage) async {
        guard InventorySync.isConnected else {
            errorMessage = "Photo scanning needs the server, which isn't connected yet. Use Add item for now."
            return
        }
        guard let jpeg = ImageCompressor.jpeg(from: image) else { return }
        do {
            try await APIClient.shared.uploadScan(jpeg: jpeg)
            await sync()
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
