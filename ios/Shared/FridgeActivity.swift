import ActivityKit
import AppIntents
import Foundation
import WidgetKit

nonisolated struct CookingTimer: Identifiable, Codable, Hashable, Sendable {
    let id: UUID
    let name: String
    let started: Date
    let end: Date

    init(name: String, seconds: Int, now: Date = .now) {
        id = UUID()
        self.name = name
        started = now
        end = now.addingTimeInterval(Double(seconds))
    }
}

nonisolated struct CookingAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        let step: Int
        let total: Int
        let instruction: String
        let timers: [CookingTimer]
    }
    let title: String
    let session: String
}

nonisolated struct ShoppingAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        let until: Date
        let requested: [String]
    }
    let shopper: String
    let nickname: String
}

nonisolated struct RequestGroceryIntent: LiveActivityIntent {
    static var title: LocalizedStringResource { "Request a grocery" }
    static var authenticationPolicy: IntentAuthenticationPolicy { .requiresAuthentication }
    @Parameter(title: "Grocery") var label: String
    @Parameter(title: "Shopper") var shopper: String
    init() {}
    init(_ label: String, shopper: String) {
        self.label = label
        self.shopper = shopper
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        #if !WIDGET_EXTENSION && !IPHONE_PREVIEW
        guard ["Eggs", "Milk"].contains(label),
              await Household.shared.send(.init(action: .buy, label: label, shopper: shopper))
        else { throw APIError.http(409) }
        #endif
        return .result()
    }
}

nonisolated struct FridgeSnapshot: Codable, Equatable {
    static let kind = "FridgelyShelf"
    static var store: UserDefaults? { UserDefaults(suiteName: "group.com.fridgely.app") }
    let name: String
    let amount: String
    let revision: String
    let expiry: Date?
    let ideas: [String]
    let validUntil: Date

    static var current: Self? {
        get {
            guard let data = store?.data(forKey: "shelf") else { return nil }
            return try? JSONDecoder().decode(Self.self, from: data)
        }
        set {
            guard current != newValue else { return }
            if let newValue {
                store?.set(try? JSONEncoder().encode(newValue), forKey: "shelf")
            } else { store?.removeObject(forKey: "shelf") }
            WidgetCenter.shared.reloadTimelines(ofKind: kind)
        }
    }
}

// LiveActivityIntent executes in the app process, never in a second SwiftData store.
nonisolated struct FinishGroceryIntent: LiveActivityIntent {
    static var title: LocalizedStringResource { "Finish this grocery" }
    static var authenticationPolicy: IntentAuthenticationPolicy { .requiresAuthentication }
    @Parameter(title: "Shelf revision") var revision: String
    init() {}
    init(_ revision: String) { self.revision = revision }

    @MainActor
    func perform() async throws -> some IntentResult {
        #if !WIDGET_EXTENSION && !IPHONE_PREVIEW
        try await Household.shared.checkClaimsForBackgroundAction()
        try await NotificationManager.shared.finishGrocery(revision)
        #endif
        return .result()
    }
}

nonisolated struct CookedIntent: LiveActivityIntent {
    static var title: LocalizedStringResource { "I cooked this" }
    static var authenticationPolicy: IntentAuthenticationPolicy { .requiresAuthentication }
    @Parameter(title: "Cooking session") var session: String
    init() {}
    init(_ session: String) { self.session = session }

    @MainActor
    func perform() async throws -> some IntentResult {
        #if !WIDGET_EXTENSION && !IPHONE_PREVIEW
        try await Household.shared.checkClaimsForBackgroundAction()
        CookActivity.confirm(session)
        #endif
        return .result()
    }
}
