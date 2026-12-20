import SwiftUI

struct ScanFeedback: View {
    enum Stage: Equatable {
        case scanning, missed, matched(Int), unconfirmed
        // Every recognized grocery is already in stock, so there is nothing to add.
        case stocked([String])

        var tone: KitTone {
            switch self {
            case .scanning: .discovery
            case .missed, .unconfirmed: .danger
            case .matched, .stocked: .success
            }
        }

        var mascot: ImageResource {
            switch self {
            case .scanning: .fridgeShelfScan
            case .missed: .fridgeScanMiss
            case .unconfirmed: .fridgeUncertain
            case .matched(0): .fridgeEmptyScan
            case .matched: .fridgeScanMatch
            case .stocked: .fridgeStocked
            }
        }

        var title: String {
            switch self {
            case .scanning: "Scanning your photo"
            case .missed: "I can’t see an open fridge"
            case .unconfirmed: "No new groceries found"
            case .matched: "Fridge scanned!"
            case .stocked: "Already in your fridge"
            }
        }

        var detail: String {
            switch self {
            case .scanning: "Looking for shelves, groceries and dates."
            case .missed: "Open the door and take a well-lit photo with the shelves in view."
            case .unconfirmed: "If anything’s missing, try a clearer photo of the shelves."
            case .matched(0): "I didn’t spot any new groceries to add."
            case .matched(1): "Review one grocery from your scan."
            case .matched(let count): "Review \(count) groceries from your scan."
            case .stocked(let names):
                "I recognized \(names.formatted(.list(type: .and))). They’re already on your list, so there’s nothing new to add."
            }
        }

        var canReview: Bool {
            if case .matched(let count) = self { return count > 0 }
            return false
        }
    }

    let stage: Stage
    let image: UIImage
    let review: () -> Void
    let retry: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AccessibilityFocusState private var focused: Bool
    @State private var inspecting = false
    @Environment(\.scenePhase) private var phase

    private var zoomed: Bool { inspecting && stage == .scanning }

    private var photo: some View {
        Image(uiImage: image)
            .resizable().scaledToFit()
            .overlay {
                if stage == .scanning && !zoomed && !reduceMotion && phase == .active {
                    ScanSweep()
                }
            }
            .scaleEffect(zoomed ? 2 : 1)
            .frame(maxWidth: .infinity, maxHeight: DS.scanPhotoHeight)
            .frame(height: DS.scanPhotoHeight)
            .clipShape(RoundedRectangle(cornerRadius: DS.cardRadius))
            .accessibilityLabel("Selected photo")
    }

    @ViewBuilder private var preview: some View {
        if stage == .scanning {
            Button {
                Haptics.tick()
                withAnimation(reduceMotion ? nil : .snappy) { inspecting.toggle() }
            } label: {
                photo.overlay(alignment: .bottomTrailing) {
                    Image(systemName: zoomed ? "minus.magnifyingglass" : "plus.magnifyingglass")
                        .font(.headline).foregroundStyle(Palette.ink)
                        .frame(width: 40, height: 40).background(.regularMaterial, in: Circle())
                        .padding(4)
                }.contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(zoomed ? "Show full photo" : "Zoom in on photo")
            .accessibilityIdentifier("scanZoom")
            #if IPHONE_PREVIEW
            .onReceive(NotificationCenter.default.publisher(for: InteractionCheck.press)) { note in
                if note.object as? String == "ScanZoom" { inspecting.toggle() }
            }
            #endif
        } else {
            photo
        }
    }

    var body: some View {
        ScrollView {
            VStack(spacing: DS.itemSpacing) {
                preview
                    .padding(DS.inset)
                    .background(Palette.surface.opacity(0.8), in: RoundedRectangle(cornerRadius: DS.cardRadius))
                FridgeMark(image: zoomed ? .fridgeScout : stage.mascot, grounded: true, looping: stage == .scanning)
                    .frame(height: DS.scanMascotHeight)
                    .background(Circle().fill(stage.tone.soft))
                VStack(spacing: DS.inset) {
                    if stage == .scanning {
                        KitLoading(label: stage.title, kind: .generation)
                    } else {
                        Text(stage.title).font(FridgeType.heading).foregroundStyle(stage.tone.text)
                    }
                    Text(stage.detail).font(FridgeType.body).foregroundStyle(Palette.ink)
                }
                .multilineTextAlignment(.center)
                .padding(DS.cardPadding).frame(maxWidth: .infinity, minHeight: DS.scanMessageHeight)
                .background(stage.tone.soft, in: RoundedRectangle(cornerRadius: DS.cardRadius))
                .accessibilityElement(children: .combine)
                .accessibilityFocused($focused)
                .id(stage.title)
                .transition(reduceMotion ? .identity : .opacity)
            }
            .padding(DS.screenPadding)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if stage != .scanning {
                VStack(spacing: 8) {
                    if stage.canReview {
                        Button(action: review) {
                            Text("Review groceries").frame(maxWidth: .infinity)
                        }.buttonStyle(KitButtonStyle())
                    }
                    Button(action: retry) {
                        Label("Try another photo", fridgeIcon: .kitCamera).frame(maxWidth: .infinity)
                    }.buttonStyle(KitButtonStyle(variant: stage.canReview ? .ghost : .primary))
                }
                .padding(.horizontal, DS.screenPadding).padding(.vertical, 12).background(.regularMaterial)
            }
        }
        .onChange(of: stage, initial: true) { focused = true }
    }
}

// Decorative sweep over the fitted photo. It never represents request progress.
private struct ScanSweep: View {
    @State private var trailing = false

    var body: some View {
        GeometryReader { proxy in
            Capsule()
                .fill(.white)
                .frame(width: 3)
                .shadow(color: Palette.violetFill, radius: 4)
                .shadow(color: Palette.violetFill, radius: 8)
                .offset(x: trailing ? max(0, proxy.size.width - 3) : 0)
        }
        .clipped()
        .allowsHitTesting(false)
        .onAppear {
            withAnimation(.easeInOut(duration: 1.4).repeatForever(autoreverses: true)) { trailing = true }
        }
    }
}
