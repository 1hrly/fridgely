import Sentry
import SwiftData
import SwiftUI

@main
struct FridgelyApp: App {
    @Environment(\.scenePhase) private var scenePhase
    private let container: ModelContainer?

    init() {
        let process = ProcessInfo.processInfo
        let isUITesting = process.arguments.contains("-uiTesting")
        #if IPHONE_PREVIEW
        let verifyMonitoring = isUITesting && process.arguments.contains("-sentryCheck")
        #else
        let verifyMonitoring = false
        #endif
        if (!isUITesting || verifyMonitoring),
           let dsn = Bundle.main.object(forInfoDictionaryKey: "SentryDSN") as? String,
           dsn.hasPrefix("https://") {
            SentrySDK.start { options in
                options.dsn = dsn
                options.sendDefaultPii = false
                options.enableAutoBreadcrumbTracking = false
                options.enableNetworkTracking = false
                options.maxBreadcrumbs = 0
                #if IPHONE_PREVIEW
                options.environment = "preview"
                options.tracesSampleRate = 1
                #elseif DEBUG
                options.environment = "development"
                options.tracesSampleRate = 1
                #else
                options.environment = "production"
                options.tracesSampleRate = 0.1
                #endif
            }
            SentrySDK.logger.info("Fridgely started")
            #if IPHONE_PREVIEW
            if verifyMonitoring {
                let trace = SentrySDK.startTransaction(name: "Preview verification", operation: "app.check")
                SentrySDK.capture(error: NSError(domain: "Fridgely", code: 1, userInfo: [
                    NSLocalizedDescriptionKey: "Sentry test error iOS \(Int(Date().timeIntervalSince1970))"
                ]))
                trace.finish()
            }
            #endif
        }
        // Adding a widget App Group must not redirect an existing private SwiftData store.
        var config = ModelConfiguration(isStoredInMemoryOnly: isUITesting, groupContainer: .none)
        #if IPHONE_PREVIEW
        if isUITesting && process.arguments.contains("-archiveCheck") {
            let url = FileManager.default.temporaryDirectory.appending(path: "ChatTest.store")
            config = ModelConfiguration(url: url, cloudKitDatabase: .none)
        }
        #endif
        if !isUITesting { HealthReporter.shared.start() }
        container = try? ModelContainer(for: FridgeItem.self, UserProfile.self, MealEntry.self, LedgerRecord.self, configurations: config)
        guard let container else { return }
        let context = container.mainContext
        #if IPHONE_PREVIEW
        if isUITesting && process.arguments.contains("-archiveCheck") {
            if process.arguments.contains("-seedChats") {
                let user = UserProfile(name: "Taylor", age: 30, gender: .undisclosed, checkinHour: 18)
                user.aiConsentVersion = AIConsent.version
                for prior in (try? context.fetch(FetchDescriptor<UserProfile>())) ?? [] { context.delete(prior) }
                context.insert(user)
                try? context.save()
            }
            return
        }
        #endif
        #if DEBUG
        if isUITesting, process.arguments.contains("-testProfile") {
            context.insert(UserProfile(name: "Taylor", age: 30, gender: .undisclosed, checkinHour: 18))
        }
        #endif
        #if DEBUG && targetEnvironment(simulator)
        if !isUITesting, (try? context.fetchCount(FetchDescriptor<UserProfile>())) == 0 {
            context.insert(UserProfile(name: "Rahul", age: 25, gender: .undisclosed, checkinHour: 18))
        }
        #endif
        // A lock-screen action can launch the app without ever creating a window.
        if (try? context.fetchCount(FetchDescriptor<UserProfile>())) ?? 0 > 0 {
            KitchenStore.shared.perform(.bootstrap, in: context)
        } else {
            // The welcome screen plays the opening before the soundtrack loop starts.
            AppMusic.shared.expectOpening()
        }
        if !isUITesting, process.environment["XCODE_RUNNING_FOR_PREVIEWS"] != "1" {
            ShelfLifeStore.shared.load()
            #if IPHONE_PREVIEW
            // Remove credentials from builds that previously required Mac pairing.
            if KeychainStore.get("tester_pairing") != nil {
                KeychainStore.set(nil, for: "tester_pairing")
                KeychainStore.set(nil, for: APIClient.assistantKey)
            }
            #endif
            NotificationManager.shared.configure(context: context)
            CookActivity.closeOrphans()
        }
    }

    var body: some Scene {
        WindowGroup {
            if let container {
                #if IPHONE_PREVIEW
                if ProcessInfo.processInfo.arguments.contains("-uiTesting") &&
                    ProcessInfo.processInfo.arguments.contains("-archiveCheck"),
                    let user = try? container.mainContext.fetch(FetchDescriptor<UserProfile>()).first {
                    AssistantView(profile: user, mode: .ask, archiveCheck: true).modelContainer(container)
                } else if ProcessInfo.processInfo.arguments.contains("-uiTesting") &&
                    ProcessInfo.processInfo.arguments.contains("-liveMistralCheck") {
                    LiveMistralCheck().modelContainer(container)
                } else if ProcessInfo.processInfo.arguments.contains("-uiTesting") &&
                    ProcessInfo.processInfo.arguments.contains("-screenCheck") {
                    PreviewScreenCheck().modelContainer(container)
                } else {
                    RootView().modelContainer(container)
                }
                #else
                RootView().modelContainer(container)
                #endif
            } else {
                KitEmptyMessage(title: "Couldn't open your fridge", detail: "Close Fridgely and try again.", mascot: .fridgeRepair)
                    .frame(maxHeight: .infinity)
                    .fridgeBackground(hour: Calendar.current.component(.hour, from: .now))
            }
        }
        .onChange(of: scenePhase, initial: true) { _, phase in
            AppMusic.shared.setActive(phase == .active)
            if phase == .active {
                if let container { KitchenStore.shared.refresh(in: container.mainContext) }
                Task { await NotificationManager.shared.refresh() }
                // Public reference data only; no personal data or AI consent involved.
                if !ProcessInfo.processInfo.arguments.contains("-uiTesting") {
                    Task { await HealthReporter.shared.appOpened() }
                    Task {
                        guard await ShelfLifeStore.shared.refresh(), let container else { return }
                        KitchenStore.shared.refresh(in: container.mainContext)
                        await NotificationManager.shared.refresh()
                    }
                }
            }
        }
    }
}
