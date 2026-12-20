import Foundation

/// Whole fruit only. FoodKeeper v128 Product IDs, with weeks converted to days.
/// See README for the pinned source, exceptions and temperature assumptions.
nonisolated struct FruitStorage: Sendable {
    let id: Int
    let counter: ClosedRange<Int>?
    let fridge: ClosedRange<Int>?
    let ripeOnly: Bool
    var whole: Bool { fridge != nil }

    private static let rules: [String: FruitStorage] = {
        var result = [String: FruitStorage]()
        func add(_ id: Int, _ names: String, _ counter: ClosedRange<Int>?, _ fridge: ClosedRange<Int>, ripe: Bool = false) {
            let rule = FruitStorage(id: id, counter: counter, fridge: fridge, ripeOnly: ripe)
            for name in names.components(separatedBy: ",") {
                result[name] = rule
                let plural = name.hasSuffix("ry") ? String(name.dropLast()) + "ies" :
                    name.hasSuffix("ch") ? name + "es" : name + "s"
                result[plural] = rule
            }
        }
        add(248, "apple", 21...21, 28...42)
        add(249, "apricot", nil, 2...5, ripe: true)
        add(250, "avocado", nil, 3...4, ripe: true)
        // Texas HHS, Food Safety Tips, chart 2 supplies the pantry interval.
        add(251, "banana", 2...3, 3...3, ripe: true)
        add(252, "gooseberry,lychee", nil, 7...7)
        add(253, "blackberry,boysenberry,currant", nil, 3...6)
        add(254, "blueberry", nil, 7...14)
        add(255, "cherimoya", nil, 4...4, ripe: true)
        add(256, "lemon,lime,orange,grapefruit,tangerine,clementine,citrus fruit", 10...10, 10...21)
        add(258, "coconut", 7...7, 14...21)
        add(261, "grape", 1...1, 7...7)
        add(262, "guava", nil, 2...4, ripe: true)
        add(263, "kiwi,kiwi fruit,kiwifruit", nil, 3...6, ripe: true)
        add(265, "papaya,mango,feijoa,passionfruit,passion fruit", 3...5, 7...7)
        add(266, "peach,nectarine,plum,pear,sapote", 1...2, 3...5, ripe: true)
        add(267, "pineapple", 1...2, 5...7, ripe: true)
        add(268, "plantain", 1...2, 3...5, ripe: true)
        add(414, "kumquat", nil, 21...21, ripe: true)
        add(478, "star fruit,starfruit", 7...7, 7...14)
        add(479, "prickly pear", 2...5, 7...14)
        add(480, "dragon fruit,dragonfruit,pitaya", 2...5, 14...21)
        add(481, "strawberry", nil, 2...3)
        add(482, "raspberry", nil, 2...3)
        add(483, "cherry", nil, 2...3)
        add(495, "watermelon", 1...2, 3...4)
        add(496, "cantaloupe", 2...4, 5...15)
        add(497, "honeydew,honeydew melon", 2...7, 3...4)
        result["mangoes"] = result["mango"]
        return result
    }()

    static func match(_ name: String) -> FruitStorage? {
        let words = name.lowercased().split(whereSeparator: { $0.isWhitespace || $0 == "-" })
        let fruit = words.drop(while: { ["whole", "fresh", "organic", "red", "green", "yellow", "black", "seedless", "ripe"].contains($0) })
        if let rule = rules[fruit.joined(separator: " ")] { return rule }
        // Block a looser downloaded last-word match for processed or ambiguous fruit.
        if words.last.map({ rules[String($0)] != nil }) == true || ["berries", "berry", "fruit", "melon", "melons"].contains(words.joined(separator: " ")) {
            return FruitStorage(id: 0, counter: nil, fridge: nil, ripeOnly: false)
        }
        return nil
    }

    func estimate(_ batch: InventoryBatch) -> Date? {
        guard whole, batch.openedAt == nil, batch.zone != .freezer,
              let days = batch.zone == .fridge ? fridge : counter else { return nil }
        // Moving between shelves must not reset the age of a piece of fruit.
        return batch.addedAt.addingTimeInterval(Double(days.lowerBound) * 86_400)
    }

    var guidance: String {
        func duration(_ days: ClosedRange<Int>) -> String {
            let low = days.lowerBound, high = days.upperBound
            return low == high ? (low == 1 ? "1 day" : "\(low) days") : "\(low)–\(high) days"
        }
        guard let fridge else { return "No whole fruit estimate" }
        let room = counter.map(duration) ?? (ripeOnly ? "until ripe" : "no estimate")
        let stage = ripeOnly && id != 251 && counter != nil ? " once ripe" : ""
        let note = id == 251 ? " Ripen at room temperature first. Below 13 °C the peel can darken from chilling alone." : ""
        return "Room temperature · \(room)\(stage)\nFridge at 4 °C · \(duration(fridge))\(ripeOnly ? " once ripe" : "")\(note)"
    }
}

nonisolated extension InventoryBatch {
    var wholeFruit: FruitStorage? {
        guard openedAt == nil, zone != .freezer, let fruit = FruitStorage.match(name), fruit.whole else { return nil }
        return fruit
    }

    var fruitCheck: String? {
        guard let fruit = wholeFruit else { return nil }
        if visualRipenessScore >= 0.8 { return "Check now · looks very ripe" }
        if fruit.ripeOnly && zone == .fridge { return "If ripe · fridge at 4 °C" }
        return zone == .fridge ? "Fridge at 4 °C" : "Room temperature"
    }
}
