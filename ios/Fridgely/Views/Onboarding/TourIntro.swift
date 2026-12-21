import SwiftUI

/// Sprig's silent introduction on each tour page: it thinks and reads, looks
/// up at frame 72, then mouths the line silently.
/// There is no audio. Navigation and answers end it at once.
@MainActor
final class TourIntro: ObservableObject {
    nonisolated enum Phase: Sendable { case reading, speaking, idle }
    @Published private(set) var phase = Phase.idle
    private var cue: Task<Void, Never>?

    @Published private(set) var reply: TourReply?
    let replies = TourReplies()
    private var reaction: Task<Void, Never>?

    func respond(_ key: String, in group: TourGroup, settling: Bool = false) {
        clear()
        guard replies.consent != nil else { return }
        reaction = Task { [weak self, replies] in
            do {
                if settling { try await Task.sleep(for: .milliseconds(200)) }
                guard !Task.isCancelled else { return }
                self?.reply = TourReply(text: nil)
                let line = await replies.next(key, in: group)
                guard !Task.isCancelled else { return }
                if let line {
                    self?.reply = TourReply(text: line)
                    try await Task.sleep(for: .seconds(3))
                }
                self?.reply = nil
            } catch { return }
        }
    }

    func clear() {
        stop()
        reaction?.cancel()
        reply = nil
    }

    func start(reduceMotion: Bool) {
        stop()
        phase = .reading
        cue = Task { [weak self] in
            do {
                // The reader looks up at frame 72 of a 60 fps clip.
                try await Task.sleep(for: .milliseconds(reduceMotion ? 200 : 1200))
                self?.phase = .speaking
                try await Task.sleep(for: .seconds(3.2))
                self?.stop()
            } catch { return }
        }
    }

    func stop() {
        cue?.cancel()
        cue = nil
        if phase != .idle { phase = .idle }
    }
}

extension TourIntro {
    func kitchenChanged(_ old: Kitchen, _ new: Kitchen) {
        if old.people != new.people {
            respond(new.people == 1 ? "solo" : new.people == 2 ? "pair" : "group", in: .meals)
        } else if old.goal != new.goal {
            respond(String(describing: new.goal), in: .meals)
        } else if old.diet != new.diet {
            respond(String(describing: new.diet), in: .meals)
        } else if old.avoid.count != new.avoid.count {
            let key = new.avoid.isEmpty ? "clear" : new.avoid.count > old.avoid.count ? "avoid" : "removed"
            respond(key, in: .meals)
        } else if old.confident != new.confident {
            respond(new.confident ? "confident" : "beginner", in: .cooking)
        } else if let tool = new.equipment.symmetricDifference(old.equipment).first {
            let key = String(describing: tool)
            let removed = "no" + key.prefix(1).uppercased() + key.dropFirst()
            respond(new.equipment.contains(tool) ? key : removed, in: .cooking)
        }
    }

    func checkin(_ hour: Int) {
        let key = switch hour {
        case 5..<12: "morning"
        case 12: "noon"
        case 13..<17: "afternoon"
        case 17..<21: "evening"
        default: "night"
        }
        respond(key, in: .routine, settling: true)
    }
}
