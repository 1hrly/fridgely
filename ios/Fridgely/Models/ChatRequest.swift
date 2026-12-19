import Foundation

nonisolated struct ChatTurn: Encodable, Sendable {
    enum Outcome: String, Encodable, Sendable {
        case applied, partial, discarded, undone
    }

    let question: String
    let answer: String
    var outcome: Outcome?
}

// A fresh, allowlisted snapshot for each turn. Never encode UserProfile or KitchenMemory.
nonisolated struct ChatRequest: Encodable, Sendable {
    struct Profile: Encodable, Sendable {
        let age: Int?
        let gender: String?
        let checkinHour: Int
        let checkinMinutes: Int
        let remindersEnabled: Bool
        let smartTiming: Bool
        let recipeAlerts: Bool
        let freshness: FreshnessMode
        let kitchen: RecipeBrief
    }

    enum ReplyStyle: String, Encodable, CaseIterable, Sendable {
        case brief, balanced, steps
    }

    let replyStyle: ReplyStyle
    let today: String
    let message: String
    let profile: Profile
    let inventory: [AssistantFood]
    let expired: [Int]
    let includeActivity = true
    let includeKitchenEdits = true
    var history: [ChatTurn]

    @MainActor init(message: String, history: [ChatTurn], user: UserProfile, inventory: [AssistantFood],
                    expired: [Int], energy: CookingEnergy, replyStyle: ReplyStyle = .balanced, now: Date = .now) {
        self.replyStyle = replyStyle
        self.message = message
        self.history = Array(history.suffix(6))
        today = now.formatted(AssistantFood.dateFormat)
        self.inventory = inventory
        self.expired = expired
        let kitchen = user.kitchen
        let memory = user.memory
        profile = Profile(
            age: (13...100).contains(user.age) ? user.age : nil,
            gender: user.gender == .undisclosed ? nil : user.gender.rawValue,
            checkinHour: user.checkinHour,
            checkinMinutes: kitchen.smartTiming ? memory.decisionMinutes(on: now, fallback: user.checkinHour) : user.checkinHour * 60,
            remindersEnabled: user.remindersEnabled, smartTiming: kitchen.smartTiming,
            recipeAlerts: kitchen.recipeAlerts, freshness: kitchen.freshness,
            kitchen: RecipeBrief(kitchen: kitchen, memory: memory, stock: inventory, mood: nil,
                                 energy: energy, weather: nil, now: now)
        )
    }
}
