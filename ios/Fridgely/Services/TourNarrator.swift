import AVFoundation
import Combine
import UIKit

/// One speaker for the whole tour. Navigation and answers interrupt both
/// the opening gesture and the utterance, even before the voice is ready.
@MainActor
final class TourNarrator: NSObject, ObservableObject, AVSpeechSynthesizerDelegate {
    nonisolated enum Phase: Sendable { case reading, speaking, idle }
    @Published private(set) var phase = Phase.idle
    private var speaker: AVSpeechSynthesizer?
    private var current: AVSpeechUtterance?
    private var cue: Task<Void, Never>?

    func introduce(_ script: String, aloud: Bool, reduceMotion: Bool) {
        stop()
        phase = .reading
        cue = Task { [weak self] in
            do {
                // The reader looks up at frame 72 of a 60 fps clip.
                try await Task.sleep(for: .milliseconds(reduceMotion ? 200 : 1200))
                guard let self else { return }
                let audible = aloud && self.speak(script)
                if !audible { self.phase = .speaking }
                // Silent playback has its own end. Bound the wait in case
                // the system never delivers an audio completion callback.
                try await Task.sleep(for: .seconds(audible ? 20 : 3.2))
                self.stop()
            } catch { return }
        }
    }

    private func speak(_ script: String) -> Bool {
        guard !UIAccessibility.isVoiceOverRunning,
              !ProcessInfo.processInfo.arguments.contains("-uiTesting"),
              ProcessInfo.processInfo.environment["XCODE_RUNNING_FOR_PREVIEWS"] != "1",
              let voice = AVSpeechSynthesisVoice(language: "en-US"),
              AppMusic.shared.prepareTourSpeech() else { return false }
        let synth = speaker ?? AVSpeechSynthesizer()
        speaker = synth
        synth.usesApplicationAudioSession = true
        synth.delegate = self
        let line = AVSpeechUtterance(string: script)
        line.voice = voice
        line.pitchMultiplier = 1.12
        line.rate = 0.49
        current = line
        synth.speak(line)
        return true
    }

    func stop() {
        cue?.cancel()
        cue = nil
        current = nil
        speaker?.stopSpeaking(at: .immediate)
        if phase != .idle { phase = .idle }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didStart utterance: AVSpeechUtterance) {
        update(ObjectIdentifier(utterance), speaking: true)
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        update(ObjectIdentifier(utterance), speaking: false)
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        update(ObjectIdentifier(utterance), speaking: false)
    }

    private nonisolated func update(_ id: ObjectIdentifier, speaking: Bool) {
        Task { @MainActor [weak self] in
            guard let self, self.current.map(ObjectIdentifier.init) == id else { return }
            if speaking { self.phase = .speaking } else { self.stop() }
        }
    }
}
