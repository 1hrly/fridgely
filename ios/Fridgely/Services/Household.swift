import Foundation
import Observation

nonisolated struct HouseholdState: Decodable, Equatable, Sendable {
    struct Member: Decodable, Equatable, Identifiable, Sendable {
        let id: String
        let nickname: String
        let me: Int
        let shoppingUntil: Date?
        var shopping: Bool { (shoppingUntil ?? .distantPast) > .now }
    }
    struct Entry: Decodable, Equatable, Identifiable, Sendable {
        let id: String
        let label: String
        let kind: String
        let author: String?
        let expires: Date?
    }
    let members: [Member]
    let entries: [Entry]
    var me: Member? { members.first { $0.me == 1 } }
    var shoppers: String { members.filter { $0.me == 0 && $0.shopping }.map(\.nickname).joined(separator: ", ") }

    func author(of entry: Entry) -> String {
        members.first { $0.id == entry.author }?.nickname ?? "Housemate"
    }

    func claim(for name: String) -> Entry? {
        entries.first {
            $0.kind == "claim" && ($0.expires ?? .distantPast) > .now &&
                $0.label.caseInsensitiveCompare(name) == .orderedSame
        }
    }
}

nonisolated struct HouseholdChange: Encodable, Sendable {
    enum Action: String, Encodable, Sendable { case create, join, invite, leave, shopping, buy, claim, remove, report, block }
    let action: Action
    var nickname: String?
    var code: String?
    var label: String?
    var until: Int?
    var active: Bool?
    var id: String?
    var shopper: String?
    var kind: String?

    static func reserve(_ name: String) -> Self {
        let end = Calendar.current.dateInterval(of: .day, for: .now)?.end ?? .now
        return Self(action: .claim, label: name, until: Int(end.timeIntervalSince1970))
    }
}

@MainActor @Observable
final class Household {
    static let shared = Household()
    private(set) var state = HouseholdState(members: [], entries: [])
    private(set) var signedIn = false
    private(set) var busy = false
    private(set) var invite: String?
    var message = ""
    private static let offline = "Couldn't reach your shared kitchen. The list may be out of date."
    private var generation = 0

    private init() {
        #if !IPHONE_PREVIEW
        if !ProcessInfo.processInfo.arguments.contains("-uiTesting") {
            signedIn = KeychainStore.get(APIClient.householdKey) != nil
        }
        #endif
    }

    func signIn(_ identity: String, acceptedTerms: Bool) async {
        guard !busy, acceptedTerms else { return }
        busy = true
        defer { busy = false }
        let version = generation
        do {
            let token = try await APIClient.shared.signIn(identityToken: identity, scope: .household, terms: 1)
            guard version == generation else { return }
            KeychainStore.set(token, for: APIClient.householdKey)
            guard KeychainStore.get(APIClient.householdKey) != nil else { throw APIError.unauthorized }
            signedIn = true
            message = ""
            await refresh()
        } catch { message = "Can't connect your household. Try signing in again." }
    }

    func disconnect() {
        generation += 1
        KeychainStore.set(nil, for: APIClient.householdKey)
        state = HouseholdState(members: [], entries: [])
        ShoppingActivity.sync(state)
        signedIn = false
        invite = nil
        message = ""
    }

    func follow() async {
        while signedIn && !Task.isCancelled {
            if !busy { await refresh() }
            try? await Task.sleep(for: .seconds(12))
        }
    }

    @discardableResult
    func refresh() async -> Bool {
        guard signedIn else { return false }
        let version = generation
        do {
            let snapshot = try await APIClient.shared.household()
            guard version == generation, !Task.isCancelled else { return false }
            if message == Self.offline { message = "" }
            if snapshot != state {
                state = snapshot
                ShoppingActivity.sync(state)
                await NotificationManager.shared.refresh()
            } else if let id = ShoppingActivity.current, !snapshot.members.contains(where: { $0.id == id && $0.shopping }) {
                ShoppingActivity.sync(snapshot)
            }
            return true
        } catch {
            guard version == generation, !Task.isCancelled else { return false }
            report(error)
            return false
        }
    }

    func checkClaimsForBackgroundAction() async throws {
        // An App Intent can cold-launch before the dashboard starts polling.
        if signedIn {
            guard !busy, await refresh() else { throw APIError.http(409) }
        }
    }

    @discardableResult
    func send(_ change: HouseholdChange) async -> Bool {
        guard signedIn, !busy else { return false }
        busy = true
        message = ""
        generation += 1
        let version = generation
        defer { busy = false }
        do {
            let code = try await APIClient.shared.share(change)
            guard version == generation else { return false }
            if change.action == .invite { invite = code }
            if change.action == .block {
                // Don't wait for a second round-trip to hide content or end an activity.
                state = HouseholdState(members: state.members.filter { $0.id != change.id },
                                       entries: state.entries.filter { $0.author != change.id })
                ShoppingActivity.sync(state)
                await NotificationManager.shared.refresh()
            }
            if change.action == .report { message = "Report received. Thank you for letting us know." }
            if change.action == .leave {
                disconnect()
                await NotificationManager.shared.refresh()
            } else { await refresh() }
            Haptics.confirm()
            return true
        } catch {
            guard version == generation else { return false }
            report(error)
            return false
        }
    }

    private func report(_ error: Error) {
        switch error {
        case APIError.unauthorized:
            disconnect()
            message = "Sign in again to reconnect your shared kitchen."
        case APIError.http(409):
            message = "Check the invite, duplicate items or existing claims. Pull down to refresh."
        case APIError.http(403):
            message = "Use a plain nickname or grocery name without links or offensive language."
        case APIError.http(429):
            message = "Too many reports. Please try again in a minute."
        default: message = Self.offline
        }
    }
}
