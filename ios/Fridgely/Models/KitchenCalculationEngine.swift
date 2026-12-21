import Foundation
import Synchronization

nonisolated struct Macros: Codable, Equatable, Sendable {
    var calories = 0.0
    var protein = 0.0
    var carbs = 0.0
    var fat = 0.0

    mutating func add(_ other: Self, times scale: Double) {
        calories += other.calories * scale
        protein += other.protein * scale
        carbs += other.carbs * scale
        fat += other.fat * scale
    }
}

// The app installs a lookup over downloaded reference storage times. Standalone checks leave it empty.
nonisolated enum StorageTimes {
    typealias Lookup = @Sendable (_ name: String, _ zone: InventoryBatch.Zone, _ opened: Bool) -> Double?
    // Matching a name ranks many FoodKeeper rows and every expiry label asks on each render,
    // so answers are kept until a different table is installed.
    private struct State {
        var lookup: Lookup?
        var generation = 0
        var answers: [String: Double?] = [:]
    }
    private static let state = Mutex(State())

    static func install(_ newValue: Lookup?) {
        state.withLock {
            $0.lookup = newValue
            $0.generation += 1
            $0.answers.removeAll()
        }
    }

    static func hours(_ name: String, _ zone: InventoryBatch.Zone, _ opened: Bool) -> Double? {
        let key = "\(zone.rawValue) \(opened) \(name)"
        let (cached, lookup, generation) = state.withLock { ($0.answers[key], $0.lookup, $0.generation) }
        if let cached { return cached }
        guard let lookup else { return nil }
        let hours = lookup(name, zone, opened)
        state.withLock {
            guard $0.generation == generation else { return }
            if $0.answers.count >= 2048 { $0.answers.removeAll(keepingCapacity: true) }
            $0.answers[key] = hours
        }
        return hours
    }
}

nonisolated struct IngredientCatalog: Sendable {
    enum Unit: String, Codable, Sendable { case g, ml, pcs }
    struct Ingredient: Decodable, Sendable {
        let id: String
        let names: [String]
        let unit: Unit
        let gramsPerBase: Double
        let conversions: [String: Double]
        let fridgeHours: Double?
        let freezerHours: Double?
        let pantryHours: Double?
        let openedMultiplier: Double
        let per100g: Macros
        let costPer100g: Double
    }

    struct Measure: Sendable {
        let catalogId: String
        let unit: Unit
        let factor: Double
    }

    let ingredients: [String: Ingredient]
    private let aliases: [String: String]

    init(_ entries: [Ingredient]) {
        ingredients = Dictionary(uniqueKeysWithValues: entries.map { ($0.id, $0) })
        aliases = Dictionary(uniqueKeysWithValues: entries.flatMap { entry in
            entry.names.map { ($0.lowercased(), entry.id) }
        })
    }

    static let standard: Self = {
        guard let url = Bundle.main.url(forResource: "IngredientCatalog", withExtension: "json"),
              let entries = try? JSONDecoder().decode([Ingredient].self, from: Data(contentsOf: url)) else {
            assertionFailure("Missing or invalid ingredient catalog")
            return Self([])
        }
        return Self(entries)
    }()

    func id(for name: String) -> String? { aliases[name.trimmingCharacters(in: .whitespaces).lowercased()] }

    func measure(_ name: String, _ unit: String?) -> Measure {
        let key = name.trimmingCharacters(in: .whitespaces).lowercased()
        let raw = (unit ?? "").trimmingCharacters(in: .whitespaces).lowercased()
        let normalized: String
        switch raw {
        case "", "item", "items", "pc", "piece", "pieces", "count", "each": normalized = "pcs"
        case "cups": normalized = "cup"
        case "bunches": normalized = "bunch"
        case "tablespoon", "tablespoons": normalized = "tbsp"
        default: normalized = raw
        }
        let base: (Unit, Double)?
        switch normalized {
        case "pcs": base = (.pcs, 1)
        case "g": base = (.g, 1)
        case "kg": base = (.g, 1000)
        case "oz": base = (.g, 28.349523125)
        case "lb": base = (.g, 453.59237)
        case "ml": base = (.ml, 1)
        case "l": base = (.ml, 1000)
        default: base = nil
        }
        if let id = aliases[key], let entry = ingredients[id] {
            if let factor = entry.conversions[normalized] {
                return Measure(catalogId: id, unit: entry.unit, factor: factor)
            }
            if let (dimension, factor) = base, dimension == entry.unit {
                return Measure(catalogId: id, unit: dimension, factor: factor)
            }
        }
        // An unweighed bag isn't a gram. Isolate unknown package sizes from priced stock.
        return Measure(catalogId: "custom:\(key):\(base?.0.rawValue ?? normalized)",
                       unit: base?.0 ?? .pcs, factor: base?.1 ?? 1)
    }
}

nonisolated struct InventoryBatch: Codable, Equatable, Sendable {
    enum Zone: String, Codable, Sendable { case fridge, freezer, pantry }
    let id: String
    let catalogId: String
    let name: String
    let category: String?
    let unit: String?
    var initialQtyBase: Double
    var remainingQtyBase: Double
    let addedAt: Date
    var zone: Zone
    var zoneEnteredAt: Date
    var openedAt: Date?
    var visualRipenessScore: Double
    let labelExpiryDate: Date?

    var remainingFraction: Double { initialQtyBase > 0 ? min(1, remainingQtyBase / initialQtyBase) : 0 }
}

nonisolated struct StockLedgerEvent: Codable, Sendable {
    enum Kind: String, Codable, Sendable {
        case scanIn = "SCAN_IN", manualScrub = "MANUAL_SCRUB", cooked = "RECIPE_COOKED"
        case plate = "PLATE_LOGGED", moved = "MOVED_ZONE", calibrated = "NOTIFICATION_CALIBRATED"
        case spoiled = "MARKED_SPOILED", opened = "OPENED", undo = "UNDO"
    }

    var id = UUID()
    let groupId: UUID
    let previousId: UUID?
    let kind: Kind
    let timestamp: Date
    let batch: InventoryBatch
    let deltaQtyBase: Double
    // A single reviewed edit may combine a purchase, use, waste and a correction.
    var consumedBase = 0.0
    var wastedBase = 0.0
}

nonisolated struct RecipeSpec: Codable, Sendable {
    struct Part: Codable, Sendable {
        let catalogId: String
        let requiredQtyBase: Double
        var substituteCatalogIds: [String] = []
    }
    let id: String
    let ingredients: [Part]
}

nonisolated struct UserTargets: Sendable {
    struct Staple: Codable, Equatable, Sendable {
        let threshold: Double
        let target: Double
    }
    var servings = 1
    var dailyKcal: Double?
    var dailyProtein: Double?
    var staples: [String: Staple] = [:]
    var checkinHour = 18
}

nonisolated enum Freshness: String, CaseIterable, Identifiable, Sendable {
    case fresh, soon, expired
    var id: Self { self }
}

nonisolated struct KitchenSnapshot: Sendable {
    struct Life: Sendable {
        let spoilDate: Date?
        let remainingHours: Double?
        let urgency: Double
        let freshness: Freshness
    }
    struct Match: Sendable {
        let id: String
        let coverage: Double
        let maxServings: Int
        let rescueScore: Double
    }
    struct Restock: Sendable {
        let catalogId: String
        let quantity: Double
        let revision: UUID?
    }
    let counts: [Freshness: Int]
    let life: [String: Life]
    let expiryQueue: [String]
    let rescueIds: [String]
    let recipes: [Match]
    let rates: [String: Double]
    let emptyDates: [String: Date]
    let groceries: [Restock]
    let pool: Macros
    let today: Macros
    let proteinDays: Double?
    let rescued: Double
    let urgentRescued: Double
    let wasted: Double
    let frequentWaste: Set<String>
    var stockCount: Int { counts.values.reduce(0, +) }
}

nonisolated struct KitchenCalculationEngine: Sendable {
    let catalog: IngredientCatalog

    func deduction(from batch: InventoryBatch, name: String, quantity: Double, unit: String) -> (used: Double, left: Double)? {
        let requested = catalog.measure(name, unit)
        let stock = catalog.measure(batch.name, batch.unit)
        guard requested.catalogId == batch.catalogId, stock.catalogId == batch.catalogId,
              quantity > 0, quantity <= 1_000_000 else { return nil }
        let amount = Decimal(quantity) * Decimal(requested.factor)
        let available = Decimal(batch.remainingQtyBase)
        guard amount <= available else { return nil }
        let used = NSDecimalNumber(decimal: amount / Decimal(stock.factor)).doubleValue
        if IngredientCatalog.isCount(batch.unit), batch.remainingQtyBase.rounded() == batch.remainingQtyBase,
           used.rounded() != used { return nil }
        let left = NSDecimalNumber(decimal: (available - amount) / Decimal(stock.factor)).doubleValue
        return (used, left)
    }

    func life(_ batch: InventoryBatch, now: Date, calendar: Calendar) -> KitchenSnapshot.Life {
        life(batch, now: now, soonUntil: calendar.date(byAdding: .day, value: 3, to: calendar.startOfDay(for: now)) ?? now)
    }

    private func life(_ batch: InventoryBatch, now: Date, soonUntil: Date) -> KitchenSnapshot.Life {
        var date = batch.labelExpiryDate
        let fruit = date == nil ? FruitStorage.match(batch.name) : nil
        if let fruit {
            date = fruit.estimate(batch)
        } else if date == nil, let entry = catalog.ingredients[batch.catalogId] {
            let base = switch batch.zone {
            case .fridge: entry.fridgeHours
            case .freezer: entry.freezerHours
            case .pantry: entry.pantryHours
            }
            if let base {
                let ripeness = min(1, max(0, batch.visualRipenessScore))
                let hours = base * (1 - 0.5 * ripeness) * (batch.openedAt == nil ? 1 : entry.openedMultiplier)
                date = batch.zoneEnteredAt.addingTimeInterval(hours * 3600)
            }
        }
        // Reference storage times (USDA FoodKeeper) cover groceries the bundled catalog doesn't.
        if date == nil, fruit == nil, let base = StorageTimes.hours(batch.name, batch.zone, batch.openedAt != nil) {
            let ripeness = min(1, max(0, batch.visualRipenessScore))
            date = batch.zoneEnteredAt.addingTimeInterval(base * (1 - 0.5 * ripeness) * 3600)
        }
        let hours = date.map { $0.timeIntervalSince(now) / 3600 }
        let urgency = hours.map { min(1, max(0, 1 - $0 / 72)) } ?? 0
        let status: Freshness
        if let date, date <= now { status = .expired }
        else if let date, batch.zone != .freezer, date < soonUntil {
            status = .soon
        } else { status = .fresh }
        return .init(spoilDate: date, remainingHours: hours, urgency: urgency, freshness: status)
    }

    // Events arrive in commit order. Undo compensates a whole transaction, including all meal ingredients.
    func calculate(batches: [InventoryBatch], events: [StockLedgerEvent], recipes: [RecipeSpec] = [],
                   targets: UserTargets = .init(), unavailable: Set<String> = [],
                   now: Date, calendar: Calendar) -> KitchenSnapshot {
        let reversed = Set(events.lazy.filter { $0.kind == .undo && $0.timestamp <= now }.compactMap(\.previousId))
        var latest = [String: StockLedgerEvent]()
        var rates = [String: Double](), starts = [String: Date](), pending = [String: Double]()
        var sampleDates = [String: Date]()
        var wasteCount = [String: Int]()
        var rescued = 0.0, urgentRescued = 0.0, wasted = 0.0, today = Macros()
        let midnight = calendar.startOfDay(for: now)
        let soonUntil = calendar.date(byAdding: .day, value: 3, to: midnight) ?? now
        // Multiple batches consumed in one meal are one sample, not zero-day intervals.
        func closeSample(_ id: String, at date: Date) {
            guard let start = starts[id], date > start else { return }
            let sample = pending[id, default: 0] * 86400 / date.timeIntervalSince(start)
            rates[id] = 0.3 * sample + 0.7 * (rates[id] ?? sample)
            starts[id] = date
            pending[id] = 0
        }
        for event in events where event.kind != .undo && !reversed.contains(event.id) && event.timestamp <= now {
            let id = event.batch.catalogId
            if event.deltaQtyBase != 0 || event.kind == .scanIn { latest[id] = event }
            if event.kind == .scanIn, let known = catalog.id(for: event.batch.name) { latest[known] = event }
            if starts[id] == nil { starts[id] = event.batch.addedAt }
            if event.consumedBase > 0 {
                if let date = sampleDates[id], date != event.timestamp { closeSample(id, at: date) }
                sampleDates[id] = event.timestamp
                pending[id, default: 0] += event.consumedBase
            }
            if event.wastedBase > 0 { wasteCount[id, default: 0] += 1 }
            guard let entry = catalog.ingredients[id] else { continue }
            let scale = entry.gramsPerBase / 100
            wasted += event.wastedBase * scale * entry.costPer100g
            if event.kind == .cooked || event.kind == .plate {
                let value = event.consumedBase * scale * entry.costPer100g
                rescued += value
                if life(event.batch, now: event.timestamp, soonUntil: soonUntil).urgency > 0.5 { urgentRescued += value }
                if event.timestamp >= midnight { today.add(entry.per100g, times: event.consumedBase * scale) }
            }
        }
        for (id, date) in sampleDates { closeSample(id, at: date) }

        var lives = [String: KitchenSnapshot.Life](), counts = [Freshness: Int]()
        var remaining = [String: Double](), pool = Macros()
        var queue = [InventoryBatch]()
        for batch in batches where batch.remainingQtyBase > 0 {
            let id = batch.catalogId, quantity = batch.remainingQtyBase
            let status = life(batch, now: now, soonUntil: soonUntil)
            lives[batch.id] = status
            let isCount = IngredientCatalog.isCount(batch.unit)
            counts[status.freshness, default: 0] += isCount && quantity.rounded() == quantity && quantity <= 1_000_000 ? Int(quantity) : 1
            guard status.freshness != .expired else { continue }
            remaining[id, default: 0] += quantity
            guard batch.zone != .freezer, !unavailable.contains(batch.id) else { continue }
            queue.append(batch)
            if let entry = catalog.ingredients[id] {
                pool.add(entry.per100g, times: quantity * entry.gramsPerBase / 100)
            }
        }
        queue.sort { (lives[$0.id]?.spoilDate ?? .distantFuture, $0.id) < (lives[$1.id]?.spoilDate ?? .distantFuture, $1.id) }
        var empty = [String: Date]()
        for (id, rate) in rates where rate > 0 {
            empty[id] = now.addingTimeInterval(remaining[id, default: 0] / rate * 86400)
        }
        let rescue = queue.filter { batch in
            guard let date = lives[batch.id]?.spoilDate, let runOut = empty[batch.catalogId] else { return false }
            return date < runOut
        }
        let groceries = targets.staples.keys.sorted().compactMap { id -> KitchenSnapshot.Restock? in
            guard let rule = targets.staples[id], latest[id]?.kind != .scanIn else { return nil }
            let amount = remaining[id, default: 0]
            guard rule.target > amount, amount <= rule.threshold || (empty[id]?.timeIntervalSince(now) ?? .infinity) < 129600 else { return nil }
            return .init(catalogId: id, quantity: rule.target - amount, revision: latest[id]?.id)
        }
        let matches = rank(recipes, queue: queue, lives: lives, servings: targets.servings)
        return KitchenSnapshot(counts: counts, life: lives, expiryQueue: queue.map(\.id), rescueIds: rescue.map(\.id),
                               recipes: matches, rates: rates, emptyDates: empty, groceries: groceries, pool: pool, today: today,
                               proteinDays: targets.dailyProtein.flatMap { $0 > 0 ? pool.protein / $0 : nil },
                               rescued: rescued, urgentRescued: urgentRescued, wasted: wasted,
                               frequentWaste: Set(wasteCount.filter { $0.value >= 3 }.keys))
    }

    func rank(_ recipes: [RecipeSpec], queue: [InventoryBatch], lives: [String: KitchenSnapshot.Life],
              servings: Int) -> [KitchenSnapshot.Match] {
        let stock = Dictionary(grouping: queue, by: \.catalogId)
        let totals = stock.mapValues { $0.reduce(0) { $0 + $1.remainingQtyBase } }
        return recipes.map { recipe in
            var covered = 0, limit = Int.max, score = 0.0
            var needs = [String: Double]()
            // Resolve each part to one compatible ingredient; merge repeats before computing the cap.
            for part in recipe.ingredients {
                let qty = part.requiredQtyBase
                guard qty > 0, qty.isFinite else { limit = 0; continue }
                let choices = [part.catalogId] + part.substituteCatalogIds.filter {
                    catalog.ingredients[$0]?.unit == catalog.ingredients[part.catalogId]?.unit
                }
                let id = choices.first { totals[$0, default: 0] - needs[$0, default: 0] >= qty * Double(servings) }
                    ?? choices.max { totals[$0, default: 0] - needs[$0, default: 0] < totals[$1, default: 0] - needs[$1, default: 0] }
                    ?? part.catalogId
                needs[id, default: 0] += qty
                if totals[id, default: 0] >= needs[id, default: 0] * Double(servings) { covered += 1 }
            }
            for id in needs.keys.sorted() {
                guard let qty = needs[id] else { continue }
                let cap = (totals[id, default: 0] / qty).rounded(.down)
                limit = min(limit, Int(exactly: cap) ?? Int.max)
                guard let entry = catalog.ingredients[id] else { continue }
                var left = Double(servings) * qty
                for batch in stock[id] ?? [] where left > 0 {
                    let used = min(left, batch.remainingQtyBase)
                    score += used * (lives[batch.id]?.urgency ?? 0) * entry.gramsPerBase * entry.costPer100g / 100
                    left -= used
                }
            }
            return KitchenSnapshot.Match(id: recipe.id, coverage: Double(covered) / Double(max(1, recipe.ingredients.count)),
                                         maxServings: needs.isEmpty ? 0 : limit, rescueScore: score)
        }.sorted { $0.rescueScore == $1.rescueScore ? $0.id < $1.id : $0.rescueScore > $1.rescueScore }
    }
}

nonisolated extension IngredientCatalog {
    static func isCount(_ unit: String?) -> Bool {
        ["", "item", "items", "pc", "pcs", "piece", "pieces", "count", "each"].contains(unit?.lowercased() ?? "")
    }
}
