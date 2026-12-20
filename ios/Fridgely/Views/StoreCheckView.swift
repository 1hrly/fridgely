import AVFoundation
import PhotosUI
import SwiftData
import SwiftUI
import Vision
import VisionKit

struct StoreCheckView: View {
    let profile: UserProfile
    @Query(sort: \FridgeItem.expiresAt) private var items: [FridgeItem]
    @State private var product = ""
    @State private var scanning = false
    @State private var photo: PhotosPickerItem?
    @State private var picking = false
    @State private var labels: [String] = []
    @State private var message = ""
    @State private var checking = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    FridgeMark(image: .fridgeStoreCheck, looping: scanning || checking)
                        .frame(width: 68, height: 68)
                    Text("Do I need this?").fridgeHeading()
                }
                Group {
                    #if IPHONE_PREVIEW
                    Text("Type a grocery name to check your shelves before buying.")
                    #else
                    Text("Check a label against your shelves before buying. Images stay on this iPhone.")
                    #endif
                }.font(FridgeType.detail).foregroundStyle(Palette.muted)
                #if !IPHONE_PREVIEW
                FittingRow {
                    Button {
                        labels = []
                        message = ""
                        if scanning {
                            scanning = false
                        } else {
                            Task {
                                if !ProcessInfo.processInfo.arguments.contains("-uiTesting"),
                                   await AVCaptureDevice.requestAccess(for: .video), DataScannerViewController.isAvailable {
                                    scanning = true
                                } else {
                                    message = "Allow camera access in Settings or check by name."
                                }
                            }
                        }
                    } label: {
                        Label(scanning ? "Stop" : "Point to check", fridgeIcon: .kitCamera)
                    }.buttonStyle(KitButtonStyle())
                        .disabled(!DataScannerViewController.isSupported || checking)
                    Button { picking = true } label: {
                        Label("Cart photo", fridgeIcon: .iconBasket)
                    }.buttonStyle(KitButtonStyle(variant: .soft, tone: .info)).disabled(checking)
                    .photosPicker(isPresented: $picking, selection: $photo, matching: .images)
                }
                if scanning {
                    StoreScanner { lines in
                        labels = lines
                    } select: { label in
                        choose(label)
                    } unavailable: {
                        scanning = false
                        message = "Camera unavailable. Type the name or use a cart photo."
                    }
                    .aspectRatio(4.0 / 3, contentMode: .fit)
                    .clipShape(RoundedRectangle(cornerRadius: DS.cardRadius))
                    .overlay(alignment: .bottom) {
                        let match = items.first { item in labels.contains { StoreCheck.matches($0, name: item.name) } }
                        Text(match.map { "\($0.name) · \($0.food.amount) · \($0.expiryLabel)" } ?? "Tap a product name")
                            .font(FridgeType.label).padding(12).background(.regularMaterial, in: Capsule()).padding(8)
                            .allowsHitTesting(false)
                    }
                }
                if checking { KitLoading(label: "Reading labels on this iPhone") }
                if !message.isEmpty {
                    KitAlert(message: message, tone: .warning)
                    if AVCaptureDevice.authorizationStatus(for: .video) == .denied {
                        Link("Open Settings", destination: URL(string: UIApplication.openSettingsURLString)!).kitTextLink()
                    }
                }
                #endif
                HStack {
                    FridgeIcon(.kitSearch)
                    TextField("Product name", text: $product)
                        .accessibilityIdentifier("storeProduct")
                        .submitLabel(.search)
                    if !product.isEmpty {
                        Button { product = "" } label: { FridgeIcon(.kitXCircleFilled) }
                            .buttonStyle(KitButtonStyle(variant: .ghost, uniform: true))
                            .accessibilityLabel("Clear product")
                    }
                }.kitInput()
                if !product.foodKey.isEmpty { result }
                if !labels.isEmpty {
                    Text("Tap a label to check it").cardCaption()
                    ForEach(labels.prefix(30), id: \.self) { line in
                        Button { choose(line) } label: {
                            HStack {
                                Text(line).multilineTextAlignment(.leading)
                                Spacer()
                                if items.contains(where: { StoreCheck.matches(line, name: $0.name) }) {
                                    Text("On shelf").kitBadge(.info)
                                }
                            }.frame(minHeight: 44)
                        }
                    }
                }
            }.padding(DS.screenPadding)
        }
        .scrollDismissesKeyboard(.interactively)
        .fridgeNavigationTitle(Text("Store check"))
        .fridgeBackground()
        .task(id: photo) {
            guard let photo else { return }
            scanning = false
            checking = true
            message = ""
            labels = []
            product = ""
            defer { checking = false }
            do {
                guard let data = try await photo.loadTransferable(type: Data.self) else { throw CocoaError(.fileReadCorruptFile) }
                let lines = try await Self.read(data)
                try Task.checkCancellation()
                labels = lines
                message = lines.isEmpty ? "No labels found. Try typing a product." : ""
            } catch { message = "Couldn't read the image. Try a clearer screenshot." }
        }
    }

    private var result: some View {
        let kitchen = profile.kitchen
        let matches = items.filter { StoreCheck.matches(product, name: $0.name) }
        let name = String(product.trimmingCharacters(in: .whitespacesAndNewlines).prefix(100))
        let listed = KitchenStore.shared.groceries(for: profile).contains { $0.id == name.foodKey }
        let dinners = StoreCheck.unlocks(name, stock: items.filter { $0.available }.map(\.food), kitchen: kitchen, memory: profile.memory)
        return VStack(alignment: .leading, spacing: DS.itemSpacing) {
            if !kitchen.permits(name) {
                KitAlert(message: "Check your exclusions and the product label.", tone: .warning)
            }
            if matches.isEmpty {
                Text("No matching shelf label").font(FridgeType.label)
            } else {
                Label("Already on your shelves", fridgeIcon: .iconBasket).fridgeHeading(FridgeType.heading)
                ForEach(matches) { item in ItemRow(item: item) }
            }
            if !dinners.isEmpty {
                Text("Possible meals if you buy it").cardCaption()
                ForEach(dinners, id: \.self) { Text($0).font(FridgeType.detail) }
            }
            Text("Matches use names, not barcodes. Check the size, ingredients and date.").font(FridgeType.caption)
            Button(listed ? "On your grocery list" : "Add to grocery list") {
                profile.memory.groceries.append(.init(name: name, reason: "Store check"))
                Haptics.confirm()
            }.buttonStyle(KitButtonStyle()).disabled(listed || name.foodKey.isEmpty)
        }.card()
    }

    private func choose(_ label: String) {
        product = label
        scanning = false
        Haptics.tick()
    }

    private nonisolated static func read(_ data: Data) async throws -> [String] {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        try VNImageRequestHandler(data: data, options: [:]).perform([request])
        return StoreCheck.lines(request.results?.compactMap { $0.topCandidates(1).first?.string } ?? [])
    }
}

#if !IPHONE_PREVIEW
private struct StoreScanner: UIViewControllerRepresentable {
    let lines: ([String]) -> Void
    let select: (String) -> Void
    let unavailable: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIViewController(context: Context) -> DataScannerViewController {
        let scanner = DataScannerViewController(recognizedDataTypes: [.text()], qualityLevel: .balanced,
                                                recognizesMultipleItems: true, isHighlightingEnabled: true)
        scanner.delegate = context.coordinator
        Task { @MainActor in
            do { try scanner.startScanning() } catch { unavailable() }
        }
        return scanner
    }

    func updateUIViewController(_ scanner: DataScannerViewController, context: Context) {}
    static func dismantleUIViewController(_ scanner: DataScannerViewController, coordinator: Coordinator) {
        scanner.stopScanning()
    }

    @MainActor
    final class Coordinator: NSObject, DataScannerViewControllerDelegate {
        let parent: StoreScanner
        init(_ parent: StoreScanner) { self.parent = parent }

        private func show(_ items: [RecognizedItem]) {
            parent.lines(StoreCheck.lines(items.compactMap {
                if case let .text(text) = $0 { return text.transcript }
                return nil
            }))
        }

        func dataScanner(_ scanner: DataScannerViewController, didAdd addedItems: [RecognizedItem], allItems: [RecognizedItem]) { show(allItems) }
        func dataScanner(_ scanner: DataScannerViewController, didUpdate updatedItems: [RecognizedItem], allItems: [RecognizedItem]) { show(allItems) }
        func dataScanner(_ scanner: DataScannerViewController, didRemove removedItems: [RecognizedItem], allItems: [RecognizedItem]) { show(allItems) }
        func dataScanner(_ scanner: DataScannerViewController, didTapOn item: RecognizedItem) {
            if case let .text(text) = item { parent.select(text.transcript) }
        }
        func dataScanner(_ scanner: DataScannerViewController, becameUnavailableWithError error: DataScannerViewController.ScanningUnavailable) {
            parent.unavailable()
        }
    }
}
#endif
