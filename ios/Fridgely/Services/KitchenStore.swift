import Foundation
import Observation
import SwiftData

@Model
final class LedgerRecord {
    @Attribute(.unique) private(set) var id: UUID
    private(set) var sequence: Int
    private(set) var payload: Data
    private(set) var removedGroceries: Data?
    var uploaded: Bool

    init(_ event: StockLedgerEvent, sequence: Int, uploaded: Bool, removed: [KitchenInsights.Suggestion]) throws {
        id = event.id
        self.sequence = sequence
        self.uploaded = uploaded
        payload = try JSONEncoder().encode(event)
        if !removed.isEmpty { removedGroceries = try JSONEncoder().encode(removed) }
    }

    func event() throws -> StockLedgerEvent { try JSONDecoder().decode(StockLedgerEvent.self, from: payload) }
}

@MainActor @Observable
final class KitchenStore {
    enum Action {
        case edit(FridgeItem?, AssistantFood, label: Date?)
        case useOne(FridgeItem), toss(FridgeItem), reserve(FridgeItem), open(FridgeItem)
        case move(FridgeItem, InventoryBatch.Zone)
        case review(AssistantUpdate, excluding: Set<String> = [], undo: Bool = false)
        case remote([StockLedgerEvent], cursor: Int)
        case bootstrap
    }

    static let shared = KitchenStore()
    private let engine = KitchenCalculationEngine(catalog: .standard)
    @ObservationIgnored private var history: [StockLedgerEvent] = []
    @ObservationIgnored private weak var loaded: ModelContext?
    private(set) var snapshot = KitchenCalculationEngine(catalog: .standard).calculate(
        batches: [], events: [], now: .now, calendar: .current)
    var failure: String?

    private func load(_ context: ModelContext) throws {
        guard loaded !== context else { return }
        history = try context.fetch(FetchDescriptor<LedgerRecord>(sortBy: [SortDescriptor(\.sequence)])).map { try $0.event() }
        loaded = context
    }

    func refresh(in context: ModelContext) {
        do {
            try load(context)
            let items = try context.fetch(FetchDescriptor<FridgeItem>())
            let profile = try context.fetch(FetchDescriptor<UserProfile>()).first
            snapshot = calculate(items, profile: profile, events: history)
        } catch { failure = "Couldn't read your kitchen. Try reopening Fridgely." }
    }

    private func calculate(_ items: [FridgeItem], profile: UserProfile?, events: [StockLedgerEvent]) -> KitchenSnapshot {
        let kitchen = profile?.kitchen ?? Kitchen()
        let memory = profile?.memory ?? KitchenMemory()
        let targets = UserTargets(servings: kitchen.people, dailyKcal: kitchen.dailyKcal, dailyProtein: kitchen.dailyProtein,
                                  staples: kitchen.staples ?? [:], checkinHour: profile?.checkinHour ?? 18)
        let unavailable = Set(items.filter { $0.reserved || $0.claimedBy != nil }.map(\.id))
        return engine.calculate(batches: items.map(\.batch).sorted { $0.id < $1.id }, events: events,
                                recipes: memory.bookmarks.filter(kitchen.permits).map(\.spec), targets: targets,
                                unavailable: unavailable, now: .now, calendar: .current)
    }

    func matches(_ recipes: [RecipeSuggestion], items: [FridgeItem], servings: Int) -> [KitchenSnapshot.Match] {
        let batches = Dictionary(uniqueKeysWithValues: items.map { ($0.id, $0.batch) })
        return engine.rank(recipes.map(\.spec), queue: snapshot.expiryQueue.compactMap { batches[$0] },
                           lives: snapshot.life, servings: servings)
    }

    func groceries(for profile: UserProfile) -> [KitchenInsights.Suggestion] {
        let memory = profile.memory
        let manual = Set(memory.groceries.compactMap { IngredientCatalog.standard.id(for: $0.name) })
        let kitchen = profile.kitchen
        let auto = snapshot.groceries.compactMap { rule -> KitchenInsights.Suggestion? in
            let id = rule.catalogId
            guard let entry = engine.catalog.ingredients[id], let name = entry.names.first, kitchen.permits(name),
                  !manual.contains(id), memory.checkedRestocks?[id] != (rule.revision?.uuidString ?? "empty") else { return nil }
            return .init(name: name, reason: "Restock \(rule.quantity.formatted()) \(entry.unit.rawValue)")
        }
        return memory.groceries + auto
    }

    func checkOff(_ item: KitchenInsights.Suggestion, profile: UserProfile) {
        var memory = profile.memory
        memory.groceries.removeAll { $0.id == item.id }
        if let id = engine.catalog.id(for: item.name), let rule = snapshot.groceries.first(where: { $0.catalogId == id }) {
            var checks = memory.checkedRestocks ?? [:]
            checks[id] = rule.revision?.uuidString ?? "empty"
            memory.checkedRestocks = checks
        }
        profile.memory = memory
    }

    @discardableResult
    func perform(_ action: Action, in context: ModelContext) -> Bool {
        do { try dispatch(action, in: context); return true }
        catch { failure = "Couldn't save that change. Check your fridge and try again."; return false }
    }

    @discardableResult
    func dispatch(_ action: Action, in context: ModelContext) throws -> FridgeItem? {
        try load(context)
        guard let profile = try context.fetch(FetchDescriptor<UserProfile>()).first else { throw APIError.http(422) }
        try context.save()
        var current = Dictionary(uniqueKeysWithValues: try context.fetch(FetchDescriptor<FridgeItem>()).map { ($0.id, $0) })
        let now = Date.now
        var appended = [StockLedgerEvent]()
        var edited: FridgeItem?

        func previous(_ id: String) -> StockLedgerEvent? {
            appended.last { $0.batch.id == id } ?? history.last { $0.batch.id == id }
        }

        func append(_ event: StockLedgerEvent, shelf: ShelfState, remote: Bool = false) throws {
            let batch = event.batch
            guard event.previousId == previous(batch.id)?.id, batch.remainingQtyBase.isFinite,
                  batch.remainingQtyBase >= 0, batch.initialQtyBase >= batch.remainingQtyBase else { throw APIError.http(409) }
            var removed = [KitchenInsights.Suggestion]()
            if event.kind == .scanIn {
                var memory = profile.memory
                memory.groceries.removeAll { item in
                    guard item.id == batch.name.foodKey || engine.catalog.id(for: item.name) == batch.catalogId else { return false }
                    removed.append(item)
                    return true
                }
                profile.memory = memory
            } else if event.kind == .undo, let previousId = event.previousId {
                let record = try context.fetch(FetchDescriptor<LedgerRecord>(predicate: #Predicate { $0.id == previousId })).first
                if let data = record?.removedGroceries {
                    var memory = profile.memory
                    for item in try JSONDecoder().decode([KitchenInsights.Suggestion].self, from: data)
                        where !memory.groceries.contains(where: { $0.id == item.id }) { memory.groceries.append(item) }
                    profile.memory = memory
                }
            }
            context.insert(try LedgerRecord(event, sequence: history.count + appended.count, uploaded: remote, removed: removed))
            appended.append(event)
            var shelf = shelf
            if event.kind != .undo, let old = current[batch.id], (old.name, old.category) != (batch.name, batch.category) {
                shelf.produceConcern = nil
            }
            edited = write(batch, shelf: shelf, over: current[batch.id], at: now, in: context)
            current[batch.id] = edited
        }

        func change(_ batch: InventoryBatch, _ kind: StockLedgerEvent.Kind, shelf: ShelfState = .init(),
                    group: UUID = UUID(), consumed: Double = 0, wasted: Double = 0) throws {
            let prior = current[batch.id]?.batch
            let old = prior?.catalogId == batch.catalogId ? prior?.remainingQtyBase ?? 0 : 0
            let event = StockLedgerEvent(groupId: group, previousId: previous(batch.id)?.id, kind: kind, timestamp: now,
                                         batch: batch, deltaQtyBase: batch.remainingQtyBase - old,
                                         consumedBase: consumed, wastedBase: wasted)
            try append(event, shelf: shelf)
        }

        do {
            switch action {
            case .bootstrap:
                for item in current.values where previous(item.id) == nil {
                    let batch = item.batch
                    try append(StockLedgerEvent(groupId: UUID(), previousId: nil, kind: .manualScrub, timestamp: now,
                                                batch: batch, deltaQtyBase: batch.remainingQtyBase), shelf: item.shelf)
                }
            case let .remote(events, cursor):
                let known = Set(history.map(\.id))
                for event in events where !known.contains(event.id) {
                    try append(event, shelf: current[event.batch.id]?.shelf ?? ShelfState(), remote: true)
                }
                profile.inventoryCursor = cursor
            case let .edit(item, food, label):
                if let item, current[item.id] !== item { throw APIError.http(409) }
                let batch = InventoryBatch.make(id: item?.id ?? UUID().uuidString, food: food, label: label,
                                                previous: item?.batch, now: now)
                guard batch.remainingQtyBase > 0 else { throw APIError.http(422) }
                try change(batch, .manualScrub, shelf: item?.shelf ?? ShelfState())
                if item == nil { profile.memory.record(.init(kind: .add, foods: [batch.food], people: profile.kitchen.people)) }
            case .useOne(let item), .toss(let item), .move(let item, _), .reserve(let item), .open(let item):
                guard current[item.id] === item else { throw APIError.http(409) }
                var batch = item.batch, shelf = item.shelf
                switch action {
                case .move(_, let zone):
                    guard zone != batch.zone, item.freshness != .expired || batch.zone == .freezer else { throw APIError.http(422) }
                    batch.zone = zone
                    batch.zoneEnteredAt = now
                    try change(batch, .moved, shelf: shelf)
                case .reserve:
                    shelf.reservedUntil = item.reserved ? nil : Calendar.current.dateInterval(of: .day, for: now)?.end
                    try change(batch, .manualScrub, shelf: shelf)
                case .open:
                    guard batch.openedAt == nil else { throw APIError.http(409) }
                    batch.openedAt = now
                    try change(batch, .opened, shelf: shelf)
                default:
                    let toss: Bool
                    if case .toss = action { toss = true } else { toss = false }
                    guard toss || item.claimedBy == nil else { throw APIError.http(409) }
                    let amount = !toss && item.stockCount > 1 ? 1 : batch.remainingQtyBase
                    var used = batch
                    used.remainingQtyBase = amount
                    batch.remainingQtyBase -= amount
                    shelf.checkedAt = now
                    shelf.produceConcern = nil
                    try change(batch, toss ? .spoiled : .manualScrub, shelf: shelf,
                               consumed: toss ? 0 : amount, wasted: toss ? amount : 0)
                    profile.memory.record(.init(kind: toss ? .toss : .use, foods: [used.food], people: profile.kitchen.people))
                }
            case let .review(update, skipped, undo):
                let edits = try update.validate(current, profile: profile, excluding: skipped, undo: undo)
                if let plate = update.plate {
                    let id = update.batch
                    let existing = try context.fetch(FetchDescriptor<MealEntry>(predicate: #Predicate { $0.id == id })).first
                    if undo, let existing { context.delete(existing) }
                    else if !undo, existing == nil { context.insert(MealEntry(id: id, plate: plate, thumbnail: update.thumbnail)) }
                    else { throw APIError.http(409) }
                }
                for edit in edits {
                    let next = undo ? edit.before : edit.after
                    guard var batch = next?.batch ?? current[edit.id]?.batch else { throw APIError.http(409) }
                    if undo {
                        guard let last = previous(edit.id), last.groupId == update.batch, last.kind != .undo else { throw APIError.http(409) }
                    }
                    if next == nil { batch.remainingQtyBase = 0 }
                    let factor = engine.catalog.measure(batch.name, batch.unit).factor
                    let used = edit.activity.filter { $0.kind == .use }.reduce(0) { $0 + $1.quantity } * factor
                    let waste = edit.activity.filter { $0.kind == .toss }.reduce(0) { $0 + $1.quantity } * factor
                    let kind: StockLedgerEvent.Kind = update.source == .scanIn && edit.before != nil ? .manualScrub : update.source
                    try change(batch, undo ? .undo : waste > 0 ? .spoiled : kind, shelf: next?.shelf ?? ShelfState(),
                               group: update.batch, consumed: undo ? 0 : used, wasted: undo ? 0 : waste)
                }
                if let settings = update.settings {
                    profile.kitchen = undo ? settings.before : settings.after
                }
                if update.oldHour != update.newHour {
                    profile.checkinHour = undo ? update.oldHour : update.newHour
                    profile.kitchen.smartTiming = undo && update.wasSmart
                }
                update.learn(edits, profile: profile, undo: undo)
            }
            let next = calculate(Array(current.values), profile: profile, events: history + appended)
            try context.save()
            history.append(contentsOf: appended)
            snapshot = next
        } catch {
            context.rollback()
            throw error
        }
        if !appended.isEmpty, profile.inventoryOwner != nil {
            if case .remote = action { return edited }
            Task {
                do { try await InventorySync.run(in: context) }
                catch APIError.http(409) { failure = "Sync paused. Another device changed this grocery. Your local edits were kept." }
                catch APIError.unauthorized { failure = "Your changes are saved here. Reconnect inventory sync in Account." }
                catch { /* Pending events remain on disk until the next sync. */ }
            }
        }
        return edited
    }

    func reset(_ profile: UserProfile, in context: ModelContext) throws {
        do {
            for item in try context.fetch(FetchDescriptor<FridgeItem>()) { context.delete(item) }
            for record in try context.fetch(FetchDescriptor<LedgerRecord>()) { context.delete(record) }
            for meal in try context.fetch(FetchDescriptor<MealEntry>()) { context.delete(meal) }
            context.delete(profile)
            try context.save()
            history.removeAll()
            snapshot = calculate([], profile: nil, events: [])
        } catch {
            context.rollback()
            throw error
        }
    }
}
