import Foundation
import SwiftData

@Model
final class MealEntry {
    @Attribute(.unique) var id: UUID
    var date: Date
    var title: String
    // Retain legacy columns for lightweight migration, never reuse old model estimates.
    private var calories: Int = 0
    private var protein: Int = 0
    private var carbs: Int = 0
    private var fat: Int = 0
    private var portions: Data?
    var deducted: [String]
    @Attribute(.externalStorage) var thumbnail: Data?

    var nutrition: NutritionEstimate? {
        guard let portions, let parts = try? JSONDecoder().decode([RecipeSuggestion.Ingredient].self, from: portions) else { return nil }
        return NutritionEstimate.from(parts)
    }

    init(id: UUID, plate: PlateEstimate, thumbnail: Data?) {
        self.id = id
        date = .now
        title = plate.title
        portions = try? JSONEncoder().encode(plate.ingredients)
        deducted = plate.ingredients.map { "\($0.quantity.formatted()) \($0.unit) \($0.name)" }
        self.thumbnail = thumbnail
    }
}
