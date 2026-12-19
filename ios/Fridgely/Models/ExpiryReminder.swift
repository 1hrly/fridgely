import Foundation
import SwiftData
import UserNotifications

struct ExpiryReminder {
    nonisolated enum Action: String {
        case half, one, finished, still, tossed

        var title: String {
            switch self {
            case .half: "Used half"
            case .one: "Used one"
            case .finished: "Finished"
            case .still: "Still there"
            case .tossed: "Tossed"
            }
        }
    }

    enum Kind: String, CaseIterable {
        case single = "EXPIRY_SINGLE"
        case divisible = "EXPIRY_HALF"
        case count = "EXPIRY_COUNT"

        var actions: [Action] {
            switch self {
            case .single: [.finished, .still, .tossed]
            case .divisible: [.half, .finished, .still, .tossed]
            case .count: [.one, .finished, .still, .tossed]
            }
        }

        init(_ item: FridgeItem) {
            let measured = ["g", "kg", "ml", "l", "oz", "lb"].contains(item.unit?.lowercased() ?? "")
            if item.stockCount.isMultiple(of: 2) || (measured && (item.quantity ?? 0) > 0) {
                self = .divisible
            } else {
                self = item.stockCount > 1 ? .count : .single
            }
        }
    }

    static let prefix = "fridgely.expiry."
    let id: String
    let name: String
    let kind: Kind
    let expiry: Date
    let fireDate: Date
    let mode: FreshnessMode

    static func revision(_ item: FridgeItem) -> String {
        "\(prefix)\(item.id).\(item.updatedAt.timeIntervalSinceReferenceDate.bitPattern)."
    }

    init?(_ item: FridgeItem, schedule: ReminderSchedule) {
        guard item.frozenAt == nil, let expiry = item.expiresAt,
              let date = schedule.expiryDate(name: item.name, expiry: expiry) else { return nil }
        // Bind each action to the exact version shown, including across a cold launch.
        mode = schedule.kitchen.freshness
        id = "\(Self.revision(item))\(date.timeIntervalSinceReferenceDate).\(mode.rawValue)"
        name = item.name
        kind = Kind(item)
        self.expiry = expiry
        fireDate = date
    }

    var request: UNNotificationRequest {
        let content = UNMutableNotificationContent()
        content.title = "Fridge check-in"
        let days = Calendar.current.dateComponents([.day], from: Calendar.current.startOfDay(for: fireDate),
                                                   to: Calendar.current.startOfDay(for: expiry)).day ?? 0
        let day = days == 0 ? "today" : days == 1 ? "tomorrow" : "in \(days) days"
        let note = mode == .practical ? "Check for spoilage and follow the use-by date." : "Do you still have it?"
        content.body = "\(name) expires \(day). \(note)"
        content.sound = .default
        content.categoryIdentifier = kind.rawValue
        let components = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: fireDate)
        let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
        return UNNotificationRequest(identifier: id, content: content, trigger: trigger)
    }

    static func apply(_ action: Action, to item: FridgeItem, in context: ModelContext) throws {
        guard Kind(item).actions.contains(action) else { return }
        item.checkedAt = .now
        switch action {
        case .one: item.useOne(in: context)
        case .half:
            guard let amount = item.quantity else { return }
            UserProfile.record(.use, food: item.food, amount: amount / 2, in: context)
            item.quantity = amount / 2
            item.updatedAt = .now
        case .finished:
            UserProfile.record(.use, food: item.food, in: context)
            context.delete(item)
        case .tossed: item.toss(in: context)
        case .still:
            UserProfile.record(.checkin, food: item.food, in: context)
            item.updatedAt = .now
        }
        try context.save()
    }
}
