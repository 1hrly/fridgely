import Foundation
import SwiftData

struct AssistantUpdate {
    struct Snapshot {
        var batch: InventoryBatch
        var shelf: ShelfState
        var id: String { batch.id }
        var food: AssistantFood { batch.food }
        var expiresAt: Date? { batch.effectiveExpiry }

        init(_ item: FridgeItem) {
            batch = item.batch
            shelf = item.shelf
        }

        init(food: AssistantFood, replacing previous: Snapshot?) throws {
            shelf = previous?.shelf ?? ShelfState()
            let label: Date?
            if food.expiry == previous?.food.expiry {
                label = previous?.batch.labelExpiryDate
            } else if let expiry = food.expiry {
                let date = try AssistantFood.dateFormat.parse(expiry)
                label = Calendar.current.dateInterval(of: .day, for: date)?.end.addingTimeInterval(-1)
            } else {
                label = nil
            }
            if previous?.batch.name != food.name || previous?.batch.category != food.category {
                shelf.produceConcern = nil
            }
            batch = .make(id: previous?.id ?? UUID().uuidString, food: food, label: label, previous: previous?.batch, now: .now)
        }
    }

    struct Edit: Identifiable {
        let id: String
        let before: Snapshot?
        let after: Snapshot?
        let activity: [StockActivity]
        let bounds: ScanBounds?
        var alternateCount: Int? = nil
        // The stocked grocery this new scan item may duplicate. Such items start unselected.
        var possibleMatch: String? = nil
    }

    let batch = UUID()
    private(set) var recipe: RecipeSuggestion?
    private(set) var plate: PlateEstimate?
    private(set) var thumbnail: Data?
    private(set) var source: StockLedgerEvent.Kind
    private(set) var edits: [Edit]
    // Names of stocked groceries a scan recognized and deliberately left unchanged.
    private(set) var alreadyStocked: [String] = []

    // Adjust the pending observation, keeping the snapshot and ledger in agreement.
    mutating func setScanCount(_ count: Int, for id: String) {
        guard source == .scanIn, (1...1_000_000).contains(count),
              let index = edits.firstIndex(where: { $0.id == id }), edits[index].before == nil,
              var after = edits[index].after, AssistantFood.isCount(after.food.unit) else { return }
        let amount = Double(count) * IngredientCatalog.standard.measure(after.food.name, after.food.unit).factor
        after.batch.initialQtyBase = amount
        after.batch.remainingQtyBase = amount
        edits[index] = Edit(id: id, before: nil, after: after,
                            activity: [.init(kind: .add, quantity: Double(count))], bounds: edits[index].bounds,
                            possibleMatch: edits[index].possibleMatch)
    }

    let oldHour: Int
    let newHour: Int
    let wasSmart: Bool
    private(set) var settings: Settings?

    struct Settings {
        let before: Kitchen
        let after: Kitchen
        let summary: [String]

        init(_ patch: AssistantPlan.KitchenEdits, kitchen: Kitchen) throws {
            var next = kitchen
            next.people = patch.people ?? kitchen.people
            guard (1...24).contains(next.people) else { throw APIError.http(422) }
            next.diet = patch.diet ?? kitchen.diet
            next.goal = patch.goal ?? kitchen.goal
            next.confident = patch.confident ?? kitchen.confident
            next.freshness = patch.freshness ?? kitchen.freshness
            next.equipment.formUnion(patch.addEquipment)
            var lines: [String] = []
            if next.people != kitchen.people { lines.append("Cooking for \(next.people)") }
            if next.diet != kitchen.diet { lines.append("Diet: \(next.diet.rawValue)") }
            if next.goal != kitchen.goal { lines.append("Goal: \(next.goal.rawValue)") }
            if next.confident != kitchen.confident { lines.append(next.confident ? "Confident cook" : "Beginner cook") }
            if next.freshness != kitchen.freshness { lines.append("Freshness: \(next.freshness.rawValue)") }
            for tool in Appliance.allCases where next.equipment.contains(tool) && !kitchen.equipment.contains(tool) {
                lines.append("Equipment: \(tool.rawValue)")
            }
            func merge(_ values: [String], into list: inout [String], label: String) throws {
                for value in values {
                    guard !value.foodKey.isEmpty, value.utf16.count <= 100,
                          !value.contains(where: { $0.isNewline }) else { throw APIError.http(422) }
                    guard !list.contains(where: { $0.foodKey == value.foodKey }) else { continue }
                    guard list.count < 30 else { throw APIError.http(422) }
                    list.append(value)
                    lines.append("\(label): \(value)")
                }
            }
            try merge(patch.addAvoid, into: &next.avoid, label: "Avoid")
            try merge(patch.addPantry, into: &next.pantry, label: "Pantry")
            guard patch.addPantry.allSatisfy(next.permits) else { throw APIError.http(422) }
            before = kitchen
            after = next
            summary = lines
        }
    }

    init(_ plan: AssistantPlan, original: [Snapshot], hour: Int, smartTiming: Bool = false, kitchen: Kitchen? = nil, check: Date? = nil,
         source: StockLedgerEvent.Kind = .manualScrub) throws {
        self.source = source
        oldHour = hour
        wasSmart = smartTiming
        newHour = plan.checkinHour ?? hour
        guard (0..<24).contains(newHour) else { throw APIError.http(422) }
        if let patch = plan.kitchenEdits {
            guard let kitchen, source == .manualScrub else { throw APIError.http(422) }
            let changes = try Settings(patch, kitchen: kitchen)
            if !changes.summary.isEmpty { settings = changes }
        }
        edits = try plan.changes.map { change in
            guard change.index == -1 || original.indices.contains(change.index) else { throw APIError.http(422) }
            let before = change.index == -1 ? nil : original[change.index]
            // A repeat observation may change only the local check, never the stock snapshot.
            if source == .scanIn, var existing = before {
                guard let concern = change.produceConcern, change.item == existing.food,
                      existing.batch.category == nil || existing.batch.category == "Produce",
                      change.activity?.isEmpty != false, change.visualRipenessScore == nil else { throw APIError.http(422) }
                existing.shelf.produceConcern = concern
                return Edit(id: existing.id, before: before, after: existing, activity: [], bounds: nil)
            }
            var after = try change.item.map { try Snapshot(food: $0, replacing: before) }
            if let concern = change.produceConcern {
                guard source == .scanIn, after?.batch.category == "Produce" else { throw APIError.http(422) }
                after?.shelf.produceConcern = concern
            }
            if let score = change.visualRipenessScore {
                guard source == .scanIn, before == nil, (0...1).contains(score),
                      after?.batch.category == "Produce" else { throw APIError.http(422) }
                after?.batch.visualRipenessScore = score
            }
            if let check {
                after?.shelf.checkedAt = check
                after?.shelf.produceConcern = nil
            }
            guard let id = before?.id ?? after?.id else { throw APIError.http(422) }
            let alternative = change.alternateCount.flatMap { (1...1_000_000).contains($0) ? $0 : nil }
            let twin = source == .scanIn && before == nil
                ? change.possibleMatch.flatMap { original.indices.contains($0) ? original[$0].food.name : nil } : nil
            return Edit(id: id, before: before, after: after, activity: change.activity ?? [], bounds: change.bounds,
                        alternateCount: source == .scanIn ? alternative : nil, possibleMatch: twin)
        }
        if source == .scanIn {
            let changed = Set(plan.changes.map(\.index))
            var seen = Set<Int>()
            alreadyStocked = (plan.alreadyStocked ?? []).compactMap { entry in
                guard original.indices.contains(entry.index), !changed.contains(entry.index),
                      seen.insert(entry.index).inserted else { return nil }
                return original[entry.index].food.name
            }
        }
    }

    // A Pulse reply and a shelf adjustment share the same stale checks, transaction and undo.
    init(checking snapshot: Snapshot, remaining: Double, hour: Int, source: StockLedgerEvent.Kind = .manualScrub) throws {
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
                      original: [snapshot], hour: hour, check: .now, source: source)
    }

    // Recipes describe amounts to use, never replacement groceries or new totals.
    init(recipe: RecipeSuggestion, original: [Snapshot], hour: Int) throws {
        guard !recipe.ingredients.isEmpty, !recipe.steps.isEmpty else { throw APIError.http(422) }
        let changes = try Self.deductions(recipe.ingredients, from: original)
        try self.init(AssistantPlan(message: recipe.title, changes: changes, checkinHour: nil), original: original, hour: hour, check: .now)
        self.recipe = recipe
        source = .cooked
    }

    init(plate: PlateEstimate, thumbnail: Data?, original: [Snapshot], hour: Int) throws {
        let changes = try Self.deductions(plate.ingredients, from: original)
        try self.init(AssistantPlan(message: plate.title, changes: changes, checkinHour: nil), original: original, hour: hour, check: .now)
        self.plate = plate
        source = .plate
        self.thumbnail = thumbnail
    }

    private static func deductions(_ ingredients: [RecipeSuggestion.Ingredient], from original: [Snapshot]) throws -> [AssistantPlan.Change] {
        var seen = Set<Int>()
        return try ingredients.map { ingredient -> AssistantPlan.Change in
            let index = ingredient.index
            guard original.indices.contains(index), seen.insert(index).inserted else { throw APIError.http(422) }
            let food = original[index].food
            let engine = KitchenCalculationEngine(catalog: .standard)
            guard let (used, remaining) = engine.deduction(from: original[index].batch, name: ingredient.name,
                                                          quantity: ingredient.quantity, unit: ingredient.unit)
            else { throw APIError.http(422) }
            let after = remaining > 0 ? AssistantFood(name: food.name, category: food.category, quantity: remaining,
                                                       unit: food.unit, expiry: food.expiry) : nil
            return AssistantPlan.Change(index: index, item: after, activity: [StockActivity(kind: .use, quantity: used)])
        }
    }

    var isEmpty: Bool { edits.isEmpty && oldHour == newHour && settings == nil }

    func validate(_ current: [String: FridgeItem], profile: UserProfile, excluding skipped: Set<String>, undo: Bool) throws -> [Edit] {
        let selected = edits.filter { !skipped.contains($0.id) }
        guard Set(selected.map(\.id)).count == selected.count else { throw APIError.http(422) }
        if recipe != nil || plate != nil {
            guard skipped.isEmpty, undo || selected.allSatisfy({ current[$0.id]?.available == true }) else { throw APIError.http(422) }
        }
        if let settings {
            var expected = undo ? settings.after : settings.before
            if undo && oldHour != newHour { expected.smartTiming = false }
            guard profile.kitchen == expected else { throw APIError.http(409) }
        }
        if oldHour != newHour {
            guard profile.checkinHour == (undo ? newHour : oldHour),
                  profile.kitchen.smartTiming == (undo ? false : wasSmart) else { throw APIError.http(409) }
        }
        for edit in selected {
            let item = current[edit.id]
            let expected = undo ? edit.after : edit.before
            if !undo, item?.claimedBy != nil { throw APIError.http(422) }
            guard item?.batch == expected?.batch,
                  item?.shelf == expected?.shelf else { throw APIError.http(422) }
        }
        return selected
    }

    func learn(_ selected: [Edit], profile: UserProfile, undo: Bool) {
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
