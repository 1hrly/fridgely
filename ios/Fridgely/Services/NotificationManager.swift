import Combine
import OSLog
import SwiftData
import UIKit
@preconcurrency import UserNotifications

@MainActor
final class NotificationManager: NSObject, ObservableObject, UNUserNotificationCenterDelegate {
    static let shared = NotificationManager()
    @Published private(set) var authorization: UNAuthorizationStatus = .notDetermined
    private let log = Logger(subsystem: "com.fridgely.app", category: "Reminders")
    private let center = UNUserNotificationCenter.current()
    private var context: ModelContext?
    private var refreshing = false
    private var needsRefresh = false

    var authorized: Bool {
        authorization == .authorized || authorization == .provisional || authorization == .ephemeral
    }

    func configure(context: ModelContext) {
        self.context = context
        center.delegate = self
        center.setNotificationCategories(Set(ExpiryReminder.Kind.allCases.map { kind in
            let actions = kind.actions.map {
                UNNotificationAction(identifier: $0.rawValue, title: $0.title, options: $0 == .tossed ? [.destructive] : [])
            }
            return UNNotificationCategory(identifier: kind.rawValue, actions: actions, intentIdentifiers: [])
        }))
        NotificationCenter.default.addObserver(self, selector: #selector(scheduleRefresh),
                                               name: ModelContext.didSave, object: context)
        NotificationCenter.default.addObserver(self, selector: #selector(scheduleRefresh),
                                               name: UIApplication.significantTimeChangeNotification, object: nil)
    }

    @discardableResult
    func requestAuthorization() async -> Bool {
        guard context != nil else { return false }
        _ = try? await center.requestAuthorization(options: [.alert, .sound])
        authorization = await center.notificationSettings().authorizationStatus
        return authorized
    }

    @objc private func scheduleRefresh(_ notification: Notification) {
        Task { await refresh() }
    }

    // Serialize reconciliations so a slow add can't put back an item that was just used.
    func refresh() async {
        guard let context else { return }
        guard !refreshing else { needsRefresh = true; return }
        refreshing = true
        repeat {
            needsRefresh = false
            authorization = await center.notificationSettings().authorizationStatus
            do {
                let profile = try context.fetch(FetchDescriptor<UserProfile>()).first
                let reminders: [ExpiryReminder]
                if let profile, profile.remindersEnabled, authorized {
                    reminders = try context.fetch(FetchDescriptor<FridgeItem>()).compactMap {
                        ExpiryReminder($0, hour: profile.checkinHour)
                    }
                } else {
                    reminders = []
                }
                await reconcile(reminders)
            } catch {
                log.error("Couldn't read groceries for reminders.")
            }
        } while needsRefresh
        refreshing = false
    }

    private func reconcile(_ reminders: [ExpiryReminder]) async {
        let pending = await center.pendingNotificationRequests().map(\.identifier)
        let delivered = await center.deliveredNotifications().map(\.request.identifier)
        let current = Set(reminders.map(\.id))
        center.removeDeliveredNotifications(withIdentifiers: delivered.filter {
            $0.hasPrefix(ExpiryReminder.prefix) && !current.contains($0)
        })

        // Leave space for unrelated requests and keep the closest dates first.
        let existing = Set(pending.filter { $0.hasPrefix(ExpiryReminder.prefix) })
        let capacity = max(0, 60 - (pending.count - existing.count))
        let upcoming = reminders.filter { $0.fireDate > .now }
            .sorted { ($0.fireDate, $0.expiry, $0.id) < ($1.fireDate, $1.expiry, $1.id) }
            .prefix(capacity)
        center.removePendingNotificationRequests(withIdentifiers: Array(existing.subtracting(upcoming.map(\.id))))
        for reminder in upcoming where !existing.contains(reminder.id) {
            do {
                try await center.add(reminder.request)
            } catch {
                log.error("Couldn't schedule an expiry check-in.")
            }
        }
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        guard let action = ExpiryReminder.Action(rawValue: response.actionIdentifier) else { return }
        await respond(action, identifier: response.notification.request.identifier)
    }

    private func respond(_ action: ExpiryReminder.Action, identifier: String) async {
        guard let context else { return }
        do {
            guard let profile = try context.fetch(FetchDescriptor<UserProfile>()).first, profile.remindersEnabled,
                  let item = try context.fetch(FetchDescriptor<FridgeItem>()).first(where: {
                      ExpiryReminder($0, hour: profile.checkinHour)?.id == identifier
                  }) else { return }
            try context.save()
            do {
                try ExpiryReminder.apply(action, to: item, in: context)
            } catch {
                context.rollback()
                throw error
            }
            await refresh()
        } catch {
            log.error("Couldn't save an expiry response.")
        }
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }
}
