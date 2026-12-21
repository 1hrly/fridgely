import SwiftUI

/// Speech is derived from the visible line. Reading, waiting and dismissal
/// never run the mouth loop, even when a request finishes after navigation.
@MainActor
final class TourIntro: ObservableObject {
    nonisolated enum Phase: Sendable { case reading, speaking, idle }
    @Published private var reading = false
    var phase: Phase {
        if reply?.text != nil { return .speaking }
        return reading ? .reading : .idle
    }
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
                    self?.stop()
                    self?.reply = TourReply(text: line)
                    try await Task.sleep(for: .seconds(3))
                }
                self?.reply = nil
            } catch { return }
        }
    }

    #if IPHONE_PREVIEW
    // Replay one previously generated line in an isolated phone diagnostic.
    // The file is supplied by the tester, never included in the app.
    func checkTiming() async {
        let file = FileManager.default.temporaryDirectory.appending(path: "TourLine.txt")
        guard let text = try? String(contentsOf: file, encoding: .utf8), !text.isEmpty else { return }
        do {
            try await Task.sleep(for: .seconds(1.6))
            clear()
            reply = TourReply(text: nil)
            try await Task.sleep(for: .seconds(1))
            reply = TourReply(text: text)
            try await Task.sleep(for: .seconds(3))
            reply = nil
        } catch { clear() }
    }
    #endif

    func clear() {
        stop()
        reaction?.cancel()
        reply = nil
    }

    func start(reduceMotion: Bool) {
        stop()
        guard reply == nil else { return }
        reading = true
        cue = Task { [weak self] in
            do {
                // The reader looks up at frame 72 of a 60 fps clip.
                try await Task.sleep(for: .milliseconds(reduceMotion ? 200 : 1200))
                self?.stop()
            } catch { return }
        }
    }

    func stop() {
        cue?.cancel()
        cue = nil
        if reading { reading = false }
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
