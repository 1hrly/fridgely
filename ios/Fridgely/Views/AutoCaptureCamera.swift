import AVFoundation
import CoreMotion
import SwiftUI
import UIKit

/// Fridge camera without a shutter press. Once the phone is steady, focused and the view is bright
/// enough for about a second, it takes one full-resolution photo and hands it to the normal scan.
/// The shutter button stays as a manual fallback.
struct AutoCaptureCamera: View {
    let onCapture: (UIImage) -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @State private var model = AutoCaptureModel()

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            CameraPreview(session: model.camera.session).ignoresSafeArea()
            if model.stage == .capturing {
                Color.white.opacity(0.3).ignoresSafeArea().allowsHitTesting(false)
            }
            VStack(spacing: 20) {
                HStack {
                    Button("Cancel") { model.stop(); dismiss() }
                        .font(FridgeType.label).foregroundStyle(.white)
                        .padding(.horizontal, 16).padding(.vertical, 10)
                        .background(.black.opacity(0.45), in: Capsule())
                    Spacer()
                    FridgeMark(image: model.mascot, grounded: true, looping: model.stage == .aim || model.stage == .dark)
                        .frame(width: 72, height: 72)
                        .background(.black.opacity(0.45), in: Circle())
                }
                Spacer()
                Text(model.hint)
                    .font(FridgeType.label).foregroundStyle(.white).multilineTextAlignment(.center)
                    .padding(.horizontal, 18).padding(.vertical, 10)
                    .background(.black.opacity(0.55), in: Capsule())
                    .accessibilityAddTraits(.updatesFrequently)
                Button { model.capture() } label: {
                    ZStack {
                        Circle().stroke(.white.opacity(0.35), lineWidth: 6)
                        Circle().trim(from: 0, to: model.progress)
                            .stroke(Palette.honey, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                        Circle().fill(.white).padding(11)
                    }
                    .frame(width: 78, height: 78)
                }
                .disabled(model.stage == .starting || model.stage == .capturing || model.stage == .failed)
                .accessibilityLabel("Scan now")
                .accessibilityHint("The camera also scans by itself when you hold still.")
            }
            .padding(20)
        }
        .statusBarHidden()
        .task { await model.start() }
        .onDisappear { model.stop() }
        .onChange(of: model.captured != nil) { _, done in
            guard done, let image = model.captured else { return }
            onCapture(image)
            dismiss()
        }
        .onChange(of: model.stage) { _, _ in
            if voiceOver { AccessibilityNotification.Announcement(model.hint).post() }
        }
    }
}

@Observable final class AutoCaptureModel {
    enum Stage { case starting, aim, hold, dark, capturing, failed }

    private(set) var stage = Stage.starting
    private(set) var progress = 0.0
    private(set) var captured: UIImage?
    let camera = CameraPipeline()
    private let motion = CMMotionManager()
    private var startedAt = Date.distantFuture
    private var lastTick: Date?

    /// Seconds the phone must stay still before the photo is taken.
    private let holdSeconds = 1.1

    var mascot: ImageResource {
        switch stage {
        case .starting, .aim: .fridgeAim
        case .hold, .capturing: .fridgeSteady
        case .dark: .fridgeBrighten
        case .failed: .fridgeScanMiss
        }
    }

    var hint: String {
        switch stage {
        case .starting: "Starting camera…"
        case .aim: "Point at a shelf and hold still"
        case .hold: "Hold still…"
        case .dark: "Too dark. Open the door wider or turn on a light"
        case .capturing: "Scanning…"
        case .failed: "Camera couldn't start. Go back and choose a photo instead"
        }
    }

    func start() async {
        guard stage == .starting else { return }
        guard await camera.start() else { stage = .failed; return }
        startedAt = .now
        stage = .aim
        guard motion.isDeviceMotionAvailable else { return }
        motion.deviceMotionUpdateInterval = 1.0 / 30
        motion.startDeviceMotionUpdates(to: .main) { [weak self] data, _ in
            guard let data else { return }
            let r = data.rotationRate, a = data.userAcceleration
            let turning = (r.x * r.x + r.y * r.y + r.z * r.z).squareRoot()
            let shaking = (a.x * a.x + a.y * a.y + a.z * a.z).squareRoot()
            MainActor.assumeIsolated { self?.tick(turning: turning, shaking: shaking) }
        }
    }

    func stop() {
        motion.stopDeviceMotionUpdates()
        camera.stop()
    }

    func capture() {
        guard stage != .capturing, stage != .failed, captured == nil else { return }
        stage = .capturing
        progress = 1
        motion.stopDeviceMotionUpdates()
        Haptics.confirm()
        Task {
            if let image = await camera.photo() {
                captured = image
            } else {
                stage = .failed
            }
        }
    }

    private func tick(turning: Double, shaking: Double) {
        guard stage != .capturing, stage != .failed else { return }
        let now = Date.now
        let elapsed = lastTick.map { now.timeIntervalSince($0) } ?? 0
        lastTick = now
        if camera.isDark {
            stage = .dark
            progress = 0
            return
        }
        // Thresholds: rad/s of rotation and g of hand shake. Warm up so exposure and focus settle first.
        let steady = turning < 0.15 && shaking < 0.06 && !camera.isFocusing && now.timeIntervalSince(startedAt) > 0.8
        if steady {
            progress = min(1, progress + elapsed / holdSeconds)
            stage = .hold
            if progress >= 1 { capture() }
        } else {
            progress = max(0, progress - elapsed * 2.5)
            if progress == 0 { stage = .aim }
        }
    }
}

/// Owns the capture session on its own serial queue. Mutable state is only touched on that queue.
nonisolated final class CameraPipeline: NSObject, AVCapturePhotoCaptureDelegate, @unchecked Sendable {
    let session = AVCaptureSession()
    private let output = AVCapturePhotoOutput()
    private let queue = DispatchQueue(label: "com.fridgely.camera")
    private var device: AVCaptureDevice?
    private var pending: CheckedContinuation<UIImage?, Never>?

    var isFocusing: Bool { device?.isAdjustingFocus ?? true }

    /// Auto exposure is maxed out and still more than one stop under.
    var isDark: Bool {
        guard let device else { return false }
        return device.iso >= device.activeFormat.maxISO * 0.95 && device.exposureTargetOffset < -1
    }

    func start() async -> Bool {
        await withCheckedContinuation { continuation in
            queue.async { continuation.resume(returning: self.configure()) }
        }
    }

    func stop() {
        queue.async { if self.session.isRunning { self.session.stopRunning() } }
    }

    func photo() async -> UIImage? {
        await withCheckedContinuation { continuation in
            queue.async {
                guard self.session.isRunning, self.pending == nil else { return continuation.resume(returning: nil) }
                self.pending = continuation
                if let connection = self.output.connection(with: .video), connection.isVideoRotationAngleSupported(90) {
                    connection.videoRotationAngle = 90
                }
                let settings = AVCapturePhotoSettings()
                settings.photoQualityPrioritization = .balanced
                self.output.capturePhoto(with: settings, delegate: self)
            }
        }
    }

    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        let image = error == nil ? photo.fileDataRepresentation().flatMap(UIImage.init(data:)) : nil
        queue.async {
            self.pending?.resume(returning: image)
            self.pending = nil
        }
    }

    private func configure() -> Bool {
        if device != nil {
            if !session.isRunning { session.startRunning() }
            return true
        }
        guard let camera = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back),
              let input = try? AVCaptureDeviceInput(device: camera) else { return false }
        session.beginConfiguration()
        session.sessionPreset = .photo
        guard session.canAddInput(input), session.canAddOutput(output) else {
            session.commitConfiguration()
            return false
        }
        session.addInput(input)
        session.addOutput(output)
        output.maxPhotoQualityPrioritization = .balanced
        session.commitConfiguration()
        if (try? camera.lockForConfiguration()) != nil {
            if camera.isFocusModeSupported(.continuousAutoFocus) { camera.focusMode = .continuousAutoFocus }
            if camera.isExposureModeSupported(.continuousAutoExposure) { camera.exposureMode = .continuousAutoExposure }
            camera.unlockForConfiguration()
        }
        device = camera
        session.startRunning()
        return session.isRunning
    }
}

private struct CameraPreview: UIViewRepresentable {
    let session: AVCaptureSession

    func makeUIView(context: Context) -> PreviewView {
        let view = PreviewView()
        view.preview.session = session
        view.preview.videoGravity = .resizeAspectFill
        return view
    }

    func updateUIView(_ uiView: PreviewView, context: Context) {}

    final class PreviewView: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        var preview: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
    }
}
