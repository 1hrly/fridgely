#if IPHONE_PREVIEW
import SwiftUI
import SwiftData
import UIKit

// Only mounted with the in-memory test container. Capture this app's window only.
struct PreviewScreenCheck: View {
    @Environment(\.modelContext) private var context
    @State private var profile = UserProfile(name: "Taylor", age: 30, gender: .undisclosed, checkinHour: 18)
    @State private var item = FridgeItem(id: UUID().uuidString, name: "Eggs", quantity: 6,
                                        unit: "pcs", expiresAt: Date.now.addingTimeInterval(86400))
    @State private var sliderItem = FridgeItem(id: UUID().uuidString, name: "Eggs", quantity: 100,
                                              unit: "pcs", expiresAt: Date.now.addingTimeInterval(86400))
    @State private var produceItem: FridgeItem?
    @State private var shelfSamples: [FridgeItem] = []
    @State private var produceEdits: [AssistantUpdate.Edit] = []
    @State private var sliderFraction = 1.0
    @State private var keyboardTarget: CGFloat?
    @State private var showingInspector = false
    @State private var iconPage: [String] = []
    @State private var motionHour = 8
    @State private var current = "Preparing"
    private let screens = ["Dashboard", "Morning", "Noon", "Evening", "Night", "Profile", "Kitchen", "Inventory", "Add", "Edit", "Shelves",
                           "Amount", "Pulse", "DailyEditor", "Guide", "Sources", "Chat", "Consent",
                           "Recipes", "Cook", "Diary", "Plate", "Saved", "Shopping", "Store", "Sample", "Demo", "Scanning", "ScanMiss", "ScanMatch", "ScanStocked", "Loading",
                           "Avatar", "AvatarProfile", "AvatarDashboard"]

    var body: some View {
        ZStack { screen.id(current) }
            .allowsHitTesting(false)
            .sheet(isPresented: $showingInspector) {
                ShelfInspector(item: sliderItem, profile: profile, applied: { _ in }, checkFraction: sliderFraction)
                    .presentationDetents([.height(DS.inspectorHeight)])
                    .allowsHitTesting(false)
            }
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillChangeFrameNotification)) { note in
                keyboardTarget = (note.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect)?.minY
            }
            .task { await run() }
    }

    @ViewBuilder private var screen: some View {
        if let step = OnboardingView.Step.allCases.first(where: { String(describing: $0) == current }) {
            OnboardingView(previewing: step)
        } else {
            switch current {
            case "Icons":
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 6), spacing: DS.inset) {
                    ForEach(iconPage, id: \.self) { name in
                        VStack(spacing: DS.small) {
                            let art = GroceryIcon.image(for: name)
                            Image(art).resizable().scaledToFit().frame(width: 40, height: 40)
                            Image(art).resizable().scaledToFit().frame(width: 20, height: 20)
                            Text(name).font(.system(size: 10)).lineLimit(1).minimumScaleFactor(0.5)
                        }
                    }
                }
                .padding(.horizontal, DS.inset)
                .background(.white)
            case "Motion":
                CheckinEditorView(checkinHour: $motionHour, remindersEnabled: .constant(false),
                                  smartTiming: .constant(false), learnedTime: "6 PM")
            case "Catch", "StockedCatch": DashboardView(profile: profile, catching: true)
            case "Basket", "GuestScan", "GuestPhoto", "GuestChat": AssistantView(profile: profile, mode: current == "GuestChat" ? .ask : .scan)
            case "Interactions": DashboardView(profile: profile)
            case "Dashboard", "EmptyDashboard": DashboardView(profile: profile)
            case "Morning", "Noon", "Evening", "Night":
                CheckinEditorView(checkinHour: .constant(["Morning": 8, "Noon": 12, "Evening": 17, "Night": 22][current] ?? 12),
                                  remindersEnabled: .constant(false), smartTiming: .constant(false), learnedTime: "6 PM")
            case "Profile": ProfileView(profile: profile)
            // Pick produce artwork, then show it where the initials used to be.
            case "Avatar": AvatarPicker(profile: profile).onAppear { profile.avatarIcon = "Pomegranate" }
            case "AvatarProfile": ProfileView(profile: profile)
            case "LargeDashboard": DashboardView(profile: profile).dynamicTypeSize(.accessibility2)
            case "ListTab": DashboardView(profile: profile, section: .list)
            case "ScanTab": DashboardView(profile: profile, section: .scan)
            case "MealsTab": DashboardView(profile: profile, section: .meals)
            case "AvatarDashboard": DashboardView(profile: profile)
            case "Kitchen": NavigationStack { KitchenSettingsView(profile: profile) }
            case "Inventory": NavigationStack { InventoryView() }
            case "Add": ItemEditorView()
            case "Edit": ItemEditorView(item: item)
            case "ProduceReview": ProduceCheckReview(edits: produceEdits, skipped: []).padding()
            case "ProducePulse":
                if let produceItem { FridgePulseView(profile: profile, items: [item, produceItem]) }
            case "ProduceDetail":
                if let produceItem { ShelfInspector(item: produceItem, profile: profile) { _ in } }
            case "Shelves": NavigationStack { FridgeShelves(profile: profile) }
            case "LargeShelves": NavigationStack { FridgeShelves(profile: profile) }.dynamicTypeSize(.accessibility1)
            case "ShelfNames":
                VStack(spacing: DS.sectionSpacing) {
                    ShelfPreview(items: shelfSamples, profile: profile, pulse: {}, inspect: { _ in })
                    ShelfPreview(items: Array(shelfSamples.reversed()), profile: profile, pulse: {}, inspect: { _ in })
                        .frame(width: 320 - 2 * DS.screenPadding)
                    ShelfPreview(items: shelfSamples, profile: profile, pulse: {}, inspect: { _ in })
                        .dynamicTypeSize(.accessibility1)
                }
                .padding(.horizontal, DS.screenPadding)
                .fridgeBackground()
            case "ShelfAmount":
                if let sample = shelfSamples.last { ShelfInspector(item: sample, profile: profile) { _ in } }
            case "Amount": ShelfInspector(item: item, profile: profile) { _ in }
            case "Pulse": FridgePulseView(profile: profile, items: [item])
            case "DailyEditor":
                CheckinEditorView(checkinHour: .constant(18), remindersEnabled: .constant(false),
                                  smartTiming: .constant(false), learnedTime: "6 PM")
            case "Guide": GuideSheet(items: [item], checkinTime: "6 PM") { _ in }
            case "Sources": FoodSourcesView()
            case "Chat": AssistantView(profile: profile, mode: .ask)
            case "Consent": AIConsentView(profile: profile)
            case "Recipes": AssistantView(profile: profile, mode: .recipes)
            case "Cook":
                CookSteps(recipe: RecipeSuggestion(title: "Eggs", minutes: 10, ingredients: [],
                                                   steps: ["Crack the eggs into a bowl.", "Whisk."]),
                          available: [item], back: {}, finish: {}, errorMessage: nil, warnAllergens: false)
            case "Diary": NavigationStack { MealDiary(profile: profile) }
            case "Plate":
                PlateReview(plate: PlateEstimate(title: "Eggs", ingredients: [
                    .init(index: 0, name: "Eggs", quantity: 2, unit: "pcs")
                ]), original: [.init(item)], thumbnail: nil, recentlyCooked: [],
                            confirm: { _, _ in }, retake: {}, errorMessage: nil)
            case "Saved": NavigationStack { SavedMealsView(profile: profile) }
            case "Shopping": NavigationStack { GroceryListView(profile: profile, input: .constant("")) }
            case "Store": StoreCheckView(profile: profile)
            case "Sample": SampleFridgeView(profile: nil)
            case "Demo": DemoScanView()
            case "Scanning", "ScanMiss", "ScanMatch", "ScanStocked":
                NavigationStack {
                    ScanFeedback(stage: current == "Scanning" ? .scanning : current == "ScanMiss" ? .missed
                                 : current == "ScanStocked" ? .stocked(["Bananas", "Cabbage", "Cucumbers", "Oranges"]) : .matched(2),
                                 image: UIImage(resource: current == "ScanMiss" ? .fridgePlate : .demoFridge),
                                 review: {}, retry: {})
                        .fridgeBackground()
                        .fridgeNavigationTitle(Text("Scan fridge"))
                }
            case "Loading":
                VStack(spacing: DS.sectionSpacing) {
                    KitLoading(label: "Thinking", kind: .reply)
                    KitLoading(label: "Generating recipes", kind: .generation)
                    KitLoading(label: "Updating shared kitchen")
                }
            default: Text(current)
            }
        }
    }

    // Sample full 2.8 second loops, including swaps in the same mounted picker.
    private func captureMotion(in folder: URL) async throws {
        let clock = ContinuousClock()
        // The default cooking fixture uses the whisk. Combine the two checks
        // to select Confident and hold it through the reaction and two tosses.
        let chef = ProcessInfo.processInfo.arguments.contains("-reactionCheck")
        let scenes = chef ? ["cooking"] : ["welcome", "age", "track", "gender", "portions", "food", "cooking", "done", "Motion"]
        for name in scenes {
            current = name
            try await Task.sleep(for: .milliseconds(450))
            guard let window = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene })
                .first(where: { $0.activationState == .foregroundActive })?.keyWindow else {
                throw CocoaError(.fileNoSuchFile)
            }
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            let renderer = UIGraphicsImageRenderer(bounds: window.bounds, format: format)
            if chef {
                NotificationCenter.default.post(name: InteractionCheck.press, object: 1)
            }
            for hour in name == "Motion" ? [8, 12, 18, 22] : [0] {
                motionHour = hour
                let start = clock.now
                for frame in 0..<(chef ? 80 : 40) {
                    try await clock.sleep(until: start.advanced(by: .milliseconds(85 * frame)))
                    let image = renderer.image { _ in
                        window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
                    }
                    let file = "\(chef ? "Chef" : name)-\(hour)-\(String(format: "%02d", frame)).png"
                    try image.pngData()?.write(to: folder.appending(path: file))
                }
            }
        }
    }

    private func captureTransitions(in folder: URL) async throws {
        current = "Inventory"
        try await Task.sleep(for: .milliseconds(700))
        guard let window = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene })
            .first(where: { $0.activationState == .foregroundActive })?.keyWindow else {
            throw CocoaError(.fileNoSuchFile)
        }
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let renderer = UIGraphicsImageRenderer(bounds: window.bounds, format: format)
        func capture(_ name: String) throws {
            let image = renderer.image { _ in
                window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
            }
            try image.pngData()?.write(to: folder.appending(path: name + ".png"))
        }
        func searchBar(in view: UIView) -> UISearchBar? {
            if let bar = view as? UISearchBar { return bar }
            for child in view.subviews {
                if let bar = searchBar(in: child) { return bar }
            }
            return nil
        }
        guard let bar = searchBar(in: window) else { throw CocoaError(.fileNoSuchFile) }
        var log = "sample,searchY,keyboardTargetY,focused\n"
        for i in 0..<26 {
            if i == 1 { bar.becomeFirstResponder() }
            if i == 14 { bar.resignFirstResponder() }
            try await Task.sleep(for: .milliseconds(55))
            let frame = bar.convert(bar.bounds, to: window)
            let top = keyboardTarget ?? window.bounds.maxY
            log += "\(i),\(frame.minY),\(top),\(bar.searchTextField.isFirstResponder)\n"
            try capture("Keyboard-\(i)")
        }
        try log.write(to: folder.appending(path: "Keyboard.csv"), atomically: true, encoding: .utf8)
        current = "Dashboard"
        try await Task.sleep(for: .milliseconds(400))
        showingInspector = true
        try await Task.sleep(for: .milliseconds(800))
        for (index, value) in [100, 99, 50, 10, 9, 1, 0, 9, 10, 99, 100].enumerated() {
            sliderFraction = Double(value) / 100
            try await Task.sleep(for: .milliseconds(80))
            try capture("Moving-\(index)-\(value)")
            try await Task.sleep(for: .milliseconds(350))
            try capture("Slider-\(index)-\(value)")
        }
        showingInspector = false
        try await Task.sleep(for: .milliseconds(600))
    }

    private func run() async {
        guard current == "Preparing" else { return }
        context.insert(profile)
        let dashboardOnly = ProcessInfo.processInfo.arguments.contains("-dashboardCheck")
        if !dashboardOnly && !InteractionCheck.enabled && APIClient.guestCheck != "GuestPhoto" { context.insert(item) }
        do {
            try context.save()
            KitchenStore.shared.perform(.bootstrap, in: context)
            let folder = FileManager.default.temporaryDirectory.appending(path: "ScreenCheck").appending(path: Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "local")
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            if ProcessInfo.processInfo.arguments.contains("-fruitCheck") {
                let now = Date.now
                let engine = KitchenCalculationEngine(catalog: .standard)
                let rows = ["Bananas", "Strawberries", "Green grapes", "Dried bananas"].map { name in
                    let food = AssistantFood(name: name, category: "Produce", quantity: 1, unit: nil, expiry: nil)
                    var batch = InventoryBatch.make(id: name, food: food, label: nil, previous: nil, now: now)
                    let hours = [InventoryBatch.Zone.fridge, .pantry].map { zone in
                        batch.zone = zone
                        let remaining = engine.life(batch, now: now, calendar: .current).remainingHours
                        return remaining.map { String(Int($0)) } ?? "unknown"
                    }
                    return ([name] + hours).joined(separator: ",")
                }
                try rows.joined(separator: "\n").write(to: folder.appending(path: "Fruit.csv"), atomically: true, encoding: .utf8)
                current = "Fruit check complete"
                return
            }
            if ProcessInfo.processInfo.arguments.contains("-shelfLifeCheck") {
                // Offline: installs the cached or bundled FoodKeeper table, never the network refresh.
                ShelfLifeStore.shared.load()
                let now = Date.now
                let engine = KitchenCalculationEngine(catalog: .standard)
                let names = ["White eggs", "Brown eggs", "Egg whites", "Red peppers", "Green beans", "White fish", "Fish", "Salmon"]
                let rows = ["name,row,fridgeHours"] + names.map { name in
                    let food = AssistantFood(name: name, category: nil, quantity: 1, unit: nil, expiry: nil)
                    var batch = InventoryBatch.make(id: name, food: food, label: nil, previous: nil, now: now)
                    batch.zone = .fridge
                    let row = ShelfLifeStore.shared.food(named: name).map { "#\($0.id) \($0.name)" } ?? "none"
                    let remaining = engine.life(batch, now: now, calendar: .current).remainingHours
                    return [name, row.replacingOccurrences(of: ",", with: ";"), remaining.map { String(Int($0)) } ?? "unknown"]
                        .joined(separator: ",")
                }
                try rows.joined(separator: "\n").write(to: folder.appending(path: "ShelfLife.csv"), atomically: true, encoding: .utf8)
                current = "Shelf life check complete"
                return
            }
            if ProcessInfo.processInfo.arguments.contains("-basketCheck") {
                profile.aiConsentVersion = AIConsent.version
                current = "Basket"
                return
            }
            if let check = APIClient.guestCheck {
                profile.aiConsentVersion = AIConsent.version
                current = check
                return
            }
            if InteractionCheck.enabled {
                current = "Interactions"
                try await InteractionCheck.run(in: folder) {
                    context.insert(item)
                    try context.save()
                    KitchenStore.shared.refresh(in: context)
                }
                return
            }
            if ProcessInfo.processInfo.arguments.contains("-chatMotionCheck") {
                current = "Chat"
                return
            }
            if ProcessInfo.processInfo.arguments.contains("-layoutCheck") {
                context.insert(sliderItem)
                try await captureTransitions(in: folder)
            }
            if ProcessInfo.processInfo.arguments.contains("-motionCheck") {
                try await captureMotion(in: folder)
                current = "Motion check complete"
                return
            }
            let tour = OnboardingView.Step.allCases.filter { $0 != .scan }.map { String(describing: $0) }
            let samples = GroceryArtwork.samples.flatMap { $0 }
            let iconChecks = ProcessInfo.processInfo.arguments.contains("-iconCheck")
                ? stride(from: 0, to: samples.count, by: 48).map { "Icons-\($0)" } : []
            let checks = ProcessInfo.processInfo.arguments.contains("-layoutCheck")
                ? ["Scanning", "ScanMiss", "ScanMatch", "ScanStocked", "Cook", "Profile", "Pulse", "Plate", "Inventory", "Sample", "Shopping"] : tour + screens
            let welcomeOnly = ProcessInfo.processInfo.arguments.contains("-welcomeCheck")
            let scanMotion = ProcessInfo.processInfo.arguments.contains("-scanMotionCheck")
            let shelvesOnly = ProcessInfo.processInfo.arguments.contains("-shelfCheck")
            if shelvesOnly {
                let calendar = Calendar.current
                let today = calendar.startOfDay(for: .now)
                let now = today.addingTimeInterval(3600)
                let labels = [-2, -1, 0, 1, 4].compactMap { offset in
                    calendar.date(byAdding: .day, value: offset, to: today).map {
                        ExpiryText.relative($0, estimated: true, now: now)
                    }
                } + [ExpiryText.relative(now.addingTimeInterval(3600), estimated: true, now: now)]
                try labels.joined(separator: "\n").write(to: folder.appending(path: "Countdown.txt"), atomically: true, encoding: .utf8)
                let yogurt = FridgeItem(id: UUID().uuidString, name: "Greek yogurt with honey", quantity: 500, unit: "g")
                let berries = FridgeItem(id: UUID().uuidString, name: "Strawberries", category: "Produce",
                                        quantity: 250, unit: "g", expiresAt: Date.now.addingTimeInterval(-86400))
                let vegetable = FridgeItem(id: UUID().uuidString, name: "Cauliflower", category: "Produce", quantity: 1, unit: "pcs")
                let milk = FridgeItem(id: UUID().uuidString, name: "Milk", quantity: 1, unit: "L")
                for sample in [yogurt, berries, vegetable, milk] { context.insert(sample) }
                shelfSamples = [berries, vegetable, item, milk, yogurt]
                try context.save()
                KitchenStore.shared.perform(.reserve(yogurt), in: context)
            }
            let produceOnly = ProcessInfo.processInfo.arguments.contains("-produceCheck")
            if produceOnly {
                let result = try ProduceCheckDiagnostic.run(in: context, profile: profile)
                produceItem = result.item
                produceEdits = result.edits
                try result.log.write(to: folder.appending(path: "Produce.txt"), atomically: true, encoding: .utf8)
            }
            let sequence = produceOnly ? ["Shelves", "ProduceDetail", "ProducePulse", "ProduceReview"] : shelvesOnly ? ["Shelves", "LargeShelves", "ShelfNames", "ShelfAmount"] : scanMotion ? ["ScanTab", "Scanning", "ScanMiss", "ScanMatch", "Diary", "Saved", "Store"] :
                welcomeOnly ? ["welcome"] : dashboardOnly ? ["EmptyDashboard", "Catch", "Dashboard", "StockedCatch", "LargeDashboard", "ListTab", "ScanTab", "MealsTab"] : checks + iconChecks
            let timing = ProcessInfo.processInfo.arguments.contains("-replyTimingCheck")
            let narration = ProcessInfo.processInfo.arguments.contains("-tourCheck")
            let tourPages = OnboardingView.Step.allCases.map { String(describing: $0) }
            let reactions = ProcessInfo.processInfo.arguments.contains("-reactionCheck")
            let singleLive = reactions && ProcessInfo.processInfo.arguments.contains("-singleTourCheck")
            for name in singleLive ? ["food"] : timing ? ["food"] : reactions ? ["portions", "food", "cooking", "notifications"] : narration ? tourPages : sequence {
                if dashboardOnly && name == "Dashboard" {
                    context.insert(item)
                    try context.save()
                    KitchenStore.shared.refresh(in: context)
                }
                if name.hasPrefix("Icons-"), let offset = Int(name.dropFirst(6)) {
                    iconPage = Array(samples.dropFirst(offset).prefix(48))
                    current = "Icons"
                } else {
                    current = name
                }
                let delays: [Int]
                if timing {
                    delays = [700, 1250, 850, 150, 180, 680, 1150, 1100]
                } else if narration && name != "welcome" {
                    delays = [360, 420, 1320, 1700] // thought, bend, settled reader, held pose
                } else if reactions {
                    delays = [ProcessInfo.processInfo.arguments.contains("-liveTourReplies") ? 16000 : 1900, 650, 650, 650, 650, 3300]
                } else if scanMotion && name == "Scanning" {
                    delays = [400, 650, 650, 650]
                } else if welcomeOnly {
                    delays = [260, 430, 330, 180, 420, 480, 310, 400, 890, 78, 690, 180, 920, 90, 1050, 85, 345, 400, 80, 425, 620, 65, 125, 260]
                } else if name == "welcome" {
                    delays = [3900]
                } else if name.hasSuffix("Catch") {
                    delays = [160, 45, 45, 45, 45, 60, 350, 410, 410, 410, 880, 500]
                } else {
                    delays = [name == "Demo" ? 3000 : 850]
                }
                for (index, delay) in delays.enumerated() {
                    if reactions && (1...4).contains(index) {
                        NotificationCenter.default.post(name: InteractionCheck.press, object: index)
                    }
                    if scanMotion && name == "Scanning" && index >= 2 {
                        NotificationCenter.default.post(name: InteractionCheck.press, object: "ScanZoom")
                    }
                    if welcomeOnly, let action = [9: "Left", 10: "Right", 11: "Release", 13: "Gentle", 15: "Flick", 18: "LongDrag", 21: "Start"][index] {
                        NotificationCenter.default.post(name: InteractionCheck.press, object: action, userInfo: ["folder": folder])
                    }
                    try await Task.sleep(for: .milliseconds(delay))
                    guard let window = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene })
                        .first(where: { $0.activationState == .foregroundActive })?.keyWindow else {
                        current = "No active window"
                        return
                    }
                    let format = UIGraphicsImageRendererFormat()
                    format.scale = 1
                    let image = UIGraphicsImageRenderer(bounds: window.bounds, format: format).image { _ in
                        window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
                    }
                    try image.pngData()?.write(to: folder.appending(path: (delays.count == 1 ? name : "\(name)-\(index)") + ".png"), options: .atomic)
                }
            }
            current = "Screen check complete"
        } catch {
            current = error.localizedDescription
        }
    }
}
#endif
