import Foundation
import SwiftData

enum Gender: String, Codable, CaseIterable, Identifiable {
    case female, male, nonBinary, undisclosed

    var id: Self { self }

    var label: String {
        switch self {
        case .female: "Female"
        case .male: "Male"
        case .nonBinary: "Non-binary"
        case .undisclosed: "Prefer not to say"
        }
    }
}

@Model
final class UserProfile {
    var name: String
    var age: Int
    var gender: Gender
    var checkinHour: Int
    var remindersEnabled: Bool = true
    var aiConsentVersion: Int = 0
    var createdAt: Date
    // Optional attributes keep existing profiles eligible for lightweight migration.
    private var kitchenData: Data?
    private var memoryData: Data?

    var kitchen: Kitchen {
        get { kitchenData.flatMap { try? JSONDecoder().decode(Kitchen.self, from: $0) } ?? Kitchen() }
        set { kitchenData = try? JSONEncoder().encode(newValue) }
    }

    var memory: KitchenMemory {
        get { memoryData.flatMap { try? JSONDecoder().decode(KitchenMemory.self, from: $0) } ?? KitchenMemory() }
        set { memoryData = try? JSONEncoder().encode(newValue) }
    }

    static func record(_ kind: KitchenEvent.Kind, food: AssistantFood, amount: Double? = nil, in context: ModelContext) {
        guard let profile = try? context.fetch(FetchDescriptor<UserProfile>()).first else { return }
        let entry = AssistantFood(name: food.name, category: food.category, quantity: amount ?? food.quantity,
                                  unit: food.unit, expiry: food.expiry)
        profile.memory.record(KitchenEvent(kind: kind, foods: [entry], people: profile.kitchen.people))
    }

    init(name: String, age: Int, gender: Gender, checkinHour: Int, createdAt: Date = .now) {
        self.name = name
        self.age = age
        self.gender = gender
        self.checkinHour = checkinHour
        self.createdAt = createdAt
    }

    var initials: String {
        name.isEmpty ? "F" : name.split(separator: " ").prefix(2).compactMap(\.first).map(String.init).joined().uppercased()
    }

    var checkinTimeLabel: String {
        guard kitchen.smartTiming else { return Self.label(forHour: checkinHour) }
        let minutes = memory.decisionMinutes(on: .now, fallback: checkinHour)
        let date = Calendar.current.date(from: DateComponents(hour: minutes / 60, minute: minutes % 60)) ?? .now
        return date.formatted(date: .omitted, time: .shortened)
    }

    static func label(forHour hour: Int) -> String {
        let date = Calendar.current.date(from: DateComponents(hour: hour)) ?? .now
        return date.formatted(date: .omitted, time: .shortened)
    }
}

// A different provider or a material change to the data shared requires a new opt-in.
nonisolated struct AIConsent: Sendable {
    static let version = 1

    @MainActor init(_ profile: UserProfile) throws {
        guard profile.aiConsentVersion == Self.version else { throw APIError.permissionRequired }
    }
}
