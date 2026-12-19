import Foundation
import SwiftData

@MainActor
enum InventorySync {
    private static var running = false
    private static var requested = false

    static var isConnected: Bool {
        #if IPHONE_PREVIEW
        false
        #else
        !ProcessInfo.processInfo.arguments.contains("-uiTesting") &&
            ProcessInfo.processInfo.environment["XCODE_RUNNING_FOR_PREVIEWS"] != "1" &&
            KeychainStore.get(APIClient.tokenKey) != nil
        #endif
    }

    static func connect(_ identity: String, profile: UserProfile, in context: ModelContext) async throws {
        let session = try await APIClient.shared.signIn(identityToken: identity, scope: .inventory)
        let page = try await APIClient.shared.events(after: profile.inventoryCursor ?? 0, session: session)
        guard profile.modelContext === context, profile.inventoryOwner == nil || profile.inventoryOwner == page.owner
        else { throw APIError.http(409) }
        profile.inventoryOwner = page.owner
        try context.save()
        KeychainStore.set(session, for: APIClient.tokenKey)
        guard isConnected else { throw APIError.unauthorized }
        try await run(in: context)
    }

    static func run(in context: ModelContext) async throws {
        guard isConnected, let token = KeychainStore.get(APIClient.tokenKey),
              let profile = try context.fetch(FetchDescriptor<UserProfile>()).first,
              let owner = profile.inventoryOwner else { return }
        guard !running else { requested = true; return }
        running = true
        defer { running = false }
        func checkAccount() throws {
            guard profile.modelContext === context, profile.inventoryOwner == owner,
                  KeychainStore.get(APIClient.tokenKey) == token else { throw CancellationError() }
        }
        do {
            repeat {
                requested = false
                var cursor = profile.inventoryCursor ?? 0
                var incoming = [StockLedgerEvent]()
                while true {
                    let page = try await APIClient.shared.events(after: cursor, session: token)
                    try checkAccount()
                    guard page.owner == owner else { throw APIError.http(409) }
                    incoming += page.events
                    cursor = page.cursor
                    if !page.more { break }
                }
                if !incoming.isEmpty {
                    try KitchenStore.shared.dispatch(.remote(incoming, cursor: cursor), in: context)
                }
                // Keep every reviewed meal together, even at a request boundary.
                var pending = FetchDescriptor<LedgerRecord>(predicate: #Predicate { !$0.uploaded },
                                                           sortBy: [SortDescriptor(\.sequence)])
                pending.fetchLimit = 41
                while true {
                    let records = try context.fetch(pending)
                    if records.isEmpty { break }
                    var events = try records.map { try $0.event() }
                    if events.count > 40, let last = events.last {
                        while events.last?.groupId == last.groupId { events.removeLast() }
                    }
                    guard !events.isEmpty else { throw APIError.http(413) }
                    try await APIClient.shared.upload(events, session: token)
                    try checkAccount()
                    for record in records.prefix(events.count) { record.uploaded = true }
                    do { try context.save() }
                    catch {
                        for record in records.prefix(events.count) { record.uploaded = false }
                        throw error
                    }
                }
            } while requested
        } catch APIError.unauthorized {
            if KeychainStore.get(APIClient.tokenKey) == token { KeychainStore.set(nil, for: APIClient.tokenKey) }
            throw APIError.unauthorized
        }
    }
}
