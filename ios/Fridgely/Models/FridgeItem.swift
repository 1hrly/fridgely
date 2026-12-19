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
