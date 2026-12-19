import Foundation
import SwiftData

@Model
final class MealEntry {
    @Attribute(.unique) var id: UUID
    var date: Date
    var title: String
    var calories: Int
    var protein: Int
    var carbs: Int
    var fat: Int
    var deducted: [String]
    @Attribute(.externalStorage) var thumbnail: Data?

    var nutrition: NutritionEstimate {
        NutritionEstimate(calories: calories, protein: protein, carbs: carbs, fat: fat)
    }

    init(id: UUID, plate: PlateEstimate, thumbnail: Data?) {
        self.id = id
        date = .now
        title = plate.title
        calories = plate.nutrition.calories
        protein = plate.nutrition.protein
        carbs = plate.nutrition.carbs
        fat = plate.nutrition.fat
        deducted = plate.ingredients.map { "\($0.quantity.formatted()) \($0.unit) \($0.name)" }
        self.thumbnail = thumbnail
    }
}
