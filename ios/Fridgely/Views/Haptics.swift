import UIKit

@MainActor
enum Haptics {
    static let preferenceKey = "fridgely.haptics"

    private static let selection = UISelectionFeedbackGenerator()
    private static let light = UIImpactFeedbackGenerator(style: .light)
    private static let firm = UIImpactFeedbackGenerator(style: .medium)
    private static let notification = UINotificationFeedbackGenerator()

    private static var enabled: Bool {
        UserDefaults.standard.object(forKey: preferenceKey) as? Bool ?? true
    }

    static func tick() {
        guard enabled else { return }
        selection.selectionChanged()
        selection.prepare()
    }

    static func tap() {
        guard enabled else { return }
        light.impactOccurred()
    }

    static func confirm() {
        guard enabled else { return }
        firm.impactOccurred()
    }

    static func notify(_ result: UINotificationFeedbackGenerator.FeedbackType) {
        guard enabled else { return }
        notification.notificationOccurred(result)
    }
}
