import SwiftUI

enum GroceryIcon {
    // The artwork table compares hundreds of names, and every row asks again on each render.
    private static let matches = ValueMemo<String, ImageResource>(limit: 1024)

    static func image(for name: String, category: String? = nil) -> ImageResource {
        matches.value(for: "\(category ?? "")\u{1F}\(name)") { match(name, category: category) }
    }

    private static func match(_ name: String, category: String?) -> ImageResource {
        // Prefer the food over its flavour ("strawberry yogurt") and match whole words
        // so that "pineapple", "eggplant" and "buttermilk" keep their own silhouettes.
        let words = name.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "en_US_POSIX"))
            .lowercased().split { !$0.isLetter }
        if words.suffix(2) == ["ice", "cream"] { return .iconIceCream }
        // Work backwards so the final product wins over an earlier flavour.
        for end in words.indices.reversed() {
            let first = max(0, end + 1 - GroceryArtwork.maxWords)
            for start in first...end {
                if let image = GroceryArtwork.image(words[start...end].joined(separator: " ")) { return image }
            }
            if let image = ingredient(words[end]) { return image }
        }
        return self.category(category)
    }

    static func category(_ category: String?) -> ImageResource {
        switch category?.lowercased() {
        case "produce", "vegetables", "vegetable", "veggies": .iconCarrot
        case "fruit", "fruits": .iconApple
        case "dairy": .iconMilk
        case "meat & fish", "fish", "seafood": .iconFish
        case "meat", "protein": .iconSteak
        case "leftovers", "prepared", "cooked": .iconLeftovers
        case "water": .iconWater
        case "beverages", "drinks": .iconJuice
        case "bakery", "bread": .iconBread
        case "grains": .iconRice
        case "condiments", "sauces": .iconJar
        default: .iconBasket
        }
    }

    private static func ingredient(_ word: Substring) -> ImageResource? {
        switch word {
        case "apple", "apples": .iconApple
        case "pear", "pears": .iconPear
        case "strawberry", "strawberries", "berries", "raspberries": .iconStrawberry
        case "blueberry", "blueberries", "blackberries": .iconBlueberries
        case "grape", "grapes": .iconGrapes
        case "banana", "bananas", "plantain", "plantains": .iconBanana
        case "mango", "mangoes", "mangos": .iconMango
        case "pineapple", "pineapples": .iconPineapple
        case "kiwi", "kiwis", "kiwifruit": .iconKiwi
        case "cherry", "cherries": .iconCherries
        case "peach", "peaches", "nectarine", "apricot", "apricots": .iconPeach
        case "lemon", "lemons", "lime", "limes": .iconLemon
        case "orange", "oranges", "clementines", "mandarins", "tangerines": .iconOrange
        case "watermelon", "watermelons", "melon", "melons": .iconWatermelon
        case "avocado", "avocados", "guacamole": .iconAvocado
        case "carrot", "carrots": .iconCarrot
        case "tomato", "tomatoes": .iconTomato
        case "spinach", "kale", "lettuce", "greens", "salad", "cabbage", "arugula", "palak",
             "coriander", "basil", "mint", "parsley", "cilantro", "herbs": .iconGreens
        case "broccoli", "cauliflower": .iconBroccoli
        case "pepper", "peppers", "capsicum", "chilli", "chillies", "chili": .iconPepper
        case "onion", "onions", "shallots": .iconOnion
        case "garlic": .iconGarlic
        case "potato", "potatoes", "yam", "yams": .iconPotato
        case "pea", "peas": .iconPeas
        case "mushroom", "mushrooms": .iconMushroom
        case "cucumber", "cucumbers", "zucchini", "courgette": .iconCucumber
        case "eggplant", "eggplants", "aubergine", "brinjal": .iconEggplant
        case "corn", "sweetcorn", "maize": .iconCorn
        case "pumpkin", "pumpkins", "squash": .iconPumpkin
        case "egg", "eggs": .iconEggs
        case "milk", "buttermilk", "cream": .iconMilk
        case "yoghurt", "yogurt", "yoghurts", "yogurts", "curd", "dahi": .iconYogurt
        case "butter", "margarine": .iconButter
        case "cheese", "cheddar", "parmesan", "mozzarella", "feta": .iconCheese
        case "tofu", "paneer": .iconTofu
        case "fish", "salmon", "tuna", "cod", "trout", "tilapia", "sardines": .iconFish
        case "chicken", "poultry", "drumsticks", "turkey", "wings": .iconChicken
        case "shrimp", "prawns", "prawn": .iconShrimp
        case "steak", "beef", "lamb", "pork", "ham", "bacon", "meat", "mutton": .iconSteak
        case "bread", "loaf", "toast", "sourdough", "sandwich", "buns": .iconBread
        case "rice", "quinoa", "oats", "biryani": .iconRice
        case "pasta", "penne", "spaghetti", "macaroni", "noodles": .iconPasta
        case "beans", "chickpeas", "lentils", "dal", "rajma": .iconBeans
        case "soup", "broth", "curry", "stew": .iconSoup
        case "pizza": .iconPizza
        case "cake", "cheesecake", "pastry": .iconCake
        case "chocolate", "chocolates": .iconChocolate
        case "icecream", "gelato": .iconIceCream
        case "jam", "sauce", "salsa", "honey", "pickles", "ketchup", "mayo", "mustard": .iconJar
        case "juice", "lemonade", "smoothie", "soda", "cola", "lassi": .iconJuice
        case "water": .iconWater
        case "coffee", "tea", "chai": .iconCoffee
        case "leftovers": .iconLeftovers
        default: nil
        }
    }
}
