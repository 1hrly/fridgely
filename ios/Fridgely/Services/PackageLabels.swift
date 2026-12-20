#if IPHONE_PREVIEW
import Foundation
import Vision

// Local fallback for an unpaired preview. Never infer printed dates or package
// sizes. Only propose whole grocery names that the user can review.
enum PackageLabels {
    nonisolated struct Label: Sendable {
        let text: String
        let bounds: ScanBounds
    }

    nonisolated static func read(_ jpeg: Data) async throws -> [Label] {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        try VNImageRequestHandler(data: jpeg, options: [:]).perform([request])
        return (request.results ?? []).compactMap { observation in
            guard let best = observation.topCandidates(1).first, best.confidence >= 0.5 else { return nil }
            let box = observation.boundingBox
            return Label(text: best.string, bounds: ScanBounds(left: box.minX, top: 1 - box.maxY,
                                                               right: box.maxX, bottom: 1 - box.minY))
        }
    }

    static func plan(_ labels: [Label], inventory: [AssistantFood]) -> AssistantPlan {
        var seen = Set(inventory.map { $0.name.foodKey })
        var changes: [AssistantPlan.Change] = []
        for label in labels.prefix(50) {
            let words = label.text.lowercased().split { !$0.isLetter }
            guard (1...5).contains(words.count) else { continue }
            var match: String?
            for end in words.indices.reversed() {
                for start in max(0, end - 2)...end {
                    let name = words[start...end].joined(separator: " ")
                    if GroceryArtwork.image(name) != nil || (start == end && GroceryIcon.image(for: name) != .iconBasket) {
                        match = name.capitalized
                        break
                    }
                }
                if match != nil { break }
            }
            guard let match, seen.insert(match.foodKey).inserted else { continue }
            let food = AssistantFood(name: match, category: nil, quantity: 1, unit: nil, expiry: nil)
            changes.append(.init(index: -1, item: food, bounds: label.bounds))
            if changes.count == 15 { break }
        }
        return AssistantPlan(message: changes.isEmpty ? "No new labels found. Try a closer photo of a package or add it manually." : "Review the labels found on this iPhone.",
                             changes: changes, checkinHour: nil)
    }
}
#endif
