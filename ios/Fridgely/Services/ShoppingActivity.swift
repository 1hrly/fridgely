import ActivityKit
import Foundation

@MainActor
enum ShoppingActivity {
    static var current: String? { Activity<ShoppingAttributes>.activities.first?.attributes.shopper }

    @discardableResult
    static func sync(_ state: HouseholdState, start: String? = nil) -> Bool {
        #if !IPHONE_PREVIEW
        guard !ProcessInfo.processInfo.arguments.contains("-uiTesting") else { return false }
        let sessions = Activity<ShoppingAttributes>.activities
        let id = start ?? sessions.first?.attributes.shopper
        let shopper = state.members.first { $0.id == id && $0.me == 0 && $0.shopping }
        for old in sessions where old.attributes.shopper != shopper?.id {
            Task { [id = old.id] in await Activity<ShoppingAttributes>.endImmediately(id: id) }
        }
        guard let shopper, let until = shopper.shoppingUntil else { return false }
        let requested = state.entries.filter { $0.kind == "buy" }.map { $0.label.lowercased() }
        let content = ActivityContent(state: ShoppingAttributes.ContentState(
            until: until, requested: requested.filter { ["eggs", "milk"].contains($0) }), staleDate: until)
        if let active = sessions.first(where: { $0.attributes.shopper == shopper.id }) {
            Task { [id = active.id] in await Activity<ShoppingAttributes>.update(id: id, content: content) }
        } else if start != nil, ActivityAuthorizationInfo().areActivitiesEnabled {
            let attributes = ShoppingAttributes(shopper: shopper.id, nickname: shopper.nickname)
            return (try? Activity.request(attributes: attributes, content: content, pushType: nil)) != nil
        } else { return false }
        return true
        #else
        return false
        #endif
    }
}
