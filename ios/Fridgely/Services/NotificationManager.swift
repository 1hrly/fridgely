import UIKit
import UserNotifications

final class NotificationManager: NSObject, UNUserNotificationCenterDelegate {
    static let shared = NotificationManager()
    static let categoryID = "EXPIRY_CHECKIN"

    func configure() {
        let center = UNUserNotificationCenter.current()
        center.delegate = self
        let actions = ItemAction.allCases.map {
            UNNotificationAction(identifier: $0.rawValue, title: $0.title, options: $0 == .tossed ? [.destructive] : [])
        }
        center.setNotificationCategories([
            UNNotificationCategory(identifier: Self.categoryID, actions: actions, intentIdentifiers: [])
        ])
    }

    @discardableResult
    func requestAuthorization() async -> Bool {
        guard (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])) == true else { return false }
        UIApplication.shared.registerForRemoteNotifications()
        return true
    }

    func didRegister(deviceToken: Data) {
        let token = deviceToken.map { String(format: "%02x", $0) }.joined()
        Task { try? await APIClient.shared.registerDevice(apnsToken: token) }
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        guard let action = ItemAction(rawValue: response.actionIdentifier),
              let itemID = response.notification.request.content.userInfo["item_id"] as? String
        else { return }
        try? await APIClient.shared.reply(itemID: itemID, action: action)
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }
}

extension ItemAction {
    var title: String {
        switch self {
        case .used: "Used"
        case .still: "Still have it"
        case .tossed: "Tossed"
        }
    }
}
