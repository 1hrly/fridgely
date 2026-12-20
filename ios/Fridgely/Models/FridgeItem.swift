import Foundation
import SwiftData

nonisolated struct ShelfState: Equatable {
    var reservedUntil: Date?
    var checkedAt: Date?
    var produceConcern: ProduceConcern?
}

nonisolated extension InventoryBatch {
    static func make(id: String, food: AssistantFood, label: Date?, previous: Self?, now: Date) -> Self {
        let measure = IngredientCatalog.standard.measure(food.name, food.unit)
        let quantity = (food.quantity ?? 1) * measure.factor
        let prior = previous?.catalogId == measure.catalogId ? previous : nil
        return Self(id: id, catalogId: measure.catalogId, name: food.name, category: food.category, unit: food.unit,
                    initialQtyBase: max(prior?.initialQtyBase ?? 0, quantity), remainingQtyBase: quantity,
                    addedAt: prior?.addedAt ?? now, zone: previous?.zone ?? .fridge, zoneEnteredAt: prior?.zoneEnteredAt ?? now,
                    openedAt: prior?.openedAt, visualRipenessScore: prior?.visualRipenessScore ?? 0, labelExpiryDate: label)
    }

    var effectiveExpiry: Date? {
        KitchenCalculationEngine(catalog: .standard).life(self, now: .now, calendar: .current).spoilDate
    }

    var quantity: Double { remainingQtyBase / IngredientCatalog.standard.measure(name, unit).factor }

    var food: AssistantFood {
        AssistantFood(name: name, category: category, quantity: quantity, unit: unit,
                      expiry: effectiveExpiry.map { $0.formatted(AssistantFood.dateFormat) })
    }
}

@Model
final class FridgeItem {
    @Attribute(.unique) fileprivate(set) var id: String
    fileprivate(set) var name: String
    fileprivate(set) var category: String?
    @Attribute(originalName: "quantity") fileprivate(set) var remainingQtyBase: Double?
    fileprivate(set) var unit: String?
    fileprivate(set) var expiresAt: Date?
    fileprivate(set) var updatedAt: Date
    fileprivate(set) var frozenAt: Date?
    fileprivate(set) var reservedUntil: Date?
    fileprivate(set) var checkedAt: Date?
    fileprivate(set) var produceConcernRaw: String?
    var produceConcern: ProduceConcern? { produceConcernRaw.flatMap(ProduceConcern.init(rawValue:)) }
    fileprivate(set) var initialQtyBase: Double?
    fileprivate(set) var catalogId: String?
    fileprivate(set) var addedAt: Date?
    fileprivate(set) var openedAt: Date?
    fileprivate(set) var zoneEnteredAt: Date?
    fileprivate(set) var zoneName: String?
    fileprivate(set) var visualRipenessScore: Double?

    var shelf: ShelfState { ShelfState(reservedUntil: reservedUntil, checkedAt: checkedAt, produceConcern: produceConcern) }

    var batch: InventoryBatch {
        // Pre-ledger rows still contain the display amount until the first transaction.
        let measure = IngredientCatalog.standard.measure(name, unit)
        let base = (remainingQtyBase ?? 1) * (initialQtyBase == nil ? measure.factor : 1)
        return InventoryBatch(id: id, catalogId: catalogId ?? measure.catalogId, name: name, category: category, unit: unit,
                              initialQtyBase: initialQtyBase ?? base, remainingQtyBase: base, addedAt: addedAt ?? updatedAt,
                              zone: zoneName.flatMap(InventoryBatch.Zone.init(rawValue:)) ?? (frozenAt == nil ? .fridge : .freezer),
                              zoneEnteredAt: zoneEnteredAt ?? frozenAt ?? updatedAt, openedAt: openedAt,
                              visualRipenessScore: visualRipenessScore ?? 0, labelExpiryDate: expiresAt)
    }

    var quantity: Double? { batch.quantity }
    var food: AssistantFood { batch.food }
    var effectiveExpiry: Date? { batch.effectiveExpiry }
    @MainActor var freshness: Freshness {
        if let life = KitchenStore.shared.snapshot.life[id] {
            if let date = life.spoilDate, date <= .now { return .expired }
            return life.freshness
        }
        return KitchenCalculationEngine(catalog: .standard).life(batch, now: .now, calendar: .current).freshness
    }

    var reserved: Bool { (reservedUntil ?? .distantPast) > .now }
    @MainActor var claimedBy: String? {
        let shared = Household.shared.state
        guard let claim = shared.claim(for: name) else { return nil }
        return claim.author == shared.me?.id ? "you" : shared.author(of: claim)
    }
    @MainActor var available: Bool { frozenAt == nil && !reserved && claimedBy == nil && freshness != .expired }

    var stockCount: Int { AssistantFood.stockCount(quantity: quantity, unit: unit) }

    var useLabel: String { stockCount > 1 ? "Use one" : "Used" }
    var tossLabel: String { stockCount > 1 ? "Toss all" : "Tossed" }

    init(id: String, name: String, category: String? = nil, quantity: Double? = nil, unit: String? = nil, expiresAt: Date? = nil, updatedAt: Date = .now) {
        self.id = id
        self.name = name
        self.category = category
        self.remainingQtyBase = quantity
        self.unit = unit
        self.expiresAt = expiresAt
        self.updatedAt = updatedAt
    }
}

extension KitchenStore {
    // Only the transaction writer can change SwiftData stock fields.
    @discardableResult
    func write(_ batch: InventoryBatch, shelf: ShelfState, over existing: FridgeItem?,
               at now: Date, in context: ModelContext) -> FridgeItem? {
        guard batch.remainingQtyBase > 0 else {
            if let existing { context.delete(existing) }
            return nil
        }
        let item = existing ?? FridgeItem(id: batch.id, name: batch.name)
        item.name = batch.name
        item.category = batch.category
        item.unit = batch.unit
        item.catalogId = batch.catalogId
        item.remainingQtyBase = batch.remainingQtyBase
        item.initialQtyBase = batch.initialQtyBase
        item.addedAt = batch.addedAt
        item.expiresAt = batch.labelExpiryDate
        item.zoneName = batch.zone.rawValue
        item.zoneEnteredAt = batch.zoneEnteredAt
        item.frozenAt = batch.zone == .freezer ? batch.zoneEnteredAt : nil
        item.openedAt = batch.openedAt
        item.visualRipenessScore = batch.visualRipenessScore
        item.reservedUntil = shelf.reservedUntil
        item.checkedAt = shelf.checkedAt
        item.produceConcernRaw = shelf.produceConcern?.rawValue
        item.updatedAt = max(now, item.updatedAt.addingTimeInterval(0.000001))
        if existing == nil { context.insert(item) }
        return item
    }
}
