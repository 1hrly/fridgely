import SwiftData

enum InventorySync {
    static var isConnected: Bool { KeychainStore.get(APIClient.tokenKey) != nil }

    static func run(in context: ModelContext) async throws {
        guard isConnected else { return }
        let remote = try await APIClient.shared.items()
        let shelves = Dictionary(uniqueKeysWithValues: try context.fetch(FetchDescriptor<FridgeItem>()).map { ($0.id, $0.shelf) })
        try context.delete(model: FridgeItem.self)
        for dto in remote {
            let item = FridgeItem(id: dto.id, name: dto.name, category: dto.category, quantity: dto.quantity,
                                  unit: dto.unit, expiresAt: dto.expiresAt, updatedAt: dto.updatedAt)
            if let shelf = shelves[dto.id] { item.shelf = shelf }
            context.insert(item)
        }
    }
}
