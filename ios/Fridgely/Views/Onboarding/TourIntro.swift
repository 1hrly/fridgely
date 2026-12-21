import SwiftUI

/// Sprig's silent introduction on each tour page: it thinks and reads, looks
/// up at frame 72, then mouths the line while the chat bubble shows it.
/// There is no audio. Navigation and answers end it at once.
@MainActor
final class TourIntro: ObservableObject {
    nonisolated enum Phase: Sendable { case reading, speaking, idle }
    @Published private(set) var phase = Phase.idle
    private var cue: Task<Void, Never>?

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
