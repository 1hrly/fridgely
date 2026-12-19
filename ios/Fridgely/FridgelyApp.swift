import SwiftData
import SwiftUI

@main
struct FridgelyApp: App {
    @Environment(\.scenePhase) private var scenePhase
    private let container: ModelContainer?

    init() {
        let process = ProcessInfo.processInfo
        let isUITesting = process.arguments.contains("-uiTesting")
        // Adding a widget App Group must not redirect an existing private SwiftData store.
        let config = ModelConfiguration(isStoredInMemoryOnly: isUITesting, groupContainer: .none)
        container = try? ModelContainer(for: FridgeItem.self, UserProfile.self, MealEntry.self, configurations: config)
        guard let container else { return }
        let context = container.mainContext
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
        if !isUITesting, process.environment["XCODE_RUNNING_FOR_PREVIEWS"] != "1" {
            NotificationManager.shared.configure(context: context)
            CookActivity.closeOrphans()
        }
    }

    var body: some Scene {
        WindowGroup {
            if let container {
                RootView().modelContainer(container)
            } else {
                ContentUnavailableView {
                    Label("Couldn't open your fridge", fridgeIcon: .iconAlert, size: 40)
                        .fridgeHeading(FridgeType.heading)
                } description: {
                    Text("Close Fridgely and try again.")
                }
                .fridgeBackground(hour: Calendar.current.component(.hour, from: .now))
            }
        }
        .onChange(of: scenePhase, initial: true) { _, phase in
            if phase == .active {
                Task { await NotificationManager.shared.refresh() }
            }
        }
    }
}
