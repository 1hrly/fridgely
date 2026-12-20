import Combine
import OSLog
import SwiftData
import UIKit
@preconcurrency import UserNotifications

@MainActor
final class NotificationManager: NSObject, ObservableObject, UNUserNotificationCenterDelegate {
    static let shared = NotificationManager()
    @Published private(set) var authorization: UNAuthorizationStatus = .notDetermined
    @Published var openRecipes = false
    @Published var widgetChange: AssistantUpdate?
    private nonisolated static let recipeID = "fridgely.meal"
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
        if notification.name == UIApplication.significantTimeChangeNotification, let context {
            KitchenStore.shared.refresh(in: context)
        }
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
                let items = try context.fetch(FetchDescriptor<FridgeItem>())
                #if !IPHONE_PREVIEW
                publishShelf(items, profile: profile)
                #endif
                let reminders: [ExpiryReminder]
                var idea: UNNotificationRequest?
                if let profile, profile.remindersEnabled, authorized {
                    let memory = profile.memory
                    let schedule = ReminderSchedule(kitchen: profile.kitchen, memory: memory, hour: profile.checkinHour)
                    let rescue = Set(KitchenStore.shared.snapshot.rescueIds)
                    reminders = items.compactMap { ExpiryReminder($0, schedule: schedule, rescue: rescue.contains($0.id)) }
                    idea = recipeIdea(items, schedule: schedule, memory: memory)
                } else {
                    reminders = []
                }
                await reconcile(reminders, idea: idea)
            } catch {
                log.error("Couldn't read groceries for reminders.")
            }
        } while needsRefresh
        refreshing = false
    }

    private func publishShelf(_ items: [FridgeItem], profile: UserProfile?) {
        guard let profile else {
            FridgeSnapshot.current = nil
            widgetChange = nil
            return
        }
        let kitchen = profile.kitchen
        let snapshot = KitchenStore.shared.snapshot
        let byId = Dictionary(uniqueKeysWithValues: items.map { ($0.id, $0) })
        let eligible = snapshot.expiryQueue.compactMap { byId[$0] }.filter { $0.available && kitchen.permits($0.name) }
        guard let first = eligible.first else { FridgeSnapshot.current = nil; return }
        let stock = eligible.map(\.food)
        let memory = profile.memory
        let brief = RecipeBrief(kitchen: kitchen, memory: memory, stock: stock, mood: nil, energy: .automatic, weather: nil)
        let saved = snapshot.recipes.compactMap { match in
            memory.bookmarks.first { $0.key == match.id && match.maxServings >= kitchen.people && kitchen.permits($0) }
        }
        let ideas = (saved + OfflineRecipes.ideas(stock: stock, brief: brief).filter(kitchen.permits)).prefix(8).map(\.title)
        // Keep an evening snapshot useful the next morning, but never display a
        // dinner after the earliest eligible ingredient's printed day.
        let week = Calendar.current.date(byAdding: .day, value: 7, to: Calendar.current.startOfDay(for: .now)) ?? .now
        let until = min(week, first.effectiveExpiry ?? week)
        FridgeSnapshot.current = FridgeSnapshot(name: first.name, amount: first.food.amount, revision: ExpiryReminder.revision(first),
                                               expiry: first.effectiveExpiry, ideas: ideas, validUntil: until)
    }

    func finishGrocery(_ revision: String) async throws {
        guard let context else { return }
        guard let shown = FridgeSnapshot.current, shown.revision == revision, shown.validUntil > .now,
              let profile = try context.fetch(FetchDescriptor<UserProfile>()).first,
              let item = try context.fetch(FetchDescriptor<FridgeItem>()).first(where: {
                  $0.available && ExpiryReminder.revision($0) == revision
              }) else { await refresh(); return }
        let batch = try AssistantUpdate(checking: .init(item), remaining: 0, hour: profile.checkinHour)
        try KitchenStore.shared.dispatch(.review(batch), in: context)
        widgetChange = batch
        await refresh()
    }

    private func recipeIdea(_ items: [FridgeItem], schedule: ReminderSchedule, memory: KitchenMemory) -> UNNotificationRequest? {
        guard schedule.kitchen.recipeAlerts, let date = schedule.nextRecipeDate else { return nil }
        let eligible = items.filter {
            $0.frozenAt == nil && $0.claimedBy == nil && ($0.reservedUntil ?? .distantPast) <= date &&
                ($0.effectiveExpiry ?? .distantFuture) > date && schedule.kitchen.permits($0.name)
        }.sorted { ($0.effectiveExpiry ?? .distantFuture) < ($1.effectiveExpiry ?? .distantFuture) }
        guard let first = eligible.first else { return nil }
        let content = UNMutableNotificationContent()
        content.title = "What's cooking?"
        let stock = eligible.map(\.food)
        let brief = RecipeBrief(kitchen: schedule.kitchen, memory: memory, stock: stock, mood: nil,
                                energy: .automatic, weather: nil, now: date)
        let favorites = memory.bookmarks + memory.events.reversed().filter { $0.kind == .cooked }.compactMap(\.recipe)
        let ideas = favorites + OfflineRecipes.ideas(stock: stock, brief: brief)
        let fits = ideas.filter(schedule.kitchen.permits)
        let matches = KitchenCalculationEngine(catalog: .standard).calculate(
            batches: eligible.map(\.batch), events: [], recipes: fits.map(\.spec),
            targets: UserTargets(servings: schedule.kitchen.people), now: date, calendar: schedule.calendar
        ).recipes
        let idea = matches.first(where: { $0.maxServings >= schedule.kitchen.people }).flatMap { match in
            fits.first { $0.key == match.id }
        }
        if let idea {
            content.body = "How about \(idea.title) today? Tap for ideas from your fridge."
        } else {
            content.body = "Start with \(first.name). Tap for meal ideas for \(schedule.kitchen.people)."
        }
        content.sound = .default
        let components = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
        return UNNotificationRequest(identifier: Self.recipeID, content: content, trigger: trigger)
    }

    private func reconcile(_ reminders: [ExpiryReminder], idea: UNNotificationRequest?) async {
        let pending = await center.pendingNotificationRequests().map(\.identifier)
        let delivered = await center.deliveredNotifications().map(\.request.identifier)
        let current = Set(reminders.map(\.id))
        center.removeDeliveredNotifications(withIdentifiers: delivered.filter {
            $0.hasPrefix(ExpiryReminder.prefix) && !current.contains($0)
        })

        // Leave space for unrelated requests and keep the closest dates first.
        let existing = Set(pending.filter { $0.hasPrefix(ExpiryReminder.prefix) })
        let unrelated = pending.filter { !$0.hasPrefix(ExpiryReminder.prefix) && $0 != Self.recipeID }.count
        let capacity = max(0, 60 - unrelated)
        let upcoming = reminders.filter { $0.fireDate > .now }
            .sorted { ($0.fireDate, $0.expiry ?? .distantFuture, $0.id) < ($1.fireDate, $1.expiry ?? .distantFuture, $1.id) }
            .prefix(capacity)
        center.removePendingNotificationRequests(withIdentifiers: Array(existing.subtracting(upcoming.map(\.id))))
        if let idea, capacity > upcoming.count {
            do { try await center.add(idea) } catch { log.error("Couldn't schedule a meal idea.") }
        } else {
            center.removePendingNotificationRequests(withIdentifiers: [Self.recipeID])
            center.removeDeliveredNotifications(withIdentifiers: [Self.recipeID])
        }
        for reminder in upcoming where !existing.contains(reminder.id) {
            do {
                try await center.add(reminder.request)
            } catch {
                log.error("Couldn't schedule an expiry check-in.")
            }
        }
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        if response.notification.request.identifier == Self.recipeID,
           response.actionIdentifier == UNNotificationDefaultActionIdentifier {
            await MainActor.run { openRecipes = true }
            return
        }
        guard let action = ExpiryReminder.Action(rawValue: response.actionIdentifier) else { return }
        await respond(action, identifier: response.notification.request.identifier)
    }

    private func respond(_ action: ExpiryReminder.Action, identifier: String) async {
        guard let context else { return }
        do {
            try await Household.shared.checkClaimsForBackgroundAction()
            guard let profile = try context.fetch(FetchDescriptor<UserProfile>()).first, profile.remindersEnabled,
                  let item = try context.fetch(FetchDescriptor<FridgeItem>()).first(where: {
                      $0.claimedBy == nil && $0.frozenAt == nil && identifier.hasPrefix(ExpiryReminder.revision($0)) &&
                          ($0.effectiveExpiry ?? ($0.produceConcern == nil ? .distantPast : .distantFuture)) > .now
                  }) else { return }
            try ExpiryReminder.apply(action, to: item, in: context)
            await refresh()
        } catch {
            log.error("Couldn't save an expiry response.")
        }
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }
}
