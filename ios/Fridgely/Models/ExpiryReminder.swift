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

    init?(_ item: FridgeItem, hour: Int, now: Date = .now, calendar: Calendar = .current) {
        guard let expiry = item.expiresAt, expiry >= calendar.startOfDay(for: now),
              let prior = calendar.date(byAdding: .day, value: -1, to: expiry),
              let early = calendar.date(bySettingHour: hour, minute: 0, second: 0, of: prior),
              let last = calendar.date(bySettingHour: hour, minute: 0, second: 0, of: expiry) else { return nil }
        // Bind each action to the exact version shown, including across a cold launch.
        id = "\(Self.prefix)\(item.id).\(item.updatedAt.timeIntervalSinceReferenceDate.bitPattern).\(hour)"
        name = item.name
        kind = Kind(item)
        self.expiry = expiry
        fireDate = early > now ? early : last
    }

    var request: UNNotificationRequest {
        let content = UNMutableNotificationContent()
        content.title = "Fridge check-in"
        let day = Calendar.current.isDate(fireDate, inSameDayAs: expiry) ? "today" : "tomorrow"
        content.body = "\(name) expires \(day). Do you still have it?"
        content.sound = .default
        content.categoryIdentifier = kind.rawValue
        let components = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: fireDate)
        let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
        return UNNotificationRequest(identifier: id, content: content, trigger: trigger)
    }

    static func apply(_ action: Action, to item: FridgeItem, in context: ModelContext) throws {
        guard Kind(item).actions.contains(action) else { return }
        switch action {
        case .one: item.useOne(in: context)
        case .half:
            guard let amount = item.quantity else { return }
            item.quantity = amount / 2
            item.updatedAt = .now
        case .finished, .tossed: context.delete(item)
        case .still: item.updatedAt = .now
        }
        try context.save()
    }
}
