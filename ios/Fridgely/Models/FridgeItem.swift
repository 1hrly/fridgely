import Foundation
import SwiftData

nonisolated struct ShelfState: Equatable {
    var frozenAt: Date?
    var reservedUntil: Date?
    var checkedAt: Date?
}

@Model
final class FridgeItem {
    @Attribute(.unique) var id: String
    var name: String
    var category: String?
    var quantity: Double?
    var unit: String?
    var expiresAt: Date?
    var updatedAt: Date
    var frozenAt: Date?
    var reservedUntil: Date?
    var checkedAt: Date?

    var shelf: ShelfState {
        get { ShelfState(frozenAt: frozenAt, reservedUntil: reservedUntil, checkedAt: checkedAt) }
        set {
            frozenAt = newValue.frozenAt
            reservedUntil = newValue.reservedUntil
            checkedAt = newValue.checkedAt
        }
    }

    var reserved: Bool { (reservedUntil ?? .distantPast) > .now }
    @MainActor var claimedBy: String? {
        let shared = Household.shared.state
        guard let claim = shared.claim(for: name) else { return nil }
        return claim.author == shared.me?.id ? "you" : shared.author(of: claim)
    }
    @MainActor var available: Bool { frozenAt == nil && !reserved && claimedBy == nil && freshness != .expired }

    func move(frozen: Bool) {
        guard frozen != (frozenAt != nil), !frozen || freshness != .expired else { return }
        frozenAt = frozen ? .now : nil
        updatedAt = .now
    }

    func toggleReservation() {
        reservedUntil = reserved ? nil : Calendar.current.dateInterval(of: .day, for: .now)?.end
        updatedAt = .now
    }

    var stockCount: Int { AssistantFood.stockCount(quantity: quantity, unit: unit) }

    var useLabel: String { stockCount > 1 ? "Use one" : "Used" }
    var tossLabel: String { stockCount > 1 ? "Toss all" : "Tossed" }

    func useOne(in context: ModelContext) {
        UserProfile.record(.use, food: food, amount: stockCount > 1 ? 1 : quantity, in: context)
        if stockCount > 1 {
            quantity = Double(stockCount - 1)
            updatedAt = .now
        } else {
            context.delete(self)
        }
    }

    func toss(in context: ModelContext) {
        UserProfile.record(.toss, food: food, in: context)
        context.delete(self)
    }

    var food: AssistantFood {
        AssistantFood(name: name, category: category, quantity: quantity, unit: unit,
                      expiry: expiresAt.map { $0.formatted(AssistantFood.dateFormat) })
    }

    init(id: String, name: String, category: String? = nil, quantity: Double? = nil, unit: String? = nil, expiresAt: Date? = nil, updatedAt: Date = .now) {
        self.id = id
        self.name = name
        self.category = category
        self.quantity = quantity
        self.unit = unit
        self.expiresAt = expiresAt
        self.updatedAt = updatedAt
    }
}

struct ItemDTO: Decodable, Sendable {
    let id: String
    let name: String
    let category: String?
    let quantity: Double?
    let unit: String?
    let expiresAt: Date?
    let updatedAt: Date
}
