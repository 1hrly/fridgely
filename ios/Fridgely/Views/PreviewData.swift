#if DEBUG
import Foundation
import SwiftData

enum PreviewData {
    static let profile = UserProfile(name: "Rahul Sharma", age: 31, gender: .male, checkinHour: 18)
    static let container: ModelContainer = {
        let config = ModelConfiguration(isStoredInMemoryOnly: true)
        let container = try! ModelContainer(for: UserProfile.self, FridgeItem.self, MealEntry.self, LedgerRecord.self, configurations: config)
        let context = container.mainContext
        context.insert(profile)
        for (name, days) in [("Milk", 1), ("Spinach", -1), ("Apples", 5)] {
            let expiry = Calendar.current.date(byAdding: .day, value: days, to: .now)
            context.insert(FridgeItem(id: name, name: name, expiresAt: expiry))
        }
        return container
    }()
}
#endif
