import Foundation
import SwiftData

struct AssistantUpdate {
    struct Snapshot {
        let id: String
        let food: AssistantFood
        let expiresAt: Date?
        var shelf: ShelfState

        init(_ item: FridgeItem) {
            id = item.id
            food = item.food
            expiresAt = item.expiresAt
            shelf = item.shelf
        }

        init(food: AssistantFood, replacing previous: Snapshot?) throws {
            self.food = food
            id = previous?.id ?? UUID().uuidString
            shelf = previous?.shelf ?? ShelfState()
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
        let activity: [StockActivity]
        let bounds: ScanBounds?
    }

    private let batch = UUID()
    private var recipe: RecipeSuggestion?
    private var plate: PlateEstimate?
    private var thumbnail: Data?
    let edits: [Edit]
    let oldHour: Int
    let newHour: Int
    private let wasSmart: Bool

    init(_ plan: AssistantPlan, original: [Snapshot], hour: Int, smartTiming: Bool = false, check: Date? = nil) throws {
        oldHour = hour
        wasSmart = smartTiming
        newHour = plan.checkinHour ?? hour
        guard (0..<24).contains(newHour) else { throw APIError.http(422) }
        edits = try plan.changes.map { change in
            guard change.index == -1 || original.indices.contains(change.index) else { throw APIError.http(422) }
            let before = change.index == -1 ? nil : original[change.index]
            var after = try change.item.map { try Snapshot(food: $0, replacing: before) }
            if let check { after?.shelf.checkedAt = check }
            guard let id = before?.id ?? after?.id else { throw APIError.http(422) }
            return Edit(id: id, before: before, after: after, activity: change.activity ?? [], bounds: change.bounds)
        }
    }

    // A Pulse reply and a shelf adjustment share the same stale checks, transaction and undo.
    init(checking snapshot: Snapshot, remaining: Double, hour: Int) throws {
        let food = snapshot.food
        let old = food.quantity ?? 1
        guard remaining >= 0, remaining <= old,
              !AssistantFood.isCount(food.unit) || old.rounded() != old || remaining.rounded() == remaining
        else { throw APIError.http(422) }
        let amount = remaining == old ? food.quantity : remaining
        let next = remaining == 0 ? nil : AssistantFood(name: food.name, category: food.category, quantity: amount,
                                                       unit: food.unit, expiry: food.expiry)
        let activity = remaining < old ? [StockActivity(kind: .use, quantity: old - remaining)] : []
        let change = AssistantPlan.Change(index: 0, item: next, activity: activity)
        try self.init(AssistantPlan(message: food.name, changes: [change], checkinHour: nil),
                      original: [snapshot], hour: hour, check: .now)
    }

    // Recipes describe amounts to use, never replacement groceries or new totals.
    init(recipe: RecipeSuggestion, original: [Snapshot], hour: Int) throws {
        guard !recipe.ingredients.isEmpty, !recipe.steps.isEmpty else { throw APIError.http(422) }
        let changes = try Self.deductions(recipe.ingredients, from: original)
        try self.init(AssistantPlan(message: recipe.title, changes: changes, checkinHour: nil), original: original, hour: hour)
        self.recipe = recipe
    }

    init(plate: PlateEstimate, thumbnail: Data?, original: [Snapshot], hour: Int) throws {
        let changes = try Self.deductions(plate.ingredients, from: original)
        try self.init(AssistantPlan(message: plate.title, changes: changes, checkinHour: nil), original: original, hour: hour)
        self.plate = plate
        self.thumbnail = thumbnail
    }

    private static func deductions(_ ingredients: [RecipeSuggestion.Ingredient], from original: [Snapshot]) throws -> [AssistantPlan.Change] {
        var seen = Set<Int>()
        return try ingredients.map { ingredient -> AssistantPlan.Change in
            let index = ingredient.index
            guard original.indices.contains(index), seen.insert(index).inserted else { throw APIError.http(422) }
            let food = original[index].food
            let available = food.quantity ?? 1
            let used = ingredient.quantity
            guard ingredient.name == food.name, ingredient.unit == (food.unit ?? ""),
                  used > 0, used <= available,
                  !AssistantFood.isCount(food.unit) || available.rounded() != available || used.rounded() == used
            else { throw APIError.http(422) }
            let remaining = NSDecimalNumber(decimal: Decimal(available) - Decimal(used)).doubleValue
            let after = remaining > 0 ? AssistantFood(name: food.name, category: food.category, quantity: remaining,
                                                       unit: food.unit, expiry: food.expiry) : nil
            return AssistantPlan.Change(index: index, item: after, activity: [StockActivity(kind: .use, quantity: used)])
        }
    }

    var needsReview: Bool { oldHour != newHour || edits.contains { $0.after == nil } }
    var isEmpty: Bool { edits.isEmpty && oldHour == newHour }

    // Resolve snapshot indices to stable SwiftData IDs before a re-sort or an undo.
    func save(in context: ModelContext, profile: UserProfile, excluding skipped: Set<String>, undo: Bool) throws {
        let current = try context.fetch(FetchDescriptor<FridgeItem>())
        let selected = edits.filter { !skipped.contains($0.id) }
        if recipe != nil || plate != nil {
            guard skipped.isEmpty, undo || selected.allSatisfy({
                ($0.before?.expiresAt ?? .distantFuture) >= Calendar.current.startOfDay(for: .now)
            }) else { throw APIError.http(422) }
        }
        if oldHour != newHour && profile.checkinHour != (undo ? newHour : oldHour) { throw APIError.http(422) }
        for edit in selected {
            let item = current.first { $0.id == edit.id }
            let expected = undo ? edit.after : edit.before
            if !undo, item?.claimedBy != nil { throw APIError.http(422) }
            guard item?.food == expected?.food, item?.expiresAt == expected?.expiresAt,
                  item?.shelf == expected?.shelf else { throw APIError.http(422) }
        }
        try context.save()
        do {
            if let plate {
                let id = batch
                let existing = try context.fetch(FetchDescriptor<MealEntry>(predicate: #Predicate { $0.id == id })).first
                if undo {
                    guard let existing else { throw APIError.http(422) }
                    context.delete(existing)
                } else {
                    guard existing == nil else { throw APIError.http(422) }
                    context.insert(MealEntry(id: id, plate: plate, thumbnail: thumbnail))
                }
            }
            for edit in selected {
                let existing = current.first { $0.id == edit.id }
                if let next = undo ? edit.before : edit.after {
                    let item = existing ?? FridgeItem(id: edit.id, name: next.food.name)
                    item.name = next.food.name
                    item.category = next.food.category
                    item.quantity = next.food.quantity
                    item.unit = next.food.unit
                    item.expiresAt = next.expiresAt
                    item.shelf = next.shelf
                    item.updatedAt = .now
                    if existing == nil { context.insert(item) }
                } else if let existing {
                    context.delete(existing)
                }
            }
            if oldHour != newHour {
                profile.checkinHour = undo ? oldHour : newHour
                profile.kitchen.smartTiming = undo && wasSmart
            }
            learn(selected, profile: profile, undo: undo)
            try context.save()
        } catch {
            context.rollback()
            throw error
        }
    }

    private func learn(_ selected: [Edit], profile: UserProfile, undo: Bool) {
        var memory = profile.memory
        let people = profile.kitchen.people
        if undo {
            memory.events.removeAll { $0.batch == batch }
        } else if let plate {
            let foods = plate.ingredients.map {
                AssistantFood(name: $0.name, category: nil, quantity: $0.quantity, unit: $0.unit, expiry: nil)
            }
            if !foods.isEmpty { memory.record(KitchenEvent(kind: .use, batch: batch, foods: foods)) }
        } else if let recipe {
            let foods = recipe.ingredients.map {
                AssistantFood(name: $0.name, category: nil, quantity: $0.quantity, unit: $0.unit, expiry: nil)
            }
            memory.record(KitchenEvent(kind: .cooked, batch: batch, foods: foods, recipe: recipe, people: people))
        } else {
            for edit in selected {
                guard let food = edit.after?.food ?? edit.before?.food else { continue }
                if edit.activity.isEmpty, edit.before == nil {
                    memory.record(KitchenEvent(kind: .add, batch: batch, foods: [food], people: people))
                } else if edit.activity.isEmpty, edit.after?.shelf.checkedAt != edit.before?.shelf.checkedAt {
                    memory.record(KitchenEvent(kind: .checkin, batch: batch, foods: [food], people: people))
                }
                for change in edit.activity {
                    let entry = AssistantFood(name: food.name, category: food.category, quantity: change.quantity,
                                              unit: food.unit, expiry: food.expiry)
                    let kind: KitchenEvent.Kind = change.kind == .add ? .add : change.kind == .use ? .use : .toss
                    memory.record(KitchenEvent(kind: kind, batch: batch, foods: [entry], people: people))
                }
            }
        }
        profile.memory = memory
    }
}
