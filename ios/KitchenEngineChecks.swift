import Foundation

// Foundation-only regression checks. Run from ios/ with the production engine.
@main
struct KitchenEngineChecks {
    static func main() throws {
        let data = try Data(contentsOf: URL(fileURLWithPath: "Fridgely/IngredientCatalog.json"))
        let catalog = IngredientCatalog(try JSONDecoder().decode([IngredientCatalog.Ingredient].self, from: data))
        let engine = KitchenCalculationEngine(catalog: catalog)
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        func stock(_ id: String, _ name: String, _ amount: Double, _ unit: String, zone: InventoryBatch.Zone = .fridge,
                   age: Double = 0, opened: Bool = false, ripe: Double = 0, label: Date? = nil) -> InventoryBatch {
            let measure = catalog.measure(name, unit)
            let added = now.addingTimeInterval(-age * 3600)
            return InventoryBatch(id: id, catalogId: measure.catalogId, name: name, category: nil, unit: unit,
                                  initialQtyBase: max(500, amount), remainingQtyBase: amount * measure.factor,
                                  addedAt: added, zone: zone, zoneEnteredAt: added, openedAt: opened ? now : nil,
                                  visualRipenessScore: ripe, labelExpiryDate: label)
        }
        func life(_ batch: InventoryBatch) -> KitchenSnapshot.Life { engine.life(batch, now: now, calendar: calendar) }
        var bananas = stock("b", "Bananas", 3, "pcs", ripe: 0.9)
        precondition(life(bananas).remainingHours == 72 && bananas.fruitCheck?.contains("Check now") == true)
        bananas.zone = .pantry
        bananas.zoneEnteredAt = now.addingTimeInterval(3600)
        precondition(life(bananas).remainingHours == 48)
        precondition(life(stock("b", "Banana", 1, "pcs", label: now)).spoilDate == now)
        precondition(life(stock("b", "Banana", 1, "pcs", opened: true)).spoilDate == nil)
        precondition(life(stock("b", "Dried bananas", 1, "pcs")).spoilDate == nil)
        precondition(life(stock("b", "Green grapes", 1, "pcs")).remainingHours == 168)
        precondition(life(stock("s", "Strawberries", 1, "pcs", age: 24)).remainingHours == 24)
        precondition(life(stock("s", "Strawberry", 1, "pcs", zone: .pantry)).spoilDate == nil)
        precondition(life(stock("c", "Cherries", 1, "pcs")).remainingHours == 48)
        precondition(life(stock("p", "Peaches", 1, "pcs")).remainingHours == 72)
        precondition(FruitStorage.match("avocados")?.fridge == 3...4)
        precondition(FruitStorage.match("Orange juice") == nil)
        var milk = stock("m", "Milk", 500, "ml", opened: true)
        let deduction = engine.deduction(from: milk, name: "Whole milk", quantity: 1, unit: "cup")
        precondition(deduction?.used == 240 && deduction?.left == 260)
        precondition(engine.deduction(from: milk, name: "Milk", quantity: 3, unit: "cups") == nil)
        milk.remainingQtyBase = deduction!.left
        precondition(milk.remainingFraction == 0.52 && life(milk).remainingHours == 108)
        precondition(catalog.measure("Spinach", "cup").factor == 30 && catalog.measure("olive oil", "tbsp").factor == 14)
        precondition(catalog.measure("Spinach", "bag").catalogId != "spinach_raw")
        precondition(life(stock("c", "Chicken", 300, "g", zone: .freezer)).remainingHours == 2160)
        precondition(life(stock("c", "Chicken", 300, "g", age: 12, ripe: 0.5)).remainingHours == 24)
        precondition(life(stock("c", "Chicken", 300, "g", zone: .freezer, label: now)).freshness == .expired)

        let eggs = stock("e", "Eggs", 2, "pcs", age: 24)
        let greens = stock("s", "Spinach", 30, "g", age: 96)
        let cheese = stock("p", "Paneer", 100, "g")
        let group = UUID()
        let events = zip([eggs, greens, cheese], [2.0, 120, 100]).map {
            StockLedgerEvent(groupId: group, previousId: nil, kind: .cooked, timestamp: now,
                             batch: $0, deltaQtyBase: -$1, consumedBase: $1)
        }
        let recipe = RecipeSpec(id: "omelette", ingredients: [.init(catalogId: eggs.catalogId, requiredQtyBase: 2)])
        let targets = UserTargets(dailyProtein: 100, staples: [eggs.catalogId: .init(threshold: 3, target: 6)])
        let snapshot = engine.calculate(batches: [eggs, greens, cheese], events: events, recipes: [recipe],
                                        targets: targets, now: now, calendar: calendar)
        precondition(snapshot.stockCount == 4 && snapshot.recipes.first?.maxServings == 1)
        precondition(snapshot.groceries.first?.quantity == 4 && snapshot.expiryQueue.first == "s")
        precondition(abs(snapshot.rescued - 2.8) < 0.001 && abs(snapshot.today.protein - 34.38) < 0.001)
        precondition(abs(snapshot.urgentRescued - 1.2) < 0.001)
        precondition(snapshot.proteinDays == snapshot.pool.protein / 100)
        let undo = events.map {
            StockLedgerEvent(groupId: group, previousId: $0.id, kind: .undo, timestamp: now,
                             batch: $0.batch, deltaQtyBase: -$0.deltaQtyBase)
        }
        let restored = engine.calculate(batches: [], events: events + undo, now: now, calendar: calendar)
        precondition(restored.rescued == 0 && restored.rates.isEmpty && restored.today == Macros())
        var reapplied = events[0]
        reapplied.id = UUID()
        let redo = engine.calculate(batches: [], events: events + undo + [reapplied], now: now, calendar: calendar)
        precondition(redo.today.protein == 12.6)
        let more = stock("other", "Spinach", 0.4, "kg", age: 72)
        let uses = [100.0, 20, 40].enumerated().map { i, amount in
            StockLedgerEvent(groupId: UUID(), previousId: nil, kind: .manualScrub,
                             timestamp: now.addingTimeInterval(i == 0 ? -86400 : 0),
                             batch: more, deltaQtyBase: -amount, consumedBase: amount)
        }
        let spoilage = (1...3).map { _ in
            StockLedgerEvent(groupId: UUID(), previousId: nil, kind: .spoiled, timestamp: now,
                             batch: more, deltaQtyBase: -100, wastedBase: 100)
        }
        let forecast = engine.calculate(batches: [more], events: uses + spoilage, now: now, calendar: calendar)
        precondition(forecast.rates[more.catalogId] == 53 && forecast.rescueIds == ["other"])
        precondition(forecast.wasted == 3 && forecast.frequentWaste == [more.catalogId])
        let scan = StockLedgerEvent(groupId: UUID(), previousId: nil, kind: .scanIn, timestamp: now, batch: eggs, deltaQtyBase: 2)
        precondition(engine.calculate(batches: [eggs], events: [scan], targets: targets, now: now, calendar: calendar).groceries.isEmpty)
        let split = [eggs, stock("other", "egg", 4, "pcs"), stock("x", "egg", 8, "pcs", zone: .freezer)]
        let repeated = RecipeSpec(id: "double", ingredients: recipe.ingredients + recipe.ingredients)
        let matches = engine.calculate(batches: split, events: [], recipes: [repeated], now: now, calendar: calendar)
        precondition(matches.recipes.first?.maxServings == 1 && matches.recipes.first?.coverage == 1)

        let batches = (0..<150).map { stock(String($0), "Eggs", 6, "pcs", age: 12) }
        let history = Array(repeating: events, count: 200).flatMap { $0 }
        let recipes = Array(repeating: recipe, count: 30)
        var total = 0
        let elapsed = ContinuousClock().measure {
            for _ in 0..<200 {
                let result = engine.calculate(batches: batches, events: history, recipes: recipes, now: now, calendar: calendar)
                total += result.stockCount + result.recipes.count
            }
        }
        precondition(total == 186000)
        print("Checks passed. Mean for 150 batches, 600 events and 30 recipes:", elapsed / 200)
    }
}
