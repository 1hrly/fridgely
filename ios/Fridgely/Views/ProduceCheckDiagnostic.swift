#if IPHONE_PREVIEW
import Foundation
import SwiftData
import UserNotifications

// Only called with in-memory stock. Build notification requests without registering them.
enum ProduceCheckDiagnostic {
    static func run(in context: ModelContext, profile: UserProfile) throws
        -> (item: FridgeItem, edits: [AssistantUpdate.Edit], log: String) {
        let calendar = Calendar.current
        let morning = calendar.startOfDay(for: .now).addingTimeInterval(3600)
        let schedule = ReminderSchedule(kitchen: Kitchen(), memory: KitchenMemory(), hour: 18, now: morning)
        let date = morning.addingTimeInterval(7 * 86400).formatted(AssistantFood.dateFormat)
        let json = """
        {"message":"Review","changes":[
          {"index":-1,"item":{"name":"Tomatoes","category":"Produce","quantity":4,"expiry":"\(date)"},"produceConcern":"trapped"},
          {"index":-1,"item":{"name":"Garden greens","category":"Produce","quantity":1},"produceConcern":"moisture"},
          {"index":-1,"item":{"name":"Pears","category":"Produce","quantity":2},"produceConcern":"bruised"}
        ]}
        """
        let plan = try JSONDecoder().decode(AssistantPlan.self, from: Data(json.utf8))
        let update = try AssistantUpdate(plan, original: [], hour: profile.checkinHour, source: .scanIn)
        let store = KitchenStore.shared
        func stock() throws -> [FridgeItem] { try context.fetch(FetchDescriptor<FridgeItem>()) }
        try store.dispatch(.review(update, excluding: [update.edits[2].id]), in: context)
        let items = try stock()
        guard let tomato = items.first(where: { $0.name == "Tomatoes" }),
              let greens = items.first(where: { $0.name == "Garden greens" }),
              !items.contains(where: { $0.name == "Pears" }),
              let expiry = tomato.expiresAt, tomato.food.expiry == date, greens.effectiveExpiry == nil,
              let early = ExpiryReminder(tomato, schedule: schedule, rescue: false),
              let regular = schedule.expiryDate(name: tomato.name, expiry: expiry),
              early.fireDate < regular, calendar.isDate(early.fireDate, inSameDayAs: morning),
              let undated = ExpiryReminder(greens, schedule: schedule, rescue: false),
              undated.expiry == nil else { throw APIError.http(422) }
        let original = AssistantUpdate.Snapshot(tomato)
        let rescan = AssistantPlan(message: "Review", changes: [
            .init(index: 0, item: tomato.food, produceConcern: .crushed)
        ], checkinHour: nil)
        let repeatUpdate = try AssistantUpdate(rescan, original: [original], hour: profile.checkinHour, source: .scanIn)
        try store.dispatch(.review(repeatUpdate), in: context)
        guard tomato.batch == original.batch, tomato.produceConcern == .crushed else { throw APIError.http(409) }
        try store.dispatch(.review(repeatUpdate, undo: true), in: context)
        guard tomato.produceConcern == .trapped else { throw APIError.http(409) }
        let checked = try AssistantUpdate(checking: .init(tomato), remaining: 4, hour: profile.checkinHour, source: .calibrated)
        try store.dispatch(.review(checked), in: context)
        guard tomato.produceConcern == nil, tomato.batch == original.batch,
              ExpiryReminder(tomato, schedule: schedule, rescue: false)?.fireDate == regular else { throw APIError.http(409) }
        try store.dispatch(.review(checked, undo: true), in: context)
        try store.dispatch(.move(greens, .freezer), in: context)
        guard ExpiryReminder(greens, schedule: schedule, rescue: false) == nil else { throw APIError.http(409) }
        try store.dispatch(.move(greens, .fridge), in: context)
        return (tomato, update.edits, [early.request.content.body, undated.request.content.body,
                "PASS early, undated, skip, repeat, undo, check, freezer"].joined(separator: "\n"))
    }
}
#endif
