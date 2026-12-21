import AVFoundation
import SwiftUI
import UIKit

/// Plays the welcome sting once, then loops the soundtrack while the app is in front.
/// Uses the ambient category, so the silent switch mutes it and it never stops
/// the person's own music, podcasts or calls.
@MainActor
final class AppMusic: NSObject, AVAudioPlayerDelegate {
    static let shared = AppMusic()
    static let preferenceKey = "fridgely.music"

    private static let openingVolume: Float = 0.12
    private static let backgroundVolume: Float = 0.12
    /// Keep VoiceOver speech clearly on top of the soundtrack.
    private static let voiceOverVolume: Float = 0.05

    private let disabled = ProcessInfo.processInfo.arguments.contains("-uiTesting")
        || ProcessInfo.processInfo.environment["XCODE_RUNNING_FOR_PREVIEWS"] == "1"
    private var opening: AVAudioPlayer?
    private var background: AVAudioPlayer?
    private var active = false
    /// Hold the loop back until the welcome screen has played its opening.
    private var awaitingOpening = false
    /// The opening is playing or paused part-way and should finish before the loop.
    private var openingQueued = false
    /// Hands-free cooking owns the audio session and the microphone.
    private var cooking = false
    private var observing = false

    static var enabled: Bool {
        UserDefaults.standard.object(forKey: preferenceKey) as? Bool ?? true
    }

    /// Call before the first window when onboarding will show the welcome screen.
    func expectOpening() {
        guard !disabled else { return }
        awaitingOpening = true
    }

    /// The welcome screen appeared: play the opening once, then the loop.
    func playOpening() {
        guard !disabled else { return }
        awaitingOpening = false
        if Self.enabled, !cooking, !otherAudioPlaying, let player = opening ?? load("opening", loops: false) {
            opening = player
            player.stop()
            player.currentTime = 0
            player.volume = Self.openingVolume
            openingQueued = true
            background?.pause()
        }
        update()
    }

    /// Follow the scene: play while active, pause otherwise.
    func setActive(_ isActive: Bool) {
        guard !disabled else { return }
        active = isActive
        observe()
        update()
    }

    func setEnabled(_ enabled: Bool) {
        UserDefaults.standard.set(enabled, forKey: Self.preferenceKey)
        guard !disabled else { return }
        if !enabled { finishOpening() }
        update()
    }

    func setCooking(_ isCooking: Bool) {
        guard !disabled, cooking != isCooking else { return }
        cooking = isCooking
        if isCooking { finishOpening() }
        update()
    }

    private var otherAudioPlaying: Bool {
        AVAudioSession.sharedInstance().secondaryAudioShouldBeSilencedHint
    }

    private func update() {
        let allowed = active && Self.enabled && !cooking && !otherAudioPlaying
        guard allowed else {
            opening?.pause()
            background?.pause()
            return
        }
        activateSession()
        if openingQueued, let opening {
            if !opening.isPlaying { opening.play() }
            return
        }
        guard !awaitingOpening else { return }
        guard let player = background ?? load("background_music", loops: true) else { return }
        background = player
        player.volume = UIAccessibility.isVoiceOverRunning ? Self.voiceOverVolume : Self.backgroundVolume
        if !player.isPlaying { player.play() }
    }

    private func finishOpening() {
        opening?.stop()
        opening?.currentTime = 0
        openingQueued = false
        awaitingOpening = false
    }

    private func load(_ name: String, loops: Bool) -> AVAudioPlayer? {
        guard let url = Bundle.main.url(forResource: name, withExtension: "mp3"),
              let player = try? AVAudioPlayer(contentsOf: url) else { return nil }
        player.numberOfLoops = loops ? -1 : 0
        player.delegate = self
        player.prepareToPlay()
        return player
    }

    // Spoken guidance has its own mute preference but shares the ambient
    // session so it respects the silent switch even with music turned off.
    func prepareTourSpeech() -> Bool {
        guard !disabled, active, !cooking, !otherAudioPlaying else { return false }
        activateSession()
        return AVAudioSession.sharedInstance().category == .ambient
    }

    private func activateSession() {
        let session = AVAudioSession.sharedInstance()
        if session.category != .ambient { try? session.setCategory(.ambient, mode: .default) }
        try? session.setActive(true)
    }

    private func observe() {
        guard !observing else { return }
        observing = true
        let center = NotificationCenter.default
        let names = [
            AVAudioSession.interruptionNotification,
            AVAudioSession.silenceSecondaryAudioHintNotification,
            UIAccessibility.voiceOverStatusDidChangeNotification,
        ]
        for name in names {
            center.addObserver(forName: name, object: nil, queue: .main) { _ in
                MainActor.assumeIsolated { AppMusic.shared.update() }
            }
        }
    }

    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        let finished = ObjectIdentifier(player)
        Task { @MainActor in
            guard self.opening.map(ObjectIdentifier.init) == finished else { return }
            self.finishOpening()
            self.update()
        }
    }
}

/// Small corner control that turns the soundtrack off and on, remembered across launches.
struct MusicToggle: View {
    @AppStorage(AppMusic.preferenceKey) private var enabled = true

    var body: some View {
        Button {
            Haptics.tap()
            enabled.toggle()
            AppMusic.shared.setEnabled(enabled)
        } label: {
            FridgeIcon(enabled ? .kitSoundOnReadOutLoudSpeaker : .kitSoundOffSpeaker, size: 20)
        }
        .buttonStyle(KitButtonStyle(variant: .soft, uniform: true))
        .accessibilityLabel("Music")
        .accessibilityValue(enabled ? "On" : "Off")
        .accessibilityHint(enabled ? "Turns the music off" : "Turns the music on")
        .accessibilityIdentifier("musicToggle")
    }
}
