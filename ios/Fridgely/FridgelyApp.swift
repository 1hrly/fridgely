import SwiftData
import SwiftUI

@main
struct FridgelyApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    private let isUITesting = ProcessInfo.processInfo.arguments.contains("-uiTesting")

    var body: some Scene {
        WindowGroup {
            RootView()
        }
        .modelContainer(for: [FridgeItem.self, UserProfile.self], inMemory: isUITesting) { result in
            #if DEBUG
            if isUITesting, ProcessInfo.processInfo.arguments.contains("-testProfile"),
               case .success(let container) = result {
                container.mainContext.insert(UserProfile(name: "Taylor", age: 30, gender: .undisclosed, checkinHour: 18))
            }
            #endif
            #if DEBUG && targetEnvironment(simulator)
            guard !isUITesting, case .success(let container) = result else { return }
            let context = container.mainContext
            if (try? context.fetchCount(FetchDescriptor<UserProfile>())) == 0 {
                context.insert(UserProfile(name: "Rahul", age: 25, gender: .undisclosed, checkinHour: 18))
            }
            #endif
        }
    }
}

final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        NotificationManager.shared.configure()
        return true
    }

    func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        NotificationManager.shared.didRegister(deviceToken: deviceToken)
    }
}
