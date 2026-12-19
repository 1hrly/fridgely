import Foundation
import SwiftData

@Model
final class FridgeItem {
    @Attribute(.unique) var id: String
    var name: String
    var category: String?
    var quantity: Double?
    var unit: String?
    var expiresAt: Date?
    var updatedAt: Date

    var stockCount: Int { AssistantFood.stockCount(quantity: quantity, unit: unit) }

    var useLabel: String { stockCount > 1 ? "Use one" : "Used" }
    var tossLabel: String { stockCount > 1 ? "Toss all" : "Tossed" }

    func useOne(in context: ModelContext) {
        if stockCount > 1 {
            quantity = Double(stockCount - 1)
            updatedAt = .now
        } else {
            context.delete(self)
        }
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

enum ItemAction: String, Codable, CaseIterable, Sendable {
    case used, still, tossed
}
