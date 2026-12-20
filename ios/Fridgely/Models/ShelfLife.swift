import Foundation
import Synchronization

/// Reference storage times from USDA FSIS FoodKeeper (CC0), served by the Worker at `GET /shelf-life`.
/// Durations are hours at a home fridge (4 °C), freezer (-18 °C) or pantry. They describe quality, not safety.
nonisolated struct ShelfLifeTable: Codable, Sendable {
    struct Range: Codable, Sendable {
        let min: Double
        let max: Double
    }
    struct Source: Codable, Sendable {
        let name: String
        let license: String
        let url: String
        let fridgeC: Double
        let freezerC: Double
    }
    struct Food: Codable, Sendable {
        let id: Int
        let name: String
        let subtitle: String?
        let category: String?
        let keywords: [String]
        let pantry: Range?
        let pantryOpened: Range?
        let fridge: Range?
        let fridgeOpened: Range?
        let freezer: Range?
        let tips: String?

        /// The conservative end of the range, so an estimate never runs past the reference.
        func hours(in zone: InventoryBatch.Zone, opened: Bool) -> Double? {
            switch zone {
            case .fridge: (opened ? fridgeOpened ?? fridge : fridge)?.min
            case .freezer: freezer?.min
            case .pantry: (opened ? pantryOpened ?? pantry : pantry)?.min
            }
        }
    }
    let version: String
    let source: Source?
    let foods: [Food]
}

/// Matches grocery names to FoodKeeper rows by the full name, then the last word ("quail eggs" → eggs).
/// Several rows can share a word ("garlic" fresh vs. jarred), so candidates are ranked: a name match beats a
/// keyword, fresh categories and plain or whole subtitles win, processed forms lose unless asked for, and each
/// other word of the grocery found in the row counts. The best row is used even without a time for the zone:
/// switching variants to find one (plain milk → ultra-pasteurized) would overstate the date.
/// Checked against FoodKeeper v128 on 2026-12-20 with common scan names; see instructions.md.
nonisolated struct ShelfLifeIndex: Sendable {
    private struct Entry: Sendable {
        let food: ShelfLifeTable.Food
        let order: Int
        let words: Set<String>
        /// The row's words as written, for colors: "white eggs" must not pick raw egg "whites"
        /// (2 days) over eggs in shell (3 weeks).
        let rawWords: Set<String>
        let fresh: Bool
        let plain: Bool
        let processed: Bool
    }
    private static let processedWords: Set<String> = [
        "dried", "dry", "canned", "commercial", "jar", "jars", "homemade", "cooked", "frozen", "mix",
        "pie", "pies", "sauce", "juice", "flavor", "powder", "pickled", "smoked", "stuffed", "roasted", "breaded", "processed",
    ]
    private static let colorWords: Set<String> = ["white", "brown", "red", "green", "yellow", "black", "purple"]
    private let names: [String: [Entry]]
    private let keywords: [String: [Entry]]

    init(_ table: ShelfLifeTable) {
        var names = [String: [Entry]](), keywords = [String: [Entry]]()
        for (order, food) in table.foods.enumerated() {
            let subtitle = Self.normalized(food.subtitle ?? "")
            let text = Self.normalized(food.name + " " + subtitle).split(separator: " ").map(String.init)
            let subtitleWords = Set(subtitle.split(separator: " ").map(String.init))
            let entry = Entry(food: food, order: order, words: Set(text.flatMap(Self.forms)), rawWords: Set(text),
                              fresh: food.category?.contains("Fresh") == true,
                              plain: subtitle.isEmpty || !subtitleWords.isDisjoint(with: ["fresh", "whole"]),
                              processed: !Self.processedWords.isDisjoint(with: text))
            for key in Self.forms(food.name) { names[key, default: []].append(entry) }
            for word in [food.name] + food.keywords {
                for key in Self.forms(word) { keywords[key, default: []].append(entry) }
            }
        }
        self.names = names
        self.keywords = keywords
    }

    /// Regional and British names for foods FoodKeeper lists under US names. Each target was checked
    /// against FoodKeeper v128. Only the same food: never a substitute with a different keeping time.
    static let aliases: [String: String] = [
        "coriander": "cilantro", "coriander leaves": "cilantro", "dhania": "cilantro",
        "capsicum": "peppers", "shimla mirch": "peppers",
        "curd": "yogurt", "dahi": "yogurt",
        "brinjal": "eggplant", "aubergine": "eggplant", "baingan": "eggplant",
        "ladyfinger": "okra", "lady finger": "okra", "ladies finger": "okra", "bhindi": "okra",
        "courgette": "zucchini", "rocket": "arugula", "beetroot": "beets",
        "prawn": "shrimp", "prawns": "shrimp", "palak": "spinach", "aloo": "potatoes",
        "gobi": "cauliflower", "phool gobi": "cauliflower", "mooli": "radishes", "gajar": "carrots",
        "kheera": "cucumbers", "mutton": "lamb", "scallion": "spring onions", "scallions": "spring onions",
    ]
    /// Whole names only, so "fatty fish" or "cooked fish" keep their own rows. Plain fish is fresh fish
    /// (1–2 days), not FoodKeeper's frozen breaded or thawed rows.
    static let wholeNameAliases: [String: String] = ["fish": "lean fish", "white fish": "lean fish", "whitefish": "lean fish"]

    func food(named name: String) -> ShelfLifeTable.Food? {
        var full = Self.normalized(name)
        guard !full.isEmpty else { return nil }
        if let alias = Self.aliases[full] ?? Self.wholeNameAliases[full] {
            full = alias
        } else if let last = full.split(separator: " ").last, let alias = Self.aliases[String(last)] {
            full = String(full.dropLast(last.count)) + alias
        }
        let query = full.split(separator: " ").map(String.init)
        let wantsProcessed = !Self.processedWords.isDisjoint(with: query)
        func score(_ entry: Entry, byName: Bool) -> Int {
            var total = byName ? 4 : 0
            if entry.fresh { total += 2 }
            if entry.plain { total += 1 }
            if entry.processed && !wantsProcessed { total -= 3 }
            // A color only counts as the row writes it: "white" eggs are not egg "whites".
            total += 2 * query.enumerated().filter { i, word in
                let describing = i < query.count - 1 && Self.colorWords.contains(word)
                return !(describing ? entry.rawWords : entry.words).isDisjoint(with: Self.forms(word))
            }.count
            return total
        }
        var fallback: ShelfLifeTable.Food?
        for key in [full, query.last ?? full] {
            var best: (score: Int, entry: Entry, byName: Bool)?
            for form in Self.forms(key) {
                for (entries, byName) in [(names[form] ?? [], true), (keywords[form] ?? [], false)] {
                    for entry in entries {
                        let value = score(entry, byName: byName)
                        if best == nil || value > best!.score || (value == best!.score && entry.order < best!.entry.order) {
                            best = (value, entry, byName)
                        }
                    }
                }
            }
            guard let best else { continue }
            // A keyword on a processed row ("red peppers" on jarred roasted peppers, 4 months) must not
            // beat a fresh row named for the food itself (peppers, 4 days). A processed row named so still
            // wins, and without such a row the processed match stays rather than a looser one (black beans → sprouts).
            if key == full, key != query.last, !best.byName, best.entry.processed, !wantsProcessed {
                fallback = best.entry.food
                continue
            }
            if let fallback, !best.byName || !best.entry.fresh { return fallback }
            return best.entry.food
        }
        return fallback
    }

    static func normalized(_ text: String) -> String {
        text.lowercased().components(separatedBy: CharacterSet.letters.union(.whitespaces).inverted).joined()
            .split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    /// The word itself plus a simple singular ("berries" → berry, "tomatoes" → tomato, "apples" → apple).
    static func forms(_ text: String) -> [String] {
        let word = normalized(text)
        if word.hasSuffix("ies"), word.count > 4 { return [word, String(word.dropLast(3)) + "y"] }
        if word.hasSuffix("oes") { return [word, String(word.dropLast(2))] }
        if word.hasSuffix("s"), !word.hasSuffix("ss"), word.count > 3 { return [word, String(word.dropLast())] }
        return [word]
    }
}

/// Keeps the last downloaded table on disk so dates work offline, and refreshes at most daily.
nonisolated final class ShelfLifeStore: Sendable {
    static let shared = ShelfLifeStore()

    private struct State {
        var table: ShelfLifeTable?
        var etag: String?
        var checked: Date?
        var index: ShelfLifeIndex?
    }
    private let state = Mutex(State())
    private let file = URL.applicationSupportDirectory.appending(path: "ShelfLife.json")

    var table: ShelfLifeTable? { state.withLock { $0.table } }
    func food(named name: String) -> ShelfLifeTable.Food? { state.withLock { $0.index }?.food(named: name) }

    private let status = URL.applicationSupportDirectory.appending(path: "ShelfLife.status")

    /// Installs the last download, or the copy bundled with the app so dates work on first launch and offline.
    func load() {
        let bundled = Bundle.main.url(forResource: "ShelfLifeSnapshot", withExtension: "json")
        for url in [file, bundled].compactMap({ $0 }) {
            guard let data = try? Data(contentsOf: url),
                  let table = try? JSONDecoder().decode(ShelfLifeTable.self, from: data), !table.foods.isEmpty else { continue }
            install(table, etag: nil)
            record("loaded \(url.lastPathComponent) version \(table.version), \(table.foods.count) foods")
            return
        }
        record("no cached or bundled table")
    }

    /// One line per attempt, readable from the app container with devicectl. Never contains personal data.
    private func record(_ line: String) {
        let entry = "\(Date.now.ISO8601Format()) \(line)\n"
        try? FileManager.default.createDirectory(at: status.deletingLastPathComponent(), withIntermediateDirectories: true)
        if let handle = try? FileHandle(forWritingTo: status) {
            defer { try? handle.close() }
            _ = try? handle.seekToEnd()
            try? handle.write(contentsOf: Data(entry.utf8))
        } else {
            try? Data(entry.utf8).write(to: status, options: .atomic)
        }
    }

    /// Returns true when a newer table was installed, so callers can recalculate dates.
    @discardableResult
    func refresh(now: Date = .now) async -> Bool {
        let (etag, due) = state.withLock { s in (s.etag, s.checked.map { now.timeIntervalSince($0) > 86_400 } ?? true) }
        guard due else { return false }
        record("refresh: requesting")
        var request = URLRequest(url: APIClient.baseURL.appending(path: "shelf-life"))
        // Revalidate with our own ETag; URLCache once replayed an empty pre-import answer for an hour.
        request.cachePolicy = .reloadIgnoringLocalCacheData
        if let etag { request.setValue(etag, forHTTPHeaderField: "If-None-Match") }
        let data: Data, http: HTTPURLResponse
        do {
            let (body, response) = try await URLSession.shared.data(for: request)
            guard let response = response as? HTTPURLResponse else { record("refresh: not an HTTP response"); return false }
            data = body
            http = response
        } catch {
            record("refresh: request failed \(error.localizedDescription)")
            return false
        }
        state.withLock { $0.checked = now }
        guard http.statusCode == 200 else { record("refresh: HTTP \(http.statusCode)"); return false }
        let table: ShelfLifeTable
        do {
            table = try JSONDecoder().decode(ShelfLifeTable.self, from: data)
        } catch {
            record("refresh: decode failed \(error)")
            return false
        }
        guard !table.foods.isEmpty else { record("refresh: empty table"); return false }
        do {
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try data.write(to: file, options: .atomic)
        } catch {
            record("refresh: save failed \(error.localizedDescription)")
        }
        install(table, etag: http.value(forHTTPHeaderField: "ETag"))
        record("refresh: installed version \(table.version), \(table.foods.count) foods")
        return true
    }

    private func install(_ table: ShelfLifeTable, etag: String?) {
        let index = ShelfLifeIndex(table)
        state.withLock { $0.table = table; $0.index = index; if let etag { $0.etag = etag } }
        StorageTimes.install { name, zone, opened in index.food(named: name)?.hours(in: zone, opened: opened) }
    }
}

/// Plain-language storage times for one grocery: room temperature, fridge, opened and freezer.
/// Whole fruit uses the hand-checked `FruitStorage` text; everything else uses FoodKeeper.
nonisolated enum StorageGuide {
    struct Guide: Sendable {
        let text: String
        let source: String
    }

    static func guide(for name: String) -> Guide? {
        if let fruit = FruitStorage.match(name) {
            // A processed or ambiguous fruit name gets no guide rather than a loose match.
            return fruit.whole ? Guide(text: fruit.guidance, source: "USDA FoodKeeper v128, whole fruit") : nil
        }
        guard let food = ShelfLifeStore.shared.food(named: name) else { return nil }
        let rows: [(String, ShelfLifeTable.Range?)] = [
            ("Room temperature", food.pantry), ("Room temperature, opened", food.pantryOpened),
            ("Fridge at 4 °C", food.fridge), ("Fridge, opened", food.fridgeOpened),
            ("Freezer at -18 °C", food.freezer),
        ]
        let lines = rows.compactMap { place, range in range.map { "\(place) · \(duration($0))" } }
        guard !lines.isEmpty else { return nil }
        let text = ([lines.joined(separator: "\n")] + [food.tips].compactMap { $0 }).joined(separator: "\n")
        let row = [food.name, food.subtitle].compactMap { $0 }.joined(separator: ", ")
        return Guide(text: text, source: "USDA FoodKeeper · \(row)")
    }

    /// "3–5 days", "2 weeks", "8–12 months": the unit follows the longer end.
    static func duration(_ range: ShelfLifeTable.Range) -> String {
        let (size, unit): (Double, String) = switch range.max {
        case ..<24: (1, "hour")
        case ..<(14 * 24): (24, "day")
        case ..<(60 * 24): (168, "week")
        case ..<(730 * 24): (730.5, "month")
        default: (8766, "year")
        }
        let low = max(1, Int((range.min / size).rounded())), high = max(low, Int((range.max / size).rounded()))
        let count = low == high ? "\(low)" : "\(low)–\(high)"
        return "\(count) \(unit)\(high == 1 ? "" : "s")"
    }
}
