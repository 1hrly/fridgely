import Foundation
import SwiftData

struct AssistantUpdate {
    struct Snapshot {
        let id: String
        let food: AssistantFood
        let expiresAt: Date?

        init(_ item: FridgeItem) {
            id = item.id
            food = item.food
            expiresAt = item.expiresAt
        }

        init(food: AssistantFood, replacing previous: Snapshot?) throws {
            self.food = food
            id = previous?.id ?? UUID().uuidString
            if food.expiry == previous?.food.expiry {
                expiresAt = previous?.expiresAt
            } else if let expiry = food.expiry {
                let date = try AssistantFood.dateFormat.parse(expiry)
                expiresAt = Calendar.current.dateInterval(of: .day, for: date)?.end.addingTimeInterval(-1)
            } else {
                expiresAt = nil
            }
        }
    }

    struct Edit: Identifiable {
        let id: String
        let before: Snapshot?
        let after: Snapshot?
    }

    let edits: [Edit]
    let oldHour: Int
    let newHour: Int

    init(_ plan: AssistantPlan, original: [Snapshot], hour: Int) throws {
        oldHour = hour
        newHour = plan.checkinHour ?? hour
        guard (0..<24).contains(newHour) else { throw APIError.http(422) }
        edits = try plan.changes.map { change in
            guard change.index == -1 || original.indices.contains(change.index) else { throw APIError.http(422) }
            let before = change.index == -1 ? nil : original[change.index]
            let after = try change.item.map { try Snapshot(food: $0, replacing: before) }
            guard let id = before?.id ?? after?.id else { throw APIError.http(422) }
            return Edit(id: id, before: before, after: after)
        }
    }

    var needsReview: Bool { oldHour != newHour || edits.contains { $0.after == nil } }
    var isEmpty: Bool { edits.isEmpty && oldHour == newHour }

    // Resolve snapshot indices to stable SwiftData IDs before a re-sort or an undo.
    func save(in context: ModelContext, profile: UserProfile, excluding skipped: Set<String>, undo: Bool) throws {
        let current = try context.fetch(FetchDescriptor<FridgeItem>())
        let selected = edits.filter { !skipped.contains($0.id) }
        if oldHour != newHour && profile.checkinHour != (undo ? newHour : oldHour) { throw APIError.http(422) }
        for edit in selected {
            let item = current.first { $0.id == edit.id }
            let expected = undo ? edit.after : edit.before
            guard item?.food == expected?.food, item?.expiresAt == expected?.expiresAt else { throw APIError.http(422) }
        }
        try context.save()
        do {
            for edit in selected {
                let existing = current.first { $0.id == edit.id }
                if let next = undo ? edit.before : edit.after {
                    let item = existing ?? FridgeItem(id: edit.id, name: next.food.name)
                    item.name = next.food.name
                    item.category = next.food.category
                    item.quantity = next.food.quantity
                    item.unit = next.food.unit
                    item.expiresAt = next.expiresAt
                    item.updatedAt = .now
                    if existing == nil { context.insert(item) }
                } else if let existing {
                    context.delete(existing)
                }
            }
            if oldHour != newHour { profile.checkinHour = undo ? oldHour : newHour }
            try context.save()
        } catch {
            context.rollback()
            throw error
        }
    }
}
