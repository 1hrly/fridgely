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
        let fresh: Bool
        let plain: Bool
        let processed: Bool
    }
    private static let processedWords: Set<String> = [
        "dried", "dry", "canned", "commercial", "jar", "jars", "homemade", "cooked", "frozen", "mix",
        "pie", "pies", "sauce", "juice", "flavor", "powder", "pickled", "smoked", "stuffed",
    ]
    private let names: [String: [Entry]]
    private let keywords: [String: [Entry]]

    init(_ table: ShelfLifeTable) {
        var names = [String: [Entry]](), keywords = [String: [Entry]]()
        for (order, food) in table.foods.enumerated() {
            let subtitle = Self.normalized(food.subtitle ?? "")
            let text = Self.normalized(food.name + " " + subtitle).split(separator: " ").map(String.init)
            let subtitleWords = Set(subtitle.split(separator: " ").map(String.init))
            let entry = Entry(food: food, order: order, words: Set(text.flatMap(Self.forms)),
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

    func food(named name: String) -> ShelfLifeTable.Food? {
        let full = Self.normalized(name)
        guard !full.isEmpty else { return nil }
        let query = full.split(separator: " ").map(String.init)
        let wantsProcessed = !Self.processedWords.isDisjoint(with: query)
        func score(_ entry: Entry, byName: Bool) -> Int {
            var total = byName ? 4 : 0
            if entry.fresh { total += 2 }
            if entry.plain { total += 1 }
            if entry.processed && !wantsProcessed { total -= 3 }
            total += 2 * query.filter { !entry.words.isDisjoint(with: Self.forms($0)) }.count
            return total
        }
        for key in [full, query.last ?? full] {
            var best: (score: Int, entry: Entry)?
            for form in Self.forms(key) {
                for (entries, byName) in [(names[form] ?? [], true), (keywords[form] ?? [], false)] {
                    for entry in entries {
                        let value = score(entry, byName: byName)
                        if best == nil || value > best!.score || (value == best!.score && entry.order < best!.entry.order) {
                            best = (value, entry)
                        }
                    }
                }
            }
            if let best { return best.entry.food }
        }
        return nil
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
    }
    private let state = Mutex(State())
    private let file = URL.applicationSupportDirectory.appending(path: "ShelfLife.json")

    var table: ShelfLifeTable? { state.withLock { $0.table } }

    /// Loads the cached copy and installs it for the calculation engine.
    func load() {
        guard let data = try? Data(contentsOf: file),
              let table = try? JSONDecoder().decode(ShelfLifeTable.self, from: data) else { return }
        install(table, etag: nil)
    }

    /// Returns true when a newer table was installed, so callers can recalculate dates.
    @discardableResult
    func refresh(now: Date = .now) async -> Bool {
        let (etag, due) = state.withLock { s in (s.etag, s.checked.map { now.timeIntervalSince($0) > 86_400 } ?? true) }
        guard due else { return false }
        var request = URLRequest(url: APIClient.baseURL.appending(path: "shelf-life"))
        if let etag { request.setValue(etag, forHTTPHeaderField: "If-None-Match") }
        guard case let (data, response)? = try? await URLSession.shared.data(for: request),
              let http = response as? HTTPURLResponse else { return false }
        state.withLock { $0.checked = now }
        guard http.statusCode == 200, let table = try? JSONDecoder().decode(ShelfLifeTable.self, from: data),
              !table.foods.isEmpty else { return false }
        try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: file, options: .atomic)
        install(table, etag: http.value(forHTTPHeaderField: "ETag"))
        return true
    }

    private func install(_ table: ShelfLifeTable, etag: String?) {
        let index = ShelfLifeIndex(table)
        state.withLock { $0.table = table; if let etag { $0.etag = etag } }
        StorageTimes.install { name, zone, opened in index.food(named: name)?.hours(in: zone, opened: opened) }
    }
}
