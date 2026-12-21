import Foundation

// This grant lasts only for this tour. It never authorizes chat, scans or recipes.
nonisolated struct TourConsent: Sendable {
    let version = 1
}

nonisolated enum TourGroup: String, Sendable {
    case profile, meals, cooking, routine
}

struct TourReply: Identifiable {
    let id = UUID()
    let text: String?
}

/// One tour owns its own in-memory supply. Requests contain only a group
/// identifier. A late batch can fill the supply but never select a reply.
@MainActor
final class TourReplies {
    var consent: TourConsent?
    #if IPHONE_PREVIEW
    private var diagnosticRequestSent = false
    #endif
    private var available: [String: [String]] = [:]
    private var shown = Set<String>()
    private var fetching: [TourGroup: Task<Void, Never>] = [:]

    func prepare(_ group: TourGroup) {
        guard fetching[group] == nil, let consent else { return }
        #if IPHONE_PREVIEW
        // Each of the four synthetic pages gets exactly one attempt, even
        // when a provider timeout or a duplicate leaves an option empty.
        if ProcessInfo.processInfo.arguments.contains("-uiTesting") {
            guard !diagnosticRequestSent else { return }
            diagnosticRequestSent = true
        }
        #endif
        fetching[group] = Task { [weak self] in
            let batch = try? await APIClient.shared.tourReplies(group, consent: consent)
            guard let self else { return }
            self.fetching[group] = nil
            for (key, lines) in batch ?? [:] {
                self.available[key] = lines.shuffled()
            }
        }
    }

    func next(_ key: String, in group: TourGroup) async -> String? {
        if let line = take(key) { return line }
        prepare(group)
        await fetching[group]?.value
        guard !Task.isCancelled else { return nil }
        return take(key)
    }

    private func take(_ key: String) -> String? {
        while let text = available[key]?.popLast() {
            let normalized = text.lowercased().filter { $0.isLetter || $0.isNumber }
            if !normalized.isEmpty, shown.insert(normalized).inserted { return text }
        }
        return nil
    }
}
