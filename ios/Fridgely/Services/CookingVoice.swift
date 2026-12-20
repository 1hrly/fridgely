import AVFoundation
import Combine
import Speech

@MainActor
final class CookingVoice: NSObject, ObservableObject, AVSpeechSynthesizerDelegate {
    @Published private(set) var enabled = false
    @Published private(set) var status = ""
    private let engine = AVAudioEngine()
    private let speaker = AVSpeechSynthesizer()
    private let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "en-US"))
    private var recognition: SFSpeechRecognitionTask?
    private var pending: Task<Void, Never>?
    private var generation = 0
    private var tapped = false
    private var perform: ((CookingCommand) -> String)?

    func start(step: String, perform: @escaping (CookingCommand) -> String) async {
        guard !enabled, !ProcessInfo.processInfo.arguments.contains("-uiTesting") else { return }
        guard recognizer?.supportsOnDeviceRecognition == true else {
            status = "On-device English speech is unavailable. Use the step buttons."
            return
        }
        enabled = true
        status = "Checking microphone access..."
        let token = generation
        let allowed = await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { @Sendable in continuation.resume(returning: $0 == .authorized) }
        }
        guard enabled, token == generation else { return }
        guard allowed, await AVAudioApplication.requestRecordPermission() else {
            stop(message: "Allow Speech Recognition and Microphone in Settings, or use the buttons.")
            return
        }
        guard enabled, token == generation else { return }
        do {
            // Keep the soundtrack out of the microphone and the spoken steps.
            AppMusic.shared.setCooking(true)
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker, .duckOthers])
            try session.setActive(true)
            self.perform = perform
            speaker.delegate = self
            speak(step)
        } catch { stop(message: "Audio is unavailable right now.") }
    }

    func stop(message: String = "") {
        let active = enabled
        enabled = false
        perform = nil
        pause()
        speaker.stopSpeaking(at: .immediate)
        if active { try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation) }
        AppMusic.shared.setCooking(false)
        status = message
    }

    private func pause() {
        generation += 1
        pending?.cancel()
        if tapped { engine.inputNode.removeTap(onBus: 0); tapped = false }
        engine.stop()
        recognition?.cancel()
        recognition = nil
    }

    private func speak(_ text: String) {
        pause()
        status = "Reading aloud"
        let speech = AVSpeechUtterance(string: text)
        speech.voice = AVSpeechSynthesisVoice(language: "en-US")
        speaker.speak(speech)
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        Task { @MainActor [weak self] in self?.listen() }
    }

    // Audio taps run on an audio thread, not the view's main actor.
    private nonisolated static func feed(_ request: SFSpeechAudioBufferRecognitionRequest) -> AVAudioNodeTapBlock {
        { buffer, _ in request.append(buffer) }
    }

    private func listen() {
        guard enabled, !speaker.isSpeaking, !tapped else { return }
        guard let recognizer, recognizer.isAvailable else { stop(message: "Speech is unavailable."); return }
        let format = engine.inputNode.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else { stop(message: "No microphone available."); return }
        let request = SFSpeechAudioBufferRecognitionRequest()
        request.requiresOnDeviceRecognition = true
        request.shouldReportPartialResults = true
        request.contextualStrings = ["next step", "previous step", "timer", "repeat step", "stop listening"]
        engine.inputNode.installTap(onBus: 0, bufferSize: 1024, format: format, block: Self.feed(request))
        tapped = true
        let token = generation
        recognition = recognizer.recognitionTask(with: request) { @Sendable [weak self] result, error in
            let text = result?.bestTranscription.formattedString ?? ""
            let final = result?.isFinal == true
            let failed = error != nil
            Task { @MainActor [weak self] in
                guard let self, self.enabled, token == self.generation else { return }
                if failed { self.stop(message: "Listening paused. Tap to restart."); return }
                self.pending?.cancel()
                self.pending = Task { [weak self] in
                    if !final { try? await Task.sleep(for: .milliseconds(440)) }
                    guard !Task.isCancelled, let self, token == self.generation else { return }
                    if let command = CookingCommand(text) {
                        if command == .stop { self.stop(); return }
                        if let reply = self.perform?(command) { self.speak(reply) }
                    } else if !text.isEmpty || final { self.pause(); self.listen() }
                }
            }
        }
        do {
            try engine.start()
            status = "Listening on this iPhone"
        } catch { stop(message: "Can't start listening. Try again.") }
    }
}
