import AVFoundation
import PhotosUI
import SwiftUI
import UIKit

struct ScanView: View {
    let profile: UserProfile
    let plate: Bool
    let onCapture: (UIImage) -> Void
    var labelsOnly = false
    @Environment(\.scenePhase) private var phase
    @State private var authorization = AVCaptureDevice.authorizationStatus(for: .video)
    @State private var camera = false
    @State private var manual = false
    @State private var selected: PhotosPickerItem?
    @State private var picking = false
    @State private var failure = false
    @State private var loading = false

    private var available: Bool {
        UIImagePickerController.isSourceTypeAvailable(.camera) && !ProcessInfo.processInfo.arguments.contains("-uiTesting")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: DS.itemSpacing) {
            FridgeMark(image: plate ? .fridgePlate : .fridgeLens).frame(height: 110).frame(maxWidth: .infinity)
            if !available || authorization == .denied || authorization == .restricted {
                KitAlert(message: "Choose a single photo instead or add groceries by hand.", tone: .info,
                         title: authorization == .denied ? "Camera is off" : "Camera unavailable")
                if authorization == .denied {
                    Link("Open Settings", destination: URL(string: UIApplication.openSettingsURLString)!).kitTextLink()
                }
            } else {
                Text(plate ? "Snap your plate" : "Scan your fridge").fridgeHeading()
                Button {
                    Task {
                        let allowed = await AVCaptureDevice.requestAccess(for: .video)
                        authorization = AVCaptureDevice.authorizationStatus(for: .video)
                        if allowed && available { camera = true }
                    }
                } label: {
                    Label("Take a photo", fridgeIcon: .kitCamera).frame(maxWidth: .infinity)
                }.buttonStyle(KitButtonStyle())
            }
            Group {
                if labelsOnly {
                    Text("On-device scan • Cloud scanning is unavailable. Take a close-up of package labels. This iPhone can read grocery names, but not expiry dates.")
                } else {
                    Text(plate ? "Wherearound AI will match groceries and portions. Review before logging." : "Wherearound AI will identify groceries and read visible dates. Check results before adding.")
                }
            }
            .font(FridgeType.detail).foregroundStyle(Palette.muted)
            Button { picking = true } label: {
                Label("Choose a photo", fridgeIcon: .kitImageSquarePictureLibrary).frame(maxWidth: .infinity)
            }
            .buttonStyle(KitButtonStyle(variant: .soft, tone: .discovery, loading: loading))
            .accessibilityLabel(loading ? "Opening photo" : "Choose a photo")
            .photosPicker(isPresented: $picking, selection: $selected, matching: .images)
            if failure { KitAlert(message: "Couldn't open that image. Try another photo.") }
            Button { manual = true } label: {
                Label("Add manually", fridgeIcon: .kitEdit).frame(maxWidth: .infinity)
            }
            .buttonStyle(KitButtonStyle(variant: .ghost))
            if !plate { SampleFridgeButton(profile: labelsOnly ? nil : profile) }
        }
        .disabled(loading)
        .onChange(of: phase) { if phase == .active { authorization = AVCaptureDevice.authorizationStatus(for: .video) } }
        .fullScreenCover(isPresented: $camera) {
            if available, authorization == .authorized {
                CameraCapture(onCapture: onCapture).ignoresSafeArea()
            } else {
                Button("Camera unavailable. Go back") { camera = false }.buttonStyle(KitButtonStyle(variant: .ghost))
            }
        }
        .sheet(isPresented: $manual) { ItemEditorView() }
        .task(id: selected) {
            guard let selected else { return }
            loading = true
            failure = false
            defer { loading = false; self.selected = nil }
            guard let data = try? await selected.loadTransferable(type: Data.self),
                  let image = UIImage(data: data), !Task.isCancelled else { failure = true; return }
            onCapture(image)
        }
    }
}

private struct CameraCapture: UIViewControllerRepresentable {
    @Environment(\.dismiss) private var dismiss
    let onCapture: (UIImage) -> Void

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    @MainActor final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        private let parent: CameraCapture

        init(_ parent: CameraCapture) { self.parent = parent }

        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            if let image = info[.originalImage] as? UIImage { parent.onCapture(image) }
            parent.dismiss()
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            parent.dismiss()
        }
    }
}
